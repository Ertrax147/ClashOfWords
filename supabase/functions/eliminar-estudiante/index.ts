import { corsHeaders } from "../_shared/cors.ts";
import { crearClienteAdmin, crearClienteUsuario } from "../_shared/clientes.ts";
import { respuestaError, respuestaJson } from "../_shared/errores.ts";

interface SolicitudEliminarEstudiante {
  nombre_usuario?: string;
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
    return respuestaError(401, "UNAUTHENTICATED", "Se requiere sesión de profesor.");
  }

  const supabaseUsuario = crearClienteUsuario(authHeader);
  const { data: userData, error: userError } = await supabaseUsuario.auth.getUser();
  if (userError || !userData.user) {
    return respuestaError(401, "UNAUTHENTICATED", "Sesión inválida o expirada.");
  }

  const supabaseAdmin = crearClienteAdmin();

  // 1. Verificar que quien llama sea profesor
  const { data: profesor } = await supabaseAdmin
    .from("profesor")
    .select("id")
    .eq("id", userData.user.id)
    .maybeSingle();

  if (!profesor) {
    return respuestaError(403, "FORBIDDEN", "Solo el profesor puede eliminar estudiantes.");
  }

  let body: SolicitudEliminarEstudiante;
  try {
    body = await req.json();
  } catch {
    return respuestaError(400, "INVALID_JSON", "El cuerpo JSON no es válido.");
  }

  const nombreUsuario = (body.nombre_usuario ?? "").trim().toLowerCase();
  if (!nombreUsuario) {
    return respuestaError(400, "VALIDATION_ERROR", "Debes indicar nombre_usuario.");
  }

  // 2. Buscar al estudiante
  const { data: estudiante, error: estError } = await supabaseAdmin
    .from("estudiante")
    .select("id, curso_id")
    .eq("nombre_usuario", nombreUsuario)
    .maybeSingle();

  if (estError || !estudiante) {
    return respuestaError(404, "NOT_FOUND", "El estudiante indicado no existe.");
  }

  // 3. Verificar que el curso del estudiante pertenezca al profesor
  const { data: curso } = await supabaseAdmin
    .from("curso")
    .select("id")
    .eq("id", estudiante.curso_id)
    .eq("profesor_id", profesor.id)
    .maybeSingle();

  if (!curso) {
    return respuestaError(403, "FORBIDDEN", "No tienes permiso para eliminar este estudiante.");
  }

  // 4. Borrar datos dependientes y la fila en estudiante
  await supabaseAdmin.from("coleccion").delete().eq("estudiante_id", estudiante.id);
  await supabaseAdmin.from("canje").delete().eq("estudiante_id", estudiante.id);
  await supabaseAdmin.from("obtencion_carta").delete().eq("estudiante_id", estudiante.id);

  const { error: delEstError } = await supabaseAdmin
    .from("estudiante")
    .delete()
    .eq("id", estudiante.id);

  if (delEstError) {
    return respuestaError(500, "DELETE_FAILED", delEstError.message);
  }

  // 5. Borrar la cuenta de auth.users
  const { error: delAuthError } = await supabaseAdmin.auth.admin.deleteUser(estudiante.id);
  if (delAuthError) {
    return respuestaError(500, "AUTH_DELETE_FAILED", delAuthError.message);
  }

  return respuestaJson({ ok: true, eliminado: nombreUsuario });
});
