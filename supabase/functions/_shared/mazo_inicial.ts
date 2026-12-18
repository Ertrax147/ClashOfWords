// Validación del mazo inicial que envía la tablet (API-11, RF-11).
import { MAX_CARTAS_MAZO, MAX_COPIAS_CARTA, MIN_CARTAS_MAZO } from "./reglas.ts";

export interface CartaMazoInicial {
  carta_id: string;
  cantidad: number;
}

export interface CartaCatalogoMazo {
  id: string;
  tipo: string;
  activa: boolean;
}

/**
 * Normaliza y valida la lista de cartas: agrupa ids repetidos y comprueba
 * tamaño (20 a 25), máximo de copias, que las cartas existan, estén activas
 * y no sean Initial Effects, y que el Initial Effect sí lo sea.
 * Devuelve las cartas agrupadas o el motivo del rechazo.
 */
export function validarMazoInicial(
  cartasEntrada: unknown,
  initialEffectId: unknown,
  catalogoPorId: Map<string, CartaCatalogoMazo>,
): { ok: true; cartas: CartaMazoInicial[] } | { ok: false; regla: string; mensaje: string } {
  if (!Array.isArray(cartasEntrada)) {
    return { ok: false, regla: "VALIDATION_ERROR", mensaje: "cartas debe ser una lista." };
  }
  if (typeof initialEffectId !== "string" || initialEffectId.trim().length === 0) {
    return { ok: false, regla: "INITIAL_EFFECT_COUNT", mensaje: "Falta el Initial Effect." };
  }

  const porCarta = new Map<string, number>();
  for (const item of cartasEntrada) {
    const c = item as { carta_id?: unknown; cantidad?: unknown };
    const cantidad = c?.cantidad ?? 1;
    if (
      typeof c?.carta_id !== "string" || typeof cantidad !== "number" ||
      !Number.isInteger(cantidad) || cantidad < 1
    ) {
      return {
        ok: false,
        regla: "VALIDATION_ERROR",
        mensaje: "Cada carta necesita carta_id y una cantidad entera positiva.",
      };
    }
    porCarta.set(c.carta_id, (porCarta.get(c.carta_id) ?? 0) + cantidad);
  }

  const total = [...porCarta.values()].reduce((a, b) => a + b, 0);
  if (total < MIN_CARTAS_MAZO || total > MAX_CARTAS_MAZO) {
    return {
      ok: false,
      regla: "DECK_SIZE",
      mensaje: `El mazo debe tener entre ${MIN_CARTAS_MAZO} y ${MAX_CARTAS_MAZO} cartas.`,
    };
  }

  for (const [id, cantidad] of porCarta) {
    const carta = catalogoPorId.get(id);
    if (!carta) {
      return { ok: false, regla: "CARD_NOT_FOUND", mensaje: `La carta ${id} no existe.` };
    }
    if (!carta.activa) {
      return { ok: false, regla: "CARD_INACTIVE", mensaje: `La carta ${id} está desactivada.` };
    }
    if (carta.tipo === "initial_effect") {
      return {
        ok: false,
        regla: "INITIAL_EFFECT_COUNT",
        mensaje: "El Initial Effect va aparte, no dentro de las cartas.",
      };
    }
    if (cantidad > MAX_COPIAS_CARTA) {
      return {
        ok: false,
        regla: "MAX_COPIES",
        mensaje: `Máximo ${MAX_COPIAS_CARTA} copias de ${id}.`,
      };
    }
  }

  const ie = catalogoPorId.get(initialEffectId);
  if (!ie || ie.tipo !== "initial_effect") {
    return { ok: false, regla: "INITIAL_EFFECT_COUNT", mensaje: "El Initial Effect no es válido." };
  }
  if (!ie.activa) {
    return { ok: false, regla: "CARD_INACTIVE", mensaje: "El Initial Effect está desactivado." };
  }

  return {
    ok: true,
    cartas: [...porCarta].map(([carta_id, cantidad]) => ({ carta_id, cantidad })),
  };
}

/**
 * Arma un mazo de respaldo cuando la tablet no manda el suyo: 7 Creatures,
 * 7 Items y 7 Effects al azar (sin repetir) y un Initial Effect al azar.
 */
export function mazoDeRespaldo(
  activas: CartaCatalogoMazo[],
  azar: () => number = Math.random,
): { cartas: CartaMazoInicial[]; initialEffectId: string } | null {
  const elegir = <T>(lista: T[], n: number): T[] => {
    const copia = [...lista];
    for (let i = copia.length - 1; i > 0; i--) {
      const j = Math.floor(azar() * (i + 1));
      [copia[i], copia[j]] = [copia[j], copia[i]];
    }
    return copia.slice(0, n);
  };
  const deTipo = (t: string) => activas.filter((c) => c.activa && c.tipo === t);
  const ies = deTipo("initial_effect");
  const cartas = [
    ...elegir(deTipo("creature"), 7),
    ...elegir(deTipo("item"), 7),
    ...elegir(deTipo("effect"), 7),
  ];
  if (ies.length === 0 || cartas.length < MIN_CARTAS_MAZO) return null;
  return {
    cartas: cartas.map((c) => ({ carta_id: c.id, cantidad: 1 })),
    initialEffectId: elegir(ies, 1)[0].id,
  };
}
