// API-11 · POST /mi/mazo-inicial
// Entrega el mazo inicial una sola vez por estudiante (RF-11): suma las
// cartas a su colección y registra su obtención con origen 'mazo_inicial'.
//
// La tablet arma el mazo con el motor (21 cartas acordes a las Class de sus
// Creatures, más un Initial Effect) y lo manda en el cuerpo:
//   { initial_effect_id, cartas: [{ carta_id, cantidad }], mazo_id?, nombre? }
// El servidor valida las reglas del mazo y lo guarda en una transacción. Si
// llega mazo_id (UUID), también crea el mazo activo. Sin cuerpo, arma un
// mazo de respaldo al azar. Si ya se entregó, responde ya_entregado: true.
import { corsHeaders } from "../_shared/cors.ts";
import { crearClienteAdmin, crearClienteUsuario } from "../_shared/clientes.ts";
import { respuestaError, respuestaJson } from "../_shared/errores.ts";
import {
  CartaCatalogoMazo,
  CartaMazoInicial,
  mazoDeRespaldo,
  validarMazoInicial,
} from "../_shared/mazo_inicial.ts";

function esUuid(valor: unknown): valor is string {
  return typeof valor === "string" &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(valor);
}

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

  // 1. Verificar estudiante activo y si ya recibió su mazo
  const { data: estudiante, error: estError } = await supabaseAdmin
    .from("estudiante")
    .select("id, activo, mazo_inicial_entregado")
    .eq("id", estudianteId)
    .maybeSingle();

  if (estError || !estudiante || !estudiante.activo) {
    return respuestaError(403, "FORBIDDEN", "Cuenta de estudiante no válida o inactiva.");
  }
  if (estudiante.mazo_inicial_entregado) {
    return respuestaJson({ ya_entregado: true });
  }

  // 2. Cuerpo opcional
  let body: Record<string, unknown> = {};
  try {
    const leido = await req.json();
    if (leido && typeof leido === "object" && !Array.isArray(leido)) body = leido;
  } catch {
    // Sin cuerpo: se arma el mazo de respaldo.
  }

  // 3. Catálogo para validar
  const { data: catalogo, error: catError } = await supabaseAdmin
    .from("carta")
    .select("id, tipo, activa");
  if (catError || !catalogo || catalogo.length === 0) {
    return respuestaError(503, "SERVICE_UNAVAILABLE", "No hay cartas en el catálogo.");
  }
  const catalogoPorId = new Map(
    (catalogo as CartaCatalogoMazo[]).map((c) => [c.id, c]),
  );

  let cartas: CartaMazoInicial[];
  let initialEffectId: string;
  if (body.cartas === undefined) {
    const respaldo = mazoDeRespaldo(catalogo as CartaCatalogoMazo[]);
    if (!respaldo) {
      return respuestaError(
        503,
        "SERVICE_UNAVAILABLE",
        "No hay cartas suficientes para el mazo inicial.",
      );
    }
    cartas = respaldo.cartas;
    initialEffectId = respaldo.initialEffectId;
  } else {
    const validado = validarMazoInicial(body.cartas, body.initial_effect_id, catalogoPorId);
    if (!validado.ok) {
      const status = validado.regla === "VALIDATION_ERROR" ? 400 : 422;
      return respuestaError(
        status,
        status === 400 ? "VALIDATION_ERROR" : "DECK_RULE_VIOLATION",
        validado.mensaje,
        { regla: validado.regla },
      );
    }
    cartas = validado.cartas;
    initialEffectId = body.initial_effect_id as string;
  }

  const mazoId = esUuid(body.mazo_id) ? body.mazo_id.toLowerCase() : null;
  const nombre = typeof body.nombre === "string" ? body.nombre : "Starter deck";

  // 4. Guardar todo en una transacción
  const { data: entregado, error: rpcError } = await supabaseAdmin.rpc(
    "entregar_mazo_inicial",
    {
      p_estudiante_id: estudianteId,
      p_initial_effect_id: initialEffectId,
      p_cartas: cartas,
      p_mazo_id: mazoId,
      p_nombre: nombre,
    },
  );

  if (rpcError) {
    return respuestaError(
      500,
      "INTERNAL_ERROR",
      "No se pudo entregar el mazo inicial.",
      { motivo: rpcError.message },
    );
  }
  if (entregado === false) {
    // Otra petición lo entregó al mismo tiempo.
    return respuestaJson({ ya_entregado: true });
  }

  return respuestaJson(
    {
      ya_entregado: false,
      mazo_id: mazoId,
      initial_effect_id: initialEffectId,
      cartas,
    },
    201,
  );
});
