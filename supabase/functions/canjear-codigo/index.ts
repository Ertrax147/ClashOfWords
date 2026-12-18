import { corsHeaders } from "../_shared/cors.ts";
import { crearClienteAdmin, crearClienteUsuario } from "../_shared/clientes.ts";
import { respuestaError, respuestaJson } from "../_shared/errores.ts";
import { CARTAS_POR_SOBRE } from "../_shared/reglas.ts";

interface SolicitudCanjearCodigo {
  codigo?: string;
}

interface CartaCatalogo {
  id: string;
  nombre: string;
  tipo: string;
  rareza: string;
  power: number | null;
  imagen_url: string;
}

const PROBABILIDADES_RAREZA: Array<{ rareza: string; peso: number }> = [
  { rareza: "common", peso: 50 },
  { rareza: "uncommon", peso: 25 },
  { rareza: "rare", peso: 15 },
  { rareza: "epic", peso: 8 },
  { rareza: "legendary", peso: 2 },
];

function sortearCarta(cartas: CartaCatalogo[]): CartaCatalogo {
  const porRareza = new Map<string, CartaCatalogo[]>();
  for (const c of cartas) {
    const lista = porRareza.get(c.rareza) ?? [];
    lista.push(c);
    porRareza.set(c.rareza, lista);
  }

  const tirada = Math.random() * 100;
  let acumulado = 0;
  let rarezaElegida = "common";
  for (const p of PROBABILIDADES_RAREZA) {
    acumulado += p.peso;
    if (tirada < acumulado) {
      rarezaElegida = p.rareza;
      break;
    }
  }

  const candidatas = porRareza.get(rarezaElegida);
  if (candidatas && candidatas.length > 0) {
    return candidatas[Math.floor(Math.random() * candidatas.length)];
  }
  return cartas[Math.floor(Math.random() * cartas.length)];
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

  let body: SolicitudCanjearCodigo;
  try {
    body = await req.json();
  } catch {
    return respuestaError(400, "INVALID_JSON", "El cuerpo JSON no es válido.");
  }

  const codigo = (body.codigo ?? "").trim().toUpperCase();
  if (!codigo) {
    return respuestaError(400, "VALIDATION_ERROR", "Debes ingresar un código.");
  }

  const estudianteId = userData.user.id;
  const supabaseAdmin = crearClienteAdmin();

  // 1. Verificar estudiante activo
  const { data: estudiante, error: estError } = await supabaseAdmin
    .from("estudiante")
    .select("id, coins, activo")
    .eq("id", estudianteId)
    .maybeSingle();

  if (estError || !estudiante || !estudiante.activo) {
    return respuestaError(403, "FORBIDDEN", "Cuenta de estudiante no válida o inactiva.");
  }

  // 2. Buscar el código
  const { data: codigoRow, error: codError } = await supabaseAdmin
    .from("codigo_canje")
    .select("codigo, tipo, cantidad_coins, max_canjes")
    .eq("codigo", codigo)
    .maybeSingle();

  if (codError || !codigoRow) {
    return respuestaError(404, "CODE_NOT_FOUND", "El código ingresado no existe.");
  }

  // 3. Verificar si ya fue canjeado por este estudiante
  const { data: yaCanjeado } = await supabaseAdmin
    .from("canje")
    .select("codigo")
    .eq("codigo", codigo)
    .eq("estudiante_id", estudianteId)
    .maybeSingle();

  if (yaCanjeado) {
    return respuestaError(
      409,
      "CODE_ALREADY_REDEEMED",
      "Ya canjeaste este código anteriormente.",
    );
  }

  // 4. Verificar cupos disponibles
  const { count: canjesActuales } = await supabaseAdmin
    .from("canje")
    .select("*", { count: "exact", head: true })
    .eq("codigo", codigo);

  if ((canjesActuales ?? 0) >= codigoRow.max_canjes) {
    return respuestaError(
      409,
      "CODE_EXHAUSTED",
      "Este código ya alcanzó el límite máximo de canjes.",
    );
  }

  // 5. Registrar el canje (PRIMARY KEY evita doble canje concurrente)
  const { error: canjeError } = await supabaseAdmin
    .from("canje")
    .insert({ codigo, estudiante_id: estudianteId });

  if (canjeError) {
    return respuestaError(
      409,
      "CODE_ALREADY_REDEEMED",
      "Ya canjeaste este código anteriormente.",
    );
  }

  // 6. Entregar recompensa según tipo
  if (codigoRow.tipo === "coins") {
    const bono = codigoRow.cantidad_coins ?? 0;
    const nuevoSaldo = estudiante.coins + bono;
    await supabaseAdmin
      .from("estudiante")
      .update({ coins: nuevoSaldo })
      .eq("id", estudianteId);

    return respuestaJson({
      tipo: "coins",
      coins_ganadas: bono,
      coins_totales: nuevoSaldo,
    });
  }

  // Tipo "sobre": sortear CARTAS_POR_SOBRE cartas activas (sin initial_effect)
  const { data: catalogo, error: catError } = await supabaseAdmin
    .from("carta")
    .select("id, nombre, tipo, rareza, power, imagen_url")
    .eq("activa", true)
    .neq("tipo", "initial_effect");

  if (catError || !catalogo || catalogo.length === 0) {
    return respuestaError(
      503,
      "SERVICE_UNAVAILABLE",
      "No hay cartas disponibles en el catálogo.",
    );
  }

  const sorteadas: CartaCatalogo[] = [];
  for (let i = 0; i < CARTAS_POR_SOBRE; i++) {
    sorteadas.push(sortearCarta(catalogo as CartaCatalogo[]));
  }

  const conteo = new Map<string, number>();
  for (const c of sorteadas) {
    conteo.set(c.id, (conteo.get(c.id) ?? 0) + 1);
  }

  for (const [cartaId, extra] of conteo.entries()) {
    const { data: existente } = await supabaseAdmin
      .from("coleccion")
      .select("cantidad")
      .eq("estudiante_id", estudianteId)
      .eq("carta_id", cartaId)
      .maybeSingle();

    if (existente) {
      await supabaseAdmin
        .from("coleccion")
        .update({ cantidad: existente.cantidad + extra })
        .eq("estudiante_id", estudianteId)
        .eq("carta_id", cartaId);
    } else {
      await supabaseAdmin
        .from("coleccion")
        .insert({ estudiante_id: estudianteId, carta_id: cartaId, cantidad: extra });
    }
  }

  const referenciaId = crypto.randomUUID();
  await supabaseAdmin.from("obtencion_carta").insert(
    sorteadas.map((c) => ({
      estudiante_id: estudianteId,
      carta_id: c.id,
      origen: "codigo",
      referencia_id: referenciaId,
    })),
  );

  return respuestaJson({
    tipo: "sobre",
    referencia_id: referenciaId,
    cartas: sorteadas,
  });
});
