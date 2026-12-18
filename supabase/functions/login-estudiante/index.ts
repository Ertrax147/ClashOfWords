import { corsHeaders } from "../_shared/cors.ts";
import { crearClienteAdmin, crearClienteUsuario } from "../_shared/clientes.ts";
import { respuestaError, respuestaJson } from "../_shared/errores.ts";

const CODIGO_CREDENCIALES_INVALIDAS = "INVALID_CREDENTIALS";

interface SolicitudLoginEstudiante {
  nombre_usuario?: string;
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return respuestaError(405, "METHOD_NOT_ALLOWED", "Solo se permite POST.");
  }

  let body: SolicitudLoginEstudiante;
  try {
    body = await req.json();
  } catch {
    return respuestaError(400, "INVALID_JSON", "El cuerpo JSON no es válido.");
  }

  const nombreUsuario = (body.nombre_usuario ?? "").trim().toLowerCase();
  if (!nombreUsuario) {
    return respuestaError(
      401,
      CODIGO_CREDENCIALES_INVALIDAS,
      "Nombre de usuario no encontrado o inactivo.",
    );
  }

  const supabaseAdmin = crearClienteAdmin();

  // 1. Buscar estudiante activo en public.estudiante
  const { data: estudiante, error: estError } = await supabaseAdmin
    .from("estudiante")
    .select("id, nombre_usuario, curso_id, coins, activo, mazo_inicial_entregado")
    .eq("nombre_usuario", nombreUsuario)
    .maybeSingle();

  if (estError || !estudiante || !estudiante.activo) {
    return respuestaError(
      401,
      CODIGO_CREDENCIALES_INVALIDAS,
      "Nombre de usuario no encontrado o inactivo.",
    );
  }

  // 2. Obtener el correo interno en auth.users para emitir una sesión real
  const { data: userData, error: userError } = await supabaseAdmin.auth.admin
    .getUserById(estudiante.id);

  if (userError || !userData.user?.email) {
    return respuestaError(
      500,
      "INTERNAL_ERROR",
      "No se pudo recuperar la cuenta del estudiante.",
    );
  }

  // 3. Generar token de un solo uso y canjearlo por una sesión de Supabase Auth
  const { data: linkData, error: linkError } = await supabaseAdmin.auth.admin
    .generateLink({
      type: "magiclink",
      email: userData.user.email,
    });

  const hashedToken = linkData?.properties?.hashed_token;
  if (linkError || !hashedToken) {
    return respuestaError(
      500,
      "INTERNAL_ERROR",
      "No se pudo generar la sesión del estudiante.",
    );
  }

  const supabaseUsuario = crearClienteUsuario(null);
  const { data: otpData, error: otpError } = await supabaseUsuario.auth
    .verifyOtp({
      type: "magiclink",
      token_hash: hashedToken,
    });

  if (otpError || !otpData.session) {
    return respuestaError(
      500,
      "INTERNAL_ERROR",
      "No se pudo validar la sesión del estudiante.",
    );
  }

  return respuestaJson({
    estudiante: {
      id: estudiante.id,
      nombre_usuario: estudiante.nombre_usuario,
      curso_id: estudiante.curso_id,
      coins: estudiante.coins,
      mazo_inicial_entregado: estudiante.mazo_inicial_entregado,
    },
    session: {
      access_token: otpData.session.access_token,
      refresh_token: otpData.session.refresh_token,
      expires_at: otpData.session.expires_at,
    },
  });
});
