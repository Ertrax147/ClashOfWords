// API-28 · GET /estudiantes/{id}/estadisticas
// Estadísticas de un estudiante de un curso del profesor, con sus partidas
// más recientes (cubre la vista "partidas recientes" del panel). CU-08.
// Acepta estudiante_id (UUID) o nombre_usuario.
import { corsHeaders } from "../_shared/cors.ts";
import { crearClienteAdmin } from "../_shared/clientes.ts";
import { respuestaError, respuestaJson } from "../_shared/errores.ts";
import {
  esUuid,
  FilaPartida,
  PARTIDAS_RECIENTES,
  resumirEstudiante,
} from "../_shared/partidas.ts";
import { autenticarProfesor, leerParametros, leerTodo } from "../_shared/profesor.ts";

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "GET" && req.method !== "POST") {
    return respuestaError(405, "METHOD_NOT_ALLOWED", "Solo se permite GET o POST.");
  }

  const supabaseAdmin = crearClienteAdmin();
  const auth = await autenticarProfesor(req, supabaseAdmin);
  if ("error" in auth) return auth.error;

  const params = await leerParametros(req);
  const estudianteId = params.estudiante_id;
  const nombreUsuario = typeof params.nombre_usuario === "string"
    ? params.nombre_usuario.trim().toLowerCase()
    : "";
  if (!esUuid(estudianteId) && nombreUsuario.length === 0) {
    return respuestaError(
      400,
      "VALIDATION_ERROR",
      "Se requiere estudiante_id (UUID) o nombre_usuario.",
    );
  }

  // 1. El estudiante tiene que estar en un curso del profesor
  let consulta = supabaseAdmin
    .from("estudiante")
    .select("id, nombre_usuario, curso_id, coins, activo, curso:curso_id(profesor_id)");
  consulta = esUuid(estudianteId)
    ? consulta.eq("id", estudianteId)
    : consulta.eq("nombre_usuario", nombreUsuario);
  const { data: estudiante } = await consulta.maybeSingle();

  if (!estudiante) {
    return respuestaError(404, "STUDENT_NOT_FOUND", "El estudiante no existe.");
  }
  const curso = estudiante.curso as unknown as { profesor_id: string } | null;
  if (!curso || curso.profesor_id !== auth.profesorId) {
    return respuestaError(403, "FORBIDDEN", "El estudiante no es de un curso del profesor.");
  }

  // 2. Sus partidas, de la más reciente a la más antigua
  const leidas = await leerTodo<FilaPartida & { id: string; partida_id: string }>(
    (desde, hasta) =>
      supabaseAdmin
        .from("registro_partida")
        .select("id, partida_id, estudiante_id, modalidad, dificultad, resultado, trofeos, jugada_en")
        .eq("estudiante_id", estudiante.id)
        .order("jugada_en", { ascending: false })
        .range(desde, hasta),
  );
  if (leidas.error) {
    return respuestaError(500, "INTERNAL_ERROR", "No se pudieron leer las partidas.");
  }

  // 3. Cartas obtenidas
  const { count: cartasObtenidas } = await supabaseAdmin
    .from("obtencion_carta")
    .select("id", { count: "exact", head: true })
    .eq("estudiante_id", estudiante.id);

  return respuestaJson({
    ...resumirEstudiante(
      { id: estudiante.id, nombre_usuario: estudiante.nombre_usuario },
      leidas.filas,
      cartasObtenidas ?? 0,
    ),
    curso_id: estudiante.curso_id,
    coins: estudiante.coins,
    activo: estudiante.activo,
    partidas_recientes: leidas.filas.slice(0, PARTIDAS_RECIENTES).map((p) => ({
      id: p.id,
      partida_id: p.partida_id,
      modalidad: p.modalidad,
      dificultad: p.dificultad ?? null,
      resultado: p.resultado,
      trofeos: p.trofeos,
      jugada_en: p.jugada_en,
    })),
  });
});
