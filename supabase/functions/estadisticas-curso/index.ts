// API-27 · GET /cursos/{cursoId}/estadisticas
// Estadísticas agregadas de un curso del profesor: totales y un resumen por
// estudiante activo (partidas, victorias, derrotas, empates, modalidad,
// trofeos, última partida y cartas obtenidas). CU-08.
import { corsHeaders } from "../_shared/cors.ts";
import { crearClienteAdmin } from "../_shared/clientes.ts";
import { respuestaError, respuestaJson } from "../_shared/errores.ts";
import { esUuid, FilaPartida, resumirCurso } from "../_shared/partidas.ts";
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
  const cursoId = params.curso_id;
  if (!esUuid(cursoId)) {
    return respuestaError(400, "VALIDATION_ERROR", "curso_id debe ser un UUID.");
  }

  // 1. El curso tiene que ser del profesor
  const { data: curso } = await supabaseAdmin
    .from("curso")
    .select("id, nombre, anio, profesor_id")
    .eq("id", cursoId)
    .maybeSingle();
  if (!curso) {
    return respuestaError(404, "COURSE_NOT_FOUND", "El curso no existe.");
  }
  if (curso.profesor_id !== auth.profesorId) {
    return respuestaError(403, "FORBIDDEN", "El curso no pertenece al profesor.");
  }

  // 2. Estudiantes activos del curso
  const { data: estudiantes, error: estError } = await supabaseAdmin
    .from("estudiante")
    .select("id, nombre_usuario")
    .eq("curso_id", cursoId)
    .eq("activo", true);
  if (estError) {
    return respuestaError(500, "INTERNAL_ERROR", "No se pudieron leer los estudiantes.");
  }
  const lista = (estudiantes ?? []) as Array<{ id: string; nombre_usuario: string }>;
  const ids = lista.map((e) => e.id);

  // 3. Partidas y cartas obtenidas de esos estudiantes
  let partidas: FilaPartida[] = [];
  const cartas = new Map<string, number>();
  if (ids.length > 0) {
    const leidas = await leerTodo<FilaPartida>((desde, hasta) =>
      supabaseAdmin
        .from("registro_partida")
        .select("estudiante_id, modalidad, dificultad, resultado, trofeos, jugada_en")
        .in("estudiante_id", ids)
        .order("jugada_en", { ascending: false })
        .range(desde, hasta)
    );
    if (leidas.error) {
      return respuestaError(500, "INTERNAL_ERROR", "No se pudieron leer las partidas.");
    }
    partidas = leidas.filas;

    const obtenidas = await leerTodo<{ estudiante_id: string }>((desde, hasta) =>
      supabaseAdmin
        .from("obtencion_carta")
        .select("estudiante_id")
        .in("estudiante_id", ids)
        .range(desde, hasta)
    );
    for (const o of obtenidas.filas) {
      cartas.set(o.estudiante_id, (cartas.get(o.estudiante_id) ?? 0) + 1);
    }
  }

  return respuestaJson({
    curso: { id: curso.id, nombre: curso.nombre, anio: curso.anio },
    ...resumirCurso(lista, partidas, cartas),
  });
});
