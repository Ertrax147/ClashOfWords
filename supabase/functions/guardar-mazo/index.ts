import { corsHeaders } from "../_shared/cors.ts";
import { crearClienteAdmin, crearClienteUsuario } from "../_shared/clientes.ts";
import { respuestaError, respuestaJson } from "../_shared/errores.ts";
import {
  type CartaCatalogoValidacion,
  type CartaMazoInput,
  validarMazo,
} from "../_shared/reglas.ts";

interface SolicitudGuardarMazo {
  id?: string;
  mazo_id?: string;
  nombre?: string;
  initial_effect_id?: string | null;
  cartas?: Array<{ carta_id?: unknown; cantidad?: unknown }>;
}

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function extraerMazoIdDeRuta(urlStr: string): string | null {
  try {
    const pathname = new URL(urlStr).pathname;
    const match = pathname.match(/\/guardar-mazo\/([^/]+)\/?$/);
    return match ? decodeURIComponent(match[1]).trim() : null;
  } catch {
    return null;
  }
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "PUT" && req.method !== "POST") {
    return respuestaError(
      405,
      "METHOD_NOT_ALLOWED",
      "Solo se permite PUT o POST.",
    );
  }

  const authHeader = req.headers.get("Authorization");
  if (!authHeader) {
    return respuestaError(
      401,
      "UNAUTHENTICATED",
      "Se requiere sesión de estudiante.",
    );
  }

  const supabaseUsuario = crearClienteUsuario(authHeader);
  const { data: userData, error: userError } = await supabaseUsuario.auth
    .getUser();
  if (userError || !userData.user) {
    return respuestaError(
      401,
      "UNAUTHENTICATED",
      "Sesión inválida o expirada.",
    );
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
    return respuestaError(
      403,
      "FORBIDDEN",
      "Cuenta de estudiante no válida o inactiva.",
    );
  }

  // 2. Parsear y validar estructura básica del cuerpo
  let body: SolicitudGuardarMazo;
  try {
    body = await req.json();
  } catch {
    return respuestaError(400, "INVALID_JSON", "El cuerpo JSON no es válido.");
  }

  const mazoIdRuta = extraerMazoIdDeRuta(req.url);
  const mazoIdBody = (body.id ?? body.mazo_id ?? "").trim();
  if (
    mazoIdRuta &&
    mazoIdBody &&
    mazoIdRuta.toLowerCase() !== mazoIdBody.toLowerCase()
  ) {
    return respuestaError(
      400,
      "VALIDATION_ERROR",
      "El id de la ruta no coincide con el del cuerpo.",
    );
  }

  const mazoId = (mazoIdRuta ?? mazoIdBody).toLowerCase();
  if (!UUID_REGEX.test(mazoId)) {
    return respuestaError(
      400,
      "VALIDATION_ERROR",
      "El id del mazo debe ser un UUID válido.",
    );
  }

  const nombre = typeof body.nombre === "string" ? body.nombre.trim() : "";
  if (!nombre) {
    return respuestaError(
      400,
      "VALIDATION_ERROR",
      "El nombre del mazo no puede estar vacío.",
    );
  }

  if (!Array.isArray(body.cartas)) {
    return respuestaError(
      400,
      "VALIDATION_ERROR",
      "El campo cartas debe ser un arreglo.",
    );
  }

  const conteoNormalizado = new Map<string, number>();
  for (const item of body.cartas) {
    if (!item || typeof item !== "object") {
      return respuestaError(
        400,
        "VALIDATION_ERROR",
        "Cada carta del mazo debe ser un objeto válido.",
      );
    }
    const cartaId = typeof item.carta_id === "string"
      ? item.carta_id.trim()
      : "";
    const cantidad = item.cantidad;
    if (
      !cartaId ||
      typeof cantidad !== "number" ||
      !Number.isInteger(cantidad) ||
      cantidad <= 0
    ) {
      return respuestaError(
        400,
        "VALIDATION_ERROR",
        "Cada carta debe incluir carta_id y una cantidad entera positiva.",
      );
    }
    conteoNormalizado.set(
      cartaId,
      (conteoNormalizado.get(cartaId) ?? 0) + cantidad,
    );
  }

  const cartasNormalizadas: CartaMazoInput[] = Array.from(
    conteoNormalizado.entries(),
  ).map(([carta_id, cantidad]) => ({ carta_id, cantidad }));

  const initialEffectId = typeof body.initial_effect_id === "string"
    ? body.initial_effect_id.trim()
    : "";

  // 3. Verificar propiedad si el mazo ya existía
  const { data: mazoExistente, error: mazoErr } = await supabaseAdmin
    .from("mazo")
    .select("id, estudiante_id")
    .eq("id", mazoId)
    .maybeSingle();

  if (mazoErr) {
    return respuestaError(
      500,
      "INTERNAL_ERROR",
      "No se pudo verificar el mazo.",
    );
  }
  if (mazoExistente && mazoExistente.estudiante_id !== estudianteId) {
    return respuestaError(
      403,
      "FORBIDDEN",
      "No puedes modificar el mazo de otro estudiante.",
    );
  }

  // 4. Consultar catálogo de las cartas referenciadas
  const idsConsultar = new Set<string>(conteoNormalizado.keys());
  if (initialEffectId) {
    idsConsultar.add(initialEffectId);
  }

  const catalogoPorId = new Map<string, CartaCatalogoValidacion>();
  if (idsConsultar.size > 0) {
    const { data: filasCatalogo, error: catError } = await supabaseAdmin
      .from("carta")
      .select("id, tipo, activa")
      .in("id", Array.from(idsConsultar));

    if (catError) {
      return respuestaError(
        500,
        "INTERNAL_ERROR",
        "No se pudo consultar el catálogo de cartas.",
      );
    }

    for (const fila of (filasCatalogo ?? []) as CartaCatalogoValidacion[]) {
      catalogoPorId.set(fila.id, fila);
    }
  }

  // Verificar que las cartas del mazo existan en el catálogo
  for (const cartaId of conteoNormalizado.keys()) {
    if (!catalogoPorId.has(cartaId)) {
      return respuestaError(
        400,
        "VALIDATION_ERROR",
        `La carta '${cartaId}' no existe en el catálogo.`,
        { carta_id: cartaId },
      );
    }
  }

  // 5. Consultar colección del estudiante
  const { data: filasColeccion, error: colError } = await supabaseAdmin
    .from("coleccion")
    .select("carta_id, cantidad")
    .eq("estudiante_id", estudianteId);

  if (colError) {
    return respuestaError(
      500,
      "INTERNAL_ERROR",
      "No se pudo consultar la colección del estudiante.",
    );
  }

  const coleccionPorId = new Map<string, number>();
  for (
    const fila of (filasColeccion ?? []) as Array<
      { carta_id: string; cantidad: number }
    >
  ) {
    coleccionPorId.set(fila.carta_id, fila.cantidad);
  }

  // 6. Validar reglas de negocio (RF-03 + posesión en colección)
  const violaciones = validarMazo({
    cartas: cartasNormalizadas,
    initialEffectId,
    catalogoPorId,
    coleccionPorId,
  });

  if (violaciones.length > 0) {
    const principal = violaciones[0];
    return respuestaError(
      422,
      "DECK_RULE_VIOLATION",
      principal.mensaje,
      {
        regla: principal.regla,
        reglas: Array.from(new Set(violaciones.map((v) => v.regla))),
        errores: violaciones,
      },
    );
  }

  // 7. Guardar atómicamente en mazo y mazo_carta vía RPC
  const { data: mazoGuardado, error: rpcError } = await supabaseAdmin.rpc(
    "guardar_mazo",
    {
      p_mazo_id: mazoId,
      p_estudiante_id: estudianteId,
      p_nombre: nombre,
      p_initial_effect_id: initialEffectId,
      p_cartas: cartasNormalizadas,
    },
  );

  if (rpcError || !Array.isArray(mazoGuardado) || mazoGuardado.length === 0) {
    return respuestaError(
      500,
      "INTERNAL_ERROR",
      "No se pudo guardar el mazo.",
    );
  }

  const filaMazo = mazoGuardado[0] as {
    id: string;
    nombre: string;
    initial_effect_id: string;
    activo: boolean;
    actualizado_en: string;
  };

  return respuestaJson({
    mazo: {
      ...filaMazo,
      cartas: cartasNormalizadas,
    },
  });
});
