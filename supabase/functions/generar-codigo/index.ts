import { corsHeaders } from "../_shared/cors.ts";
import { crearClienteAdmin, crearClienteUsuario } from "../_shared/clientes.ts";
import { respuestaError, respuestaJson } from "../_shared/errores.ts";

interface SolicitudGenerarCodigo {
  tipo?: "coins" | "sobre";
  cantidad_coins?: number;
  max_canjes?: number;
}

function generarCodigoAleatorio(): string {
  const alfabeto = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  const bytes = crypto.getRandomValues(new Uint8Array(6));
  const sufijo = Array.from(bytes).map((b) => alfabeto[b % alfabeto.length]).join("");
  return `COW-${sufijo}`;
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
  const { data: profesor } = await supabaseAdmin
    .from("profesor")
    .select("id")
    .eq("id", userData.user.id)
    .maybeSingle();

  if (!profesor) {
    return respuestaError(403, "FORBIDDEN", "Solo el profesor puede generar códigos.");
  }

  let body: SolicitudGenerarCodigo;
  try {
    body = await req.json();
  } catch {
    return respuestaError(400, "INVALID_JSON", "El cuerpo JSON no es válido.");
  }

  const tipo = body.tipo;
  const maxCanjes = Number(body.max_canjes);
  const cantidadCoins = tipo === "coins" ? Number(body.cantidad_coins) : null;

  if (tipo !== "coins" && tipo !== "sobre") {
    return respuestaError(400, "VALIDATION_ERROR", "El tipo debe ser 'coins' o 'sobre'.");
  }
  if (!Number.isInteger(maxCanjes) || maxCanjes <= 0) {
    return respuestaError(400, "VALIDATION_ERROR", "max_canjes debe ser un entero mayor que 0.");
  }
  if (tipo === "coins" && (!Number.isInteger(cantidadCoins) || (cantidadCoins ?? 0) <= 0)) {
    return respuestaError(400, "VALIDATION_ERROR", "cantidad_coins debe ser un entero mayor que 0.");
  }

  let codigo = "";
  let creado = null;

  for (let intento = 0; intento < 5; intento++) {
    codigo = generarCodigoAleatorio();
    const { data, error } = await supabaseAdmin
      .from("codigo_canje")
      .insert({
        codigo,
        profesor_id: profesor.id,
        tipo,
        cantidad_coins: cantidadCoins,
        max_canjes: maxCanjes,
      })
      .select("codigo, tipo, cantidad_coins, max_canjes, creado_en")
      .maybeSingle();

    if (!error && data) {
      creado = data;
      break;
    }
  }

  if (!creado) {
    return respuestaError(500, "INTERNAL_ERROR", "No se pudo generar un código único.");
  }

  return respuestaJson({ codigo: creado }, 201);
});
