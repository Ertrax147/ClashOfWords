// API-18 · POST /mi/partidas
// Recibe las partidas terminadas que la tablet tiene en cola (máximo 100 por
// envío) y las guarda en registro_partida. Es idempotente: una partida que ya
// estaba (mismo partida_id para el mismo estudiante) se informa como duplicada.
import { corsHeaders } from "../_shared/cors.ts";
import { crearClienteAdmin, crearClienteUsuario } from "../_shared/clientes.ts";
import { respuestaError, respuestaJson } from "../_shared/errores.ts";
import {
  MAX_PARTIDAS_POR_ENVIO,
  PartidaRechazada,
  PartidaValida,
  validarPartida,
} from "../_shared/partidas.ts";

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return respuestaError(405, "METHOD_NOT_ALLOWED", "Solo se permite POST.");
  }

  const authHeader = req.headers.get("Authorization");
  if (!authHeader) {
    return respuestaError(401, "UNAUTHENTICATED", "Se requiere sesión de estudiante.");
  }

  const supabaseUsuario = crearClienteUsuario(authHeader);
  const { data: userData, error: userError } = await supabaseUsuario.auth.getUser();
  if (userError || !userData.user) {
    return respuestaError(401, "UNAUTHENTICATED", "Sesión inválida o expirada.");
  }

  const estudianteId = userData.user.id;
  const supabaseAdmin = crearClienteAdmin();

  // 1. Verificar estudiante activo
  const { data: estudiante, error: estError } = await supabaseAdmin
    .from("estudiante")
    .select("id, activo")
    .eq("id", estudianteId)
    .maybeSingle();

  if (estError || !estudiante || !estudiante.activo) {
    return respuestaError(403, "FORBIDDEN", "Cuenta de estudiante no válida o inactiva.");
  }

  // 2. Leer y validar el cuerpo
  let body: { partidas?: unknown };
  try {
    body = await req.json();
  } catch {
    return respuestaError(400, "VALIDATION_ERROR", "El cuerpo debe ser JSON.");
  }

  const entrada = Array.isArray(body) ? body : body?.partidas;
  if (!Array.isArray(entrada)) {
    return respuestaError(400, "VALIDATION_ERROR", "Se espera una lista 'partidas'.");
  }
  if (entrada.length > MAX_PARTIDAS_POR_ENVIO) {
    return respuestaError(
      413,
      "PAYLOAD_TOO_LARGE",
      `Se aceptan como máximo ${MAX_PARTIDAS_POR_ENVIO} partidas por envío.`,
      { maximo: MAX_PARTIDAS_POR_ENVIO, recibidas: entrada.length },
    );
  }

  const validas: PartidaValida[] = [];
  const rechazadas: PartidaRechazada[] = [];
  const vistas = new Set<string>();
  for (const item of entrada) {
    const resultado = validarPartida(item);
    if (!resultado.ok) {
      rechazadas.push(resultado.rechazo);
      continue;
    }
    // La misma partida repetida dentro del envío se guarda una vez.
    if (vistas.has(resultado.partida.partida_id)) continue;
    vistas.add(resultado.partida.partida_id);
    validas.push(resultado.partida);
  }

  // 3. Un rival que no es un estudiante (o es el mismo) se guarda como null
  const rivales = [
    ...new Set(validas.map((p) => p.rival_id).filter((r): r is string => r !== null)),
  ];
  if (rivales.length > 0) {
    const { data: existentes } = await supabaseAdmin
      .from("estudiante")
      .select("id")
      .in("id", rivales);
    const ok = new Set((existentes ?? []).map((e) => e.id as string));
    for (const p of validas) {
      if (p.rival_id && (!ok.has(p.rival_id) || p.rival_id === estudianteId)) {
        p.rival_id = null;
      }
    }
  }

  // 4. Saber cuáles ya estaban, para responder duplicadas
  let duplicadas: string[] = [];
  if (validas.length > 0) {
    const { data: previas, error: prevError } = await supabaseAdmin
      .from("registro_partida")
      .select("id, partida_id")
      .eq("estudiante_id", estudianteId)
      .in("partida_id", validas.map((p) => p.partida_id));
    if (prevError) {
      return respuestaError(500, "INTERNAL_ERROR", "No se pudo consultar el historial.");
    }
    const yaEstaban = new Set((previas ?? []).map((p) => p.partida_id as string));
    duplicadas = validas.filter((p) => yaEstaban.has(p.partida_id)).map((p) => p.id);
  }

  const nuevas = validas.filter((p) => !duplicadas.includes(p.id));

  // 5. Guardar (ignorando choques por si dos envíos llegan a la vez).
  // En 1 vs 1 las dos tablets pueden mandar el mismo id: el registro del
  // segundo estudiante recibe un id nuevo, porque id es la clave primaria.
  if (nuevas.length > 0) {
    const { data: idsOcupados } = await supabaseAdmin
      .from("registro_partida")
      .select("id")
      .in("id", nuevas.map((p) => p.id));
    const ocupados = new Set((idsOcupados ?? []).map((r) => r.id as string));

    const { error: insError } = await supabaseAdmin
      .from("registro_partida")
      .upsert(
        nuevas.map((p) => ({
          ...p,
          id: ocupados.has(p.id) ? crypto.randomUUID() : p.id,
          estudiante_id: estudianteId,
        })),
        { onConflict: "partida_id,estudiante_id", ignoreDuplicates: true },
      );
    if (insError) {
      return respuestaError(
        500,
        "INTERNAL_ERROR",
        "No se pudieron guardar las partidas.",
        { motivo: insError.message },
      );
    }
  }

  return respuestaJson({
    aceptadas: nuevas.map((p) => p.id),
    duplicadas,
    rechazadas,
  });
});
