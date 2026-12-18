// Reglas de negocio compartidas entre Edge Functions (Tareas 5, 6 y 7).
export const COSTO_SOBRE = 50;
export const CARTAS_POR_SOBRE = 3;
export const MIN_CARTAS_MAZO = 20;
export const MAX_CARTAS_MAZO = 25;
export const MAX_COPIAS_CARTA = 3;

export type ReglaMazo =
  | "DECK_SIZE"
  | "MAX_COPIES"
  | "INITIAL_EFFECT_COUNT"
  | "CARD_NOT_OWNED"
  | "CARD_INACTIVE";

export interface CartaMazoInput {
  carta_id: string;
  cantidad: number;
}

export interface CartaCatalogoValidacion {
  id: string;
  tipo: string;
  activa: boolean;
}

export interface ViolacionMazo {
  regla: ReglaMazo;
  mensaje: string;
  carta_id?: string;
  actual?: number;
  esperado?: number;
}

export interface ParametrosValidacionMazo {
  cartas: CartaMazoInput[];
  initialEffectId: string | null | undefined;
  catalogoPorId: Map<string, CartaCatalogoValidacion>;
  coleccionPorId: Map<string, number>;
}

/**
 * Valida un mazo según RF-03 (tamaño, máximo de copias, Initial Effect único,
 * cartas activas y posesión en la colección del estudiante).
 *
 * Devuelve la lista de reglas incumplidas; vacía si el mazo es válido.
 */
export function validarMazo({
  cartas,
  initialEffectId,
  catalogoPorId,
  coleccionPorId,
}: ParametrosValidacionMazo): ViolacionMazo[] {
  const violaciones: ViolacionMazo[] = [];

  const copiasPorCarta = new Map<string, number>();
  let totalCartas = 0;
  let initialEffectEnMazo = false;

  for (const entrada of cartas) {
    const id = entrada.carta_id;
    const cantidad = entrada.cantidad;
    if (cantidad <= 0) continue;
    totalCartas += cantidad;
    copiasPorCarta.set(id, (copiasPorCarta.get(id) ?? 0) + cantidad);
    const meta = catalogoPorId.get(id);
    if (meta?.tipo === "initial_effect") {
      initialEffectEnMazo = true;
    }
  }

  // 1. DECK_SIZE: 20 a 25 cartas sin contar el Initial Effect
  if (totalCartas < MIN_CARTAS_MAZO || totalCartas > MAX_CARTAS_MAZO) {
    violaciones.push({
      regla: "DECK_SIZE",
      mensaje:
        `El mazo tiene ${totalCartas} cartas; debe tener entre ${MIN_CARTAS_MAZO} y ${MAX_CARTAS_MAZO}.`,
      actual: totalCartas,
      esperado: totalCartas < MIN_CARTAS_MAZO ? MIN_CARTAS_MAZO : MAX_CARTAS_MAZO,
    });
  }

  // 2. MAX_COPIES: máximo 3 copias por carta
  for (const [cartaId, copias] of copiasPorCarta.entries()) {
    if (copias > MAX_COPIAS_CARTA) {
      violaciones.push({
        regla: "MAX_COPIES",
        mensaje:
          `La carta '${cartaId}' tiene ${copias} copias; el máximo es ${MAX_COPIAS_CARTA}.`,
        carta_id: cartaId,
        actual: copias,
        esperado: MAX_COPIAS_CARTA,
      });
    }
  }

  // 3. INITIAL_EFFECT_COUNT: exactamente 1 Initial Effect válido y ninguno en cartas
  const ieId = (initialEffectId ?? "").trim();
  const ieMeta = ieId ? catalogoPorId.get(ieId) : undefined;
  if (!ieId || !ieMeta || ieMeta.tipo !== "initial_effect" || initialEffectEnMazo) {
    violaciones.push({
      regla: "INITIAL_EFFECT_COUNT",
      mensaje: "El mazo debe tener exactamente 1 Initial Effect válido.",
      ...(ieId ? { carta_id: ieId } : {}),
    });
  }

  // 4. CARD_INACTIVE: ninguna carta desactivada (reportada una sola vez por id)
  const inactivasReportadas = new Set<string>();
  for (const cartaId of copiasPorCarta.keys()) {
    const meta = catalogoPorId.get(cartaId);
    if (meta && !meta.activa && !inactivasReportadas.has(cartaId)) {
      inactivasReportadas.add(cartaId);
      violaciones.push({
        regla: "CARD_INACTIVE",
        mensaje: `La carta '${cartaId}' fue desactivada por el profesor.`,
        carta_id: cartaId,
      });
    }
  }
  if (ieMeta && !ieMeta.activa && !inactivasReportadas.has(ieMeta.id)) {
    inactivasReportadas.add(ieMeta.id);
    violaciones.push({
      regla: "CARD_INACTIVE",
      mensaje: `El Initial Effect '${ieMeta.id}' fue desactivado por el profesor.`,
      carta_id: ieMeta.id,
    });
  }

  // 5. CARD_NOT_OWNED: el estudiante debe poseer suficientes copias en coleccion
  for (const [cartaId, requeridas] of copiasPorCarta.entries()) {
    const poseidas = coleccionPorId.get(cartaId) ?? 0;
    if (requeridas > poseidas) {
      violaciones.push({
        regla: "CARD_NOT_OWNED",
        mensaje:
          `Solo tienes ${poseidas} copias de '${cartaId}' en tu colección (intentas usar ${requeridas}).`,
        carta_id: cartaId,
        actual: poseidas,
        esperado: requeridas,
      });
    }
  }
  if (ieMeta && ieMeta.tipo === "initial_effect") {
    const poseidasIe = coleccionPorId.get(ieMeta.id) ?? 0;
    if (poseidasIe < 1) {
      violaciones.push({
        regla: "CARD_NOT_OWNED",
        mensaje: `No tienes el Initial Effect '${ieMeta.id}' en tu colección.`,
        carta_id: ieMeta.id,
        actual: poseidasIe,
        esperado: 1,
      });
    }
  }

  return violaciones;
}
