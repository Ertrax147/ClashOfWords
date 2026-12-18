// API-20 · POST /intercambios
// Registra el intercambio de cartas al final de una partida 1 vs 1 (RF-13,
// CU-07): el ganador se queda con una carta del rival de su Trophy Stack y,
// si tiene cartas propias en el Trophy Stack del rival, le entrega una. Lo
// puede enviar cualquiera de los dos jugadores; se aplica una sola vez por
// partida_id, y repetirlo con los mismos datos devuelve el mismo resultado.
import { corsHeaders } from "../_shared/cors.ts";
import { crearClienteAdmin, crearClienteUsuario } from "../_shared/clientes.ts";
import { respuestaError, respuestaJson } from "../_shared/errores.ts";
import {
  codigoErrorRpc,
  ERRORES_RPC,
  Jugador,
  validarIntercambio,
} from "../_shared/intercambio.ts";

type ClienteAdmin = ReturnType<typeof crearClienteAdmin>;

async function resolverJugador(
  admin: ClienteAdmin,
  jugador: Jugador,
): Promise<string | null> {
  const consulta = admin.from("estudiante").select("id");
  const { data, error } = "id" in jugador
    ? await consulta.eq("id", jugador.id).maybeSingle()
    : await consulta.eq("nombre_usuario", jugador.nombre_usuario).maybeSingle();
  if (error || !data) return null;
  return data.id as string;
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
  const solicitanteId = userData.user.id;

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return respuestaError(400, "VALIDATION_ERROR", "El cuerpo debe ser JSON.");
  }

  const validacion = validarIntercambio(body);
  if (!validacion.ok) {
    return respuestaError(400, "VALIDATION_ERROR", validacion.mensaje, {
      campo: validacion.campo,
    });
  }
  const intercambio = validacion.intercambio;
  const supabaseAdmin = crearClienteAdmin();

  const ganadorId = await resolverJugador(supabaseAdmin, intercambio.ganador);
  const perdedorId = await resolverJugador(supabaseAdmin, intercambio.perdedor);
  if (!ganadorId || !perdedorId) {
    return respuestaError(404, "STUDENT_NOT_FOUND", ERRORES_RPC.STUDENT_NOT_FOUND.mensaje);
  }

  // Solo los dos jugadores de la partida pueden registrar su intercambio.
  if (solicitanteId !== ganadorId && solicitanteId !== perdedorId) {
    return respuestaError(
      403,
      "FORBIDDEN",
      "Solo los jugadores de la partida pueden registrar el intercambio.",
    );
  }

  const { data, error } = await supabaseAdmin.rpc("registrar_intercambio", {
    p_partida_id: intercambio.partida_id,
    p_ganador_id: ganadorId,
    p_perdedor_id: perdedorId,
    p_carta_ganada_id: intercambio.carta_ganada_id,
    p_carta_entregada_id: intercambio.carta_entregada_id,
  });

  if (error) {
    const codigo = codigoErrorRpc(error.message);
    if (codigo) {
      const { status, mensaje } = ERRORES_RPC[codigo];
      return respuestaError(status, codigo, mensaje, { partida_id: intercambio.partida_id });
    }
    console.error("registrar_intercambio falló:", error);
    return respuestaError(500, "INTERNAL_ERROR", "No se pudo registrar el intercambio.");
  }

  const fila = Array.isArray(data) ? data[0] : data;
  const mazosIncompletos = (fila?.mazos_incompletos ?? []) as Array<{
    mazo_id: string;
    estudiante_id: string;
    carta_id: string;
  }>;

  return respuestaJson(
    {
      intercambio_id: fila?.intercambio_id ?? null,
      partida_id: intercambio.partida_id,
      ya_registrado: fila?.ya_registrado === true,
      ganador_id: ganadorId,
      perdedor_id: perdedorId,
      carta_ganada_id: intercambio.carta_ganada_id,
      carta_entregada_id: intercambio.carta_entregada_id,
      // Mazos que quedaron con menos copias de las que piden (RF-13, CU-07 5a).
      mazos_incompletos: mazosIncompletos,
    },
    fila?.ya_registrado === true ? 200 : 201,
  );
});
