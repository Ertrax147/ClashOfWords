// Validación de partidas y cálculo de estadísticas (API-18, API-27, API-28).
// Funciones puras, sin acceso a la base, para poder probarlas con `deno test`.

export const MAX_PARTIDAS_POR_ENVIO = 100;
export const PARTIDAS_RECIENTES = 10;

export const MODALIDADES = ["contra_sistema", "local_1v1"] as const;
export const DIFICULTADES = ["facil", "normal"] as const;
export const RESULTADOS = ["victoria", "derrota", "empate"] as const;

export type Modalidad = typeof MODALIDADES[number];
export type Dificultad = typeof DIFICULTADES[number];
export type Resultado = typeof RESULTADOS[number];

/** Una partida tal como queda en `registro_partida`. */
export interface PartidaValida {
  id: string;
  partida_id: string;
  modalidad: Modalidad;
  dificultad: Dificultad | null;
  rival_id: string | null;
  resultado: Resultado;
  trofeos: number;
  jugada_en: string;
}

export interface PartidaRechazada {
  id: string | null;
  codigo: "VALIDATION_ERROR";
  mensaje: string;
}

export function esUuid(valor: unknown): valor is string {
  return typeof valor === "string" &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(valor);
}

function incluye<T extends string>(lista: readonly T[], valor: unknown): valor is T {
  return typeof valor === "string" && (lista as readonly string[]).includes(valor);
}

/**
 * Valida una partida enviada por la tablet (API-18).
 *
 * - `id` es el UUID del registro, generado en la tablet.
 * - `partida_id` es el UUID de la partida; en 1 vs 1 es el mismo en las dos
 *   tablets. Si no viene, se usa `id`.
 * - `dificultad` solo va en `contra_sistema`; en `local_1v1` se ignora.
 * - `jugada_en` no puede estar más de 5 minutos en el futuro.
 */
export function validarPartida(
  entrada: unknown,
  ahora: Date = new Date(),
): { ok: true; partida: PartidaValida } | { ok: false; rechazo: PartidaRechazada } {
  const rechazar = (id: string | null, mensaje: string) => ({
    ok: false as const,
    rechazo: { id, codigo: "VALIDATION_ERROR" as const, mensaje },
  });

  if (typeof entrada !== "object" || entrada === null || Array.isArray(entrada)) {
    return rechazar(null, "Cada partida debe ser un objeto.");
  }
  const p = entrada as Record<string, unknown>;
  const id = esUuid(p.id) ? p.id.toLowerCase() : null;
  if (!id) return rechazar(null, "El id de la partida debe ser un UUID.");

  const partidaId = p.partida_id == null
    ? id
    : esUuid(p.partida_id)
    ? p.partida_id.toLowerCase()
    : null;
  if (!partidaId) return rechazar(id, "partida_id debe ser un UUID.");

  if (!incluye(MODALIDADES, p.modalidad)) {
    return rechazar(id, "modalidad debe ser contra_sistema o local_1v1.");
  }
  if (!incluye(RESULTADOS, p.resultado)) {
    return rechazar(id, "resultado debe ser victoria, derrota o empate.");
  }

  let dificultad: Dificultad | null = null;
  if (p.modalidad === "contra_sistema") {
    if (p.dificultad != null && !incluye(DIFICULTADES, p.dificultad)) {
      return rechazar(id, "dificultad debe ser facil o normal.");
    }
    dificultad = (p.dificultad as Dificultad | undefined) ?? null;
  }

  const trofeos = p.trofeos;
  if (typeof trofeos !== "number" || !Number.isInteger(trofeos) || trofeos < 0) {
    return rechazar(id, "trofeos debe ser un entero mayor o igual a 0.");
  }

  if (typeof p.jugada_en !== "string") {
    return rechazar(id, "jugada_en debe ser una fecha ISO 8601.");
  }
  const jugadaEn = new Date(p.jugada_en);
  if (Number.isNaN(jugadaEn.getTime())) {
    return rechazar(id, "jugada_en debe ser una fecha ISO 8601.");
  }
  if (jugadaEn.getTime() > ahora.getTime() + 5 * 60 * 1000) {
    return rechazar(id, "jugada_en no puede estar en el futuro.");
  }

  let rivalId: string | null = null;
  if (p.modalidad === "local_1v1" && p.rival_id != null) {
    if (!esUuid(p.rival_id)) return rechazar(id, "rival_id debe ser un UUID.");
    rivalId = p.rival_id.toLowerCase();
  }

  return {
    ok: true,
    partida: {
      id,
      partida_id: partidaId,
      modalidad: p.modalidad,
      dificultad,
      rival_id: rivalId,
      resultado: p.resultado,
      trofeos,
      jugada_en: jugadaEn.toISOString(),
    },
  };
}

/** Fila de `registro_partida` que usan las estadísticas. */
export interface FilaPartida {
  estudiante_id: string;
  modalidad: string;
  dificultad?: string | null;
  resultado: string;
  trofeos: number;
  jugada_en: string;
}

export interface EstadisticasEstudiante {
  estudiante_id: string;
  nombre_usuario: string;
  partidas: number;
  victorias: number;
  derrotas: number;
  empates: number;
  contra_sistema: number;
  local_1v1: number;
  trofeos: number;
  porcentaje_victorias: number | null;
  ultima_partida: string | null;
  cartas_obtenidas: number;
}

/** Resume las partidas de un estudiante (API-28, y cada fila de API-27). */
export function resumirEstudiante(
  estudiante: { id: string; nombre_usuario: string },
  partidas: FilaPartida[],
  cartasObtenidas = 0,
): EstadisticasEstudiante {
  let victorias = 0;
  let derrotas = 0;
  let empates = 0;
  let contraSistema = 0;
  let trofeos = 0;
  let ultima: string | null = null;

  for (const p of partidas) {
    if (p.estudiante_id !== estudiante.id) continue;
    if (p.resultado === "victoria") victorias++;
    else if (p.resultado === "derrota") derrotas++;
    else empates++;
    if (p.modalidad === "contra_sistema") contraSistema++;
    trofeos += p.trofeos;
    if (ultima === null || new Date(p.jugada_en) > new Date(ultima)) {
      ultima = p.jugada_en;
    }
  }

  const total = victorias + derrotas + empates;
  return {
    estudiante_id: estudiante.id,
    nombre_usuario: estudiante.nombre_usuario,
    partidas: total,
    victorias,
    derrotas,
    empates,
    contra_sistema: contraSistema,
    local_1v1: total - contraSistema,
    trofeos,
    porcentaje_victorias: total === 0 ? null : Math.round((victorias * 100) / total),
    ultima_partida: ultima,
    cartas_obtenidas: cartasObtenidas,
  };
}

export interface EstadisticasCurso {
  partidas: number;
  victorias: number;
  derrotas: number;
  empates: number;
  estudiantes: number;
  estudiantes_activos: number;
  porcentaje_victorias: number | null;
  por_estudiante: EstadisticasEstudiante[];
}

/** Agrega las estadísticas de un curso (API-27), ordenadas por usuario. */
export function resumirCurso(
  estudiantes: Array<{ id: string; nombre_usuario: string }>,
  partidas: FilaPartida[],
  cartasPorEstudiante: Map<string, number> = new Map(),
): EstadisticasCurso {
  const porEstudianteId = new Map<string, FilaPartida[]>();
  for (const p of partidas) {
    const lista = porEstudianteId.get(p.estudiante_id) ?? [];
    lista.push(p);
    porEstudianteId.set(p.estudiante_id, lista);
  }

  const porEstudiante = estudiantes
    .map((e) =>
      resumirEstudiante(
        e,
        porEstudianteId.get(e.id) ?? [],
        cartasPorEstudiante.get(e.id) ?? 0,
      )
    )
    .sort((a, b) => a.nombre_usuario.localeCompare(b.nombre_usuario));

  const suma = (f: (s: EstadisticasEstudiante) => number) =>
    porEstudiante.reduce((acc, s) => acc + f(s), 0);
  const total = suma((s) => s.partidas);
  const victorias = suma((s) => s.victorias);

  return {
    partidas: total,
    victorias,
    derrotas: suma((s) => s.derrotas),
    empates: suma((s) => s.empates),
    estudiantes: porEstudiante.length,
    estudiantes_activos: porEstudiante.filter((s) => s.partidas > 0).length,
    porcentaje_victorias: total === 0 ? null : Math.round((victorias * 100) / total),
    por_estudiante: porEstudiante,
  };
}
