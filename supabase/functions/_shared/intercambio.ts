// Validación del intercambio de cartas al final de una partida 1 vs 1
// (API-20, RF-13, CU-07). Sin dependencias de Deno para poder probarla.

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Un jugador se puede indicar por id (uuid) o por nombre de usuario. */
export type Jugador = { id: string } | { nombre_usuario: string };

export interface IntercambioValido {
  partida_id: string;
  ganador: Jugador;
  perdedor: Jugador;
  carta_ganada_id: string;
  carta_entregada_id: string | null;
}

export type ResultadoValidacion =
  | { ok: true; intercambio: IntercambioValido }
  | { ok: false; mensaje: string; campo: string };

function texto(valor: unknown): string | null {
  if (typeof valor !== "string") return null;
  const limpio = valor.trim();
  return limpio.length > 0 ? limpio : null;
}

function leerJugador(
  entrada: Record<string, unknown>,
  rol: "ganador" | "perdedor",
): Jugador | string {
  const id = texto(entrada[`${rol}_id`]);
  if (id !== null) {
    return UUID.test(id) ? { id } : `${rol}_id debe ser un UUID.`;
  }
  const nombre = texto(entrada[`${rol}_nombre_usuario`]);
  if (nombre !== null) return { nombre_usuario: nombre };
  return `Falta ${rol}_id o ${rol}_nombre_usuario.`;
}

export function validarIntercambio(entrada: unknown): ResultadoValidacion {
  if (typeof entrada !== "object" || entrada === null || Array.isArray(entrada)) {
    return { ok: false, mensaje: "El cuerpo debe ser un objeto.", campo: "body" };
  }
  const datos = entrada as Record<string, unknown>;

  const partidaId = texto(datos.partida_id);
  if (partidaId === null || !UUID.test(partidaId)) {
    return { ok: false, mensaje: "partida_id debe ser un UUID.", campo: "partida_id" };
  }

  const ganador = leerJugador(datos, "ganador");
  if (typeof ganador === "string") {
    return { ok: false, mensaje: ganador, campo: "ganador" };
  }
  const perdedor = leerJugador(datos, "perdedor");
  if (typeof perdedor === "string") {
    return { ok: false, mensaje: perdedor, campo: "perdedor" };
  }
  if (mismoJugador(ganador, perdedor)) {
    return {
      ok: false,
      mensaje: "El ganador y el perdedor deben ser distintos.",
      campo: "perdedor",
    };
  }

  const cartaGanada = texto(datos.carta_ganada_id);
  if (cartaGanada === null) {
    return {
      ok: false,
      mensaje: "Falta carta_ganada_id (la carta del Trophy Stack que se queda el ganador).",
      campo: "carta_ganada_id",
    };
  }

  const entregadaBruta = datos.carta_entregada_id;
  let cartaEntregada: string | null = null;
  if (entregadaBruta !== undefined && entregadaBruta !== null) {
    cartaEntregada = texto(entregadaBruta);
    if (cartaEntregada === null) {
      return {
        ok: false,
        mensaje: "carta_entregada_id debe ser un id de carta o null.",
        campo: "carta_entregada_id",
      };
    }
  }

  return {
    ok: true,
    intercambio: {
      partida_id: partidaId,
      ganador,
      perdedor,
      carta_ganada_id: cartaGanada,
      carta_entregada_id: cartaEntregada,
    },
  };
}

function mismoJugador(a: Jugador, b: Jugador): boolean {
  if ("id" in a && "id" in b) return a.id.toLowerCase() === b.id.toLowerCase();
  if ("nombre_usuario" in a && "nombre_usuario" in b) {
    return a.nombre_usuario === b.nombre_usuario;
  }
  return false;
}

/** Códigos que lanza la RPC registrar_intercambio y su respuesta HTTP. */
export const ERRORES_RPC: Record<string, { status: number; mensaje: string }> = {
  SAME_PLAYER: { status: 400, mensaje: "El ganador y el perdedor deben ser distintos." },
  STUDENT_NOT_FOUND: { status: 404, mensaje: "Uno de los estudiantes no existe." },
  STUDENT_INACTIVE: { status: 403, mensaje: "Uno de los estudiantes está inactivo." },
  CARD_NOT_OWNED: {
    status: 422,
    mensaje: "Una de las cartas no está en la colección de quien la entrega.",
  },
  TRADE_CONFLICT: {
    status: 409,
    mensaje: "Esta partida ya tiene otro intercambio registrado.",
  },
};

/** Busca el código de la RPC dentro del mensaje de error de Postgres. */
export function codigoErrorRpc(mensaje: string | undefined): string | null {
  if (!mensaje) return null;
  for (const codigo of Object.keys(ERRORES_RPC)) {
    if (mensaje.includes(codigo)) return codigo;
  }
  return null;
}
