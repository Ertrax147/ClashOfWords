import { corsHeaders } from "../_shared/cors.ts";
import { crearClienteAdmin, crearClienteUsuario } from "../_shared/clientes.ts";
import { respuestaError, respuestaJson } from "../_shared/errores.ts";

interface CartaCatalogo {
  id: string;
  nombre: string;
  tipo: string;
  rareza: string;
  power: number | null;
  imagen_url: string;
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

  // 1. Verificar estudiante activo
  const { data: estudiante, error: estError } = await supabaseAdmin
    .from("estudiante")
    .select("id, activo")
    .eq("id", estudianteId)
    .maybeSingle();

  if (estError || !estudiante || !estudiante.activo) {
    return respuestaError(403, "FORBIDDEN", "Cuenta de estudiante no válida o inactiva.");
  }

  // 2. Idempotencia: si ya tiene un mazo, no volver a entregar
  const { data: mazoExistente } = await supabaseAdmin
    .from("mazo")
    .select("id, nombre, initial_effect_id, activo")
    .eq("estudiante_id", estudianteId)
    .limit(1)
    .maybeSingle();

  if (mazoExistente) {
    return respuestaJson({
      ya_entregado: true,
      mazo: mazoExistente,
    });
  }

  // 3. Buscar initial_effect activo
  const { data: initialEffect } = await supabaseAdmin
    .from("carta")
    .select("id, nombre, tipo, rareza, power, imagen_url")
    .eq("activa", true)
    .eq("tipo", "initial_effect")
    .limit(1)
    .maybeSingle();

  if (!initialEffect) {
    return respuestaError(
      503,
      "SERVICE_UNAVAILABLE",
      "No hay una carta initial_effect activa en el catálogo.",
    );
  }

  // 4. Buscar hasta 10 cartas activas (excluyendo initial_effect)
  const { data: cartasBase } = await supabaseAdmin
    .from("carta")
    .select("id, nombre, tipo, rareza, power, imagen_url")
    .eq("activa", true)
    .neq("tipo", "initial_effect")
    .order("rareza", { ascending: true })
    .limit(10);

  const seleccion = (cartasBase ?? []) as CartaCatalogo[];
  if (seleccion.length === 0) {
    return respuestaError(
      503,
      "SERVICE_UNAVAILABLE",
      "No hay cartas disponibles para el mazo inicial.",
    );
  }

  // 5. Crear el mazo activo
  const mazoId = crypto.randomUUID();
  const { data: mazoCreado, error: mazoError } = await supabaseAdmin
    .from("mazo")
    .insert({
      id: mazoId,
      estudiante_id: estudianteId,
      nombre: "Mazo Inicial",
      initial_effect_id: initialEffect.id,
      activo: true,
    })
    .select("id, nombre, initial_effect_id, activo")
    .single();

  if (mazoError || !mazoCreado) {
    return respuestaError(500, "INTERNAL_ERROR", "No se pudo crear el mazo inicial.");
  }

  // 6. Insertar en coleccion, obtencion_carta y mazo_carta
  const todas = [initialEffect as CartaCatalogo, ...seleccion];
  await supabaseAdmin.from("coleccion").upsert(
    todas.map((c) => ({
      estudiante_id: estudianteId,
      carta_id: c.id,
      cantidad: 1,
    })),
    { onConflict: "estudiante_id,carta_id" },
  );

  await supabaseAdmin.from("obtencion_carta").insert(
    todas.map((c) => ({
      estudiante_id: estudianteId,
      carta_id: c.id,
      origen: "inicial",
      referencia_id: mazoId,
    })),
  );

  await supabaseAdmin.from("mazo_carta").insert(
    seleccion.map((c) => ({
      mazo_id: mazoId,
      carta_id: c.id,
      cantidad: 1,
    })),
  );

  return respuestaJson(
    {
      ya_entregado: false,
      mazo: mazoCreado,
      cartas: todas,
    },
    201,
  );
});
