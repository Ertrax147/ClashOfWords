import { corsHeaders } from "../_shared/cors.ts";
import { crearClienteAdmin, crearClienteUsuario } from "../_shared/clientes.ts";
import { respuestaError, respuestaJson } from "../_shared/errores.ts";

interface SolicitudCrearEstudiante {
  nombre_usuario?: string;
  curso_id?: string;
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
    return respuestaError(403, "FORBIDDEN", "Solo el profesor puede crear estudiantes.");
  }

  let body: SolicitudCrearEstudiante;
  try {
    body = await req.json();
  } catch {
    return respuestaError(400, "INVALID_JSON", "El cuerpo JSON no es válido.");
  }

  const nombreUsuario = (body.nombre_usuario ?? "").trim().toLowerCase();
  const cursoId = (body.curso_id ?? "").trim();

  if (!nombreUsuario || !cursoId) {
    return respuestaError(
      400,
      "VALIDATION_ERROR",
      "Debes indicar nombre_usuario y curso_id.",
    );
  }

  // 2. Verificar que el curso pertenezca al profesor
  const { data: curso } = await supabaseAdmin
    .from("curso")
    .select("id")
    .eq("id", cursoId)
    .eq("profesor_id", profesor.id)
    .maybeSingle();

  if (!curso) {
    return respuestaError(404, "NOT_FOUND", "El curso indicado no existe.");
  }

  // 3. Verificar disponibilidad del nombre_usuario
  const { data: existente } = await supabaseAdmin
    .from("estudiante")
    .select("id")
    .eq("nombre_usuario", nombreUsuario)
    .maybeSingle();

  if (existente) {
    return respuestaError(
      409,
      "USERNAME_TAKEN",
      "Ese nombre de usuario ya está en uso.",
    );
  }

  // 4. Crear cuenta interna en auth.users sin datos personales (RNF-05)
  const emailInterno = `${nombreUsuario}.${crypto.randomUUID().slice(0, 8)}@estudiantes.clashofwords.local`;
  const passwordAleatoria = crypto.randomUUID() + crypto.randomUUID();

  const { data: authCreado, error: authError } = await supabaseAdmin.auth.admin
    .createUser({
      email: emailInterno,
      password: passwordAleatoria,
      email_confirm: true,
      user_metadata: {
        rol: "estudiante",
        nombre_usuario: nombreUsuario,
      },
    });

  if (authError || !authCreado.user) {
    return respuestaError(
      500,
      "INTERNAL_ERROR",
      "No se pudo crear la cuenta del estudiante.",
    );
  }

  // 5. Insertar perfil en public.estudiante
  const { data: estudiante, error: insertError } = await supabaseAdmin
    .from("estudiante")
    .insert({
      id: authCreado.user.id,
      curso_id: curso.id,
      nombre_usuario: nombreUsuario,
      coins: 100,
      activo: true,
      mazo_inicial_entregado: false,
    })
    .select("id, curso_id, nombre_usuario, coins, activo, mazo_inicial_entregado")
    .single();

  if (insertError || !estudiante) {
    // Compensación: eliminar el usuario de Auth si falla la inserción en tabla
    await supabaseAdmin.auth.admin.deleteUser(authCreado.user.id);
    return respuestaError(
      500,
      "INTERNAL_ERROR",
      "No se pudo registrar el perfil del estudiante.",
    );
  }

  return respuestaJson({ estudiante }, 201);
});
