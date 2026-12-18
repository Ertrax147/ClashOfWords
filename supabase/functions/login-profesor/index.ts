import { corsHeaders } from "../_shared/cors.ts";
import { crearClienteAdmin, crearClienteUsuario } from "../_shared/clientes.ts";
import { respuestaError, respuestaJson } from "../_shared/errores.ts";

const CODIGO_CREDENCIALES_INVALIDAS = "INVALID_CREDENTIALS";
const PBKDF2_ITERACIONES = 100_000;

interface SolicitudLoginProfesor {
  paso?: "credenciales" | "verificar_pin";
  email?: string;
  password?: string;
  pin?: string;
}

function textoABytes(texto: string): Uint8Array {
  return new TextEncoder().encode(texto);
}

function hexABytes(hex: string): Uint8Array | null {
  if (hex.length === 0 || hex.length % 2 !== 0 || !/^[0-9a-fA-F]+$/.test(hex)) {
    return null;
  }
  const bytes = new Uint8Array(hex.length / 2);
  for (let i = 0; i < bytes.length; i++) {
    bytes[i] = parseInt(hex.slice(i * 2, i * 2 + 2), 16);
  }
  return bytes;
}

function comparacionConstante(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff === 0;
}

/**
 * Verifica un PIN contra un hash con formato `pbkdf2_sha256$<iteraciones>$<saltHex>$<hashHex>`.
 */
async function verificarPinHash(pin: string, pinHashAlmacenado: string): Promise<boolean> {
  const partes = pinHashAlmacenado.split("$");
  if (partes.length !== 4 || partes[0] !== "pbkdf2_sha256") {
    return false;
  }
  const iteraciones = Number(partes[1]);
  const salt = hexABytes(partes[2]);
  const esperado = hexABytes(partes[3]);
  if (!Number.isInteger(iteraciones) || iteraciones <= 0 || !salt || !esperado) {
    return false;
  }

  const claveBase = await crypto.subtle.importKey(
    "raw",
    textoABytes(pin),
    "PBKDF2",
    false,
    ["deriveBits"],
  );
  const bits = await crypto.subtle.deriveBits(
    {
      name: "PBKDF2",
      salt,
      iterations: iteraciones,
      hash: "SHA-256",
    },
    claveBase,
    esperado.length * 8,
  );
  return comparacionConstante(new Uint8Array(bits), esperado);
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return respuestaError(405, "METHOD_NOT_ALLOWED", "Solo se permite POST.");
  }

  let body: SolicitudLoginProfesor;
  try {
    body = await req.json();
  } catch {
    return respuestaError(400, "INVALID_JSON", "El cuerpo JSON no es válido.");
  }

  const paso = body.paso ?? "credenciales";
  const email = (body.email ?? "").trim().toLowerCase();
  const password = body.password ?? "";

  if (!email || !password) {
    return respuestaError(
      401,
      CODIGO_CREDENCIALES_INVALIDAS,
      "Credenciales o código de seguridad incorrectos.",
    );
  }

  if (paso !== "credenciales" && paso !== "verificar_pin") {
    return respuestaError(400, "INVALID_STEP", "Paso de autenticación no soportado.");
  }

  // 1. Validar credenciales contra Supabase Auth
  const supabaseUsuario = crearClienteUsuario(null);
  const { data: authData, error: authError } =
    await supabaseUsuario.auth.signInWithPassword({ email, password });

  if (authError || !authData.user || !authData.session) {
    return respuestaError(
      401,
      CODIGO_CREDENCIALES_INVALIDAS,
      "Credenciales o código de seguridad incorrectos.",
    );
  }

  // 2. Verificar que el usuario pertenezca a la tabla public.profesor
  const supabaseAdmin = crearClienteAdmin();
  const { data: profesor, error: profesorError } = await supabaseAdmin
    .from("profesor")
    .select("id, nombre_usuario, pin_hash")
    .eq("id", authData.user.id)
    .maybeSingle();

  if (profesorError || !profesor || !profesor.pin_hash) {
    return respuestaError(
      401,
      CODIGO_CREDENCIALES_INVALIDAS,
      "Credenciales o código de seguridad incorrectos.",
    );
  }

  // Paso 1: credenciales válidas, solicitar PIN sin entregar aún tokens de sesión
  if (paso === "credenciales") {
    return respuestaJson({
      requiere_pin: true,
      profesor: {
        id: profesor.id,
        nombre_usuario: profesor.nombre_usuario,
      },
    });
  }

  // Paso 2: validar PIN contra pin_hash y entregar sesión completa
  const pin = (body.pin ?? "").trim();
  const pinValido = pin.length > 0 && await verificarPinHash(pin, profesor.pin_hash);
  if (!pinValido) {
    return respuestaError(
      401,
      CODIGO_CREDENCIALES_INVALIDAS,
      "Credenciales o código de seguridad incorrectos.",
    );
  }

  return respuestaJson({
    profesor: {
      id: profesor.id,
      nombre_usuario: profesor.nombre_usuario,
    },
    session: {
      access_token: authData.session.access_token,
      refresh_token: authData.session.refresh_token,
      expires_at: authData.session.expires_at,
    },
  });
});
