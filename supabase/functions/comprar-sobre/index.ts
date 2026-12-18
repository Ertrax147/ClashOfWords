import { corsHeaders } from "../_shared/cors.ts";
import { crearClienteAdmin, crearClienteUsuario } from "../_shared/clientes.ts";
import { respuestaError, respuestaJson } from "../_shared/errores.ts";
import { CARTAS_POR_SOBRE, COSTO_SOBRE } from "../_shared/reglas.ts";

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

function esUuid(valor: string): boolean {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(valor);
}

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

  // 2. Idempotencia opcional mediante Idempotency-Key (UUID)
  const rawKey = req.headers.get("Idempotency-Key")?.trim() ?? "";
  const referenciaId = esUuid(rawKey) ? rawKey : crypto.randomUUID();

  if (esUuid(rawKey)) {
    const { data: previas } = await supabaseAdmin
      .from("obtencion_carta")
      .select("carta_id")
      .eq("estudiante_id", estudianteId)
      .eq("origen", "sobre")
      .eq("referencia_id", referenciaId);

    if (previas && previas.length > 0) {
      const ids = previas.map((p) => p.carta_id);
      const { data: cartasPrevias } = await supabaseAdmin
        .from("carta")
        .select("id, nombre, tipo, rareza, power, imagen_url")
        .in("id", ids);

      return respuestaJson({
        coins_restantes: estudiante.coins,
        cartas: cartasPrevias ?? [],
        idempotente: true,
      });
    }
  }

  // 3. Verificar saldo suficiente
  if (estudiante.coins < COSTO_SOBRE) {
    return respuestaError(
      409,
      "INSUFFICIENT_COINS",
      `Necesitas al menos ${COSTO_SOBRE} coins para comprar un sobre.`,
    );
  }

  // 4. Obtener cartas activas elegibles (excluyendo initial_effect)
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

  // 5. Descuento atómico de coins
  const nuevoSaldo = estudiante.coins - COSTO_SOBRE;
  const { data: actualizado, error: updError } = await supabaseAdmin
    .from("estudiante")
    .update({ coins: nuevoSaldo })
    .eq("id", estudianteId)
    .gte("coins", COSTO_SOBRE)
    .select("coins")
    .maybeSingle();

  if (updError || !actualizado) {
    return respuestaError(
      409,
      "INSUFFICIENT_COINS",
      "No tienes coins suficientes para comprar el sobre.",
    );
  }

  // 6. Sortear cartas
  const sorteadas: CartaCatalogo[] = [];
  for (let i = 0; i < CARTAS_POR_SOBRE; i++) {
    sorteadas.push(sortearCarta(catalogo as CartaCatalogo[]));
  }

  // 7. Agrupar cantidades para actualizar public.coleccion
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

  // 8. Registrar en public.obtencion_carta
  await supabaseAdmin.from("obtencion_carta").insert(
    sorteadas.map((c) => ({
      estudiante_id: estudianteId,
      carta_id: c.id,
      origen: "sobre",
      referencia_id: referenciaId,
    })),
  );

  return respuestaJson({
    coins_restantes: actualizado.coins,
    referencia_id: referenciaId,
    cartas: sorteadas,
  });
});
