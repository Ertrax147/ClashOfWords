import assert from "node:assert/strict";
import test from "node:test";
import {
  type FilaPartida,
  resumirCurso,
  resumirEstudiante,
  validarPartida,
} from "./partidas.ts";

const AHORA = new Date("2026-12-18T12:00:00Z");
const ID = "0f8fad5b-d9cb-469f-a165-70867728950e";
const OTRO = "7c9e6679-7425-40de-944b-e07fc1f90ae7";

function base(extra: Record<string, unknown> = {}) {
  return {
    id: ID,
    modalidad: "contra_sistema",
    dificultad: "normal",
    resultado: "victoria",
    trofeos: 4,
    jugada_en: "2026-12-18T11:30:00Z",
    ...extra,
  };
}

test("acepta una partida contra el sistema y usa id como partida_id", () => {
  const r = validarPartida(base(), AHORA);
  assert.equal(r.ok, true);
  if (!r.ok) return;
  assert.equal(r.partida.partida_id, ID);
  assert.equal(r.partida.dificultad, "normal");
  assert.equal(r.partida.rival_id, null);
  assert.equal(r.partida.jugada_en, "2026-12-18T11:30:00.000Z");
});

test("en 1 vs 1 ignora la dificultad y guarda el rival", () => {
  const r = validarPartida(
    base({ modalidad: "local_1v1", partida_id: OTRO, rival_id: OTRO, dificultad: "facil" }),
    AHORA,
  );
  assert.equal(r.ok, true);
  if (!r.ok) return;
  assert.equal(r.partida.dificultad, null);
  assert.equal(r.partida.rival_id, OTRO);
  assert.equal(r.partida.partida_id, OTRO);
});

test("rechaza datos inválidos con VALIDATION_ERROR", () => {
  const casos: unknown[] = [
    null,
    base({ id: "no-uuid" }),
    base({ partida_id: "x" }),
    base({ modalidad: "online" }),
    base({ resultado: "gana" }),
    base({ dificultad: "dificil" }),
    base({ trofeos: -1 }),
    base({ trofeos: 1.5 }),
    base({ jugada_en: "ayer" }),
    base({ jugada_en: "2026-12-19T12:00:00Z" }),
    base({ modalidad: "local_1v1", rival_id: "x" }),
  ];
  for (const caso of casos) {
    const r = validarPartida(caso, AHORA);
    assert.equal(r.ok, false, JSON.stringify(caso));
    if (!r.ok) assert.equal(r.rechazo.codigo, "VALIDATION_ERROR");
  }
});

const partidas: FilaPartida[] = [
  { estudiante_id: "a", modalidad: "contra_sistema", resultado: "victoria", trofeos: 5, jugada_en: "2026-12-17T10:00:00Z" },
  { estudiante_id: "a", modalidad: "local_1v1", resultado: "derrota", trofeos: 2, jugada_en: "2026-12-18T10:00:00Z" },
  { estudiante_id: "a", modalidad: "contra_sistema", resultado: "empate", trofeos: 3, jugada_en: "2026-12-16T10:00:00Z" },
  { estudiante_id: "b", modalidad: "contra_sistema", resultado: "victoria", trofeos: 6, jugada_en: "2026-12-15T10:00:00Z" },
];

test("resume las partidas de un estudiante", () => {
  const s = resumirEstudiante({ id: "a", nombre_usuario: "ana" }, partidas, 7);
  assert.deepEqual(
    [s.partidas, s.victorias, s.derrotas, s.empates, s.contra_sistema, s.local_1v1, s.trofeos],
    [3, 1, 1, 1, 2, 1, 10],
  );
  assert.equal(s.porcentaje_victorias, 33);
  assert.equal(s.ultima_partida, "2026-12-18T10:00:00Z");
  assert.equal(s.cartas_obtenidas, 7);
});

test("un estudiante sin partidas no tiene porcentaje ni última partida", () => {
  const s = resumirEstudiante({ id: "c", nombre_usuario: "carla" }, partidas);
  assert.equal(s.partidas, 0);
  assert.equal(s.porcentaje_victorias, null);
  assert.equal(s.ultima_partida, null);
});

test("agrega el curso y ordena por nombre de usuario", () => {
  const curso = resumirCurso(
    [
      { id: "b", nombre_usuario: "bruno" },
      { id: "c", nombre_usuario: "carla" },
      { id: "a", nombre_usuario: "ana" },
    ],
    partidas,
    new Map([["a", 3]]),
  );
  assert.equal(curso.partidas, 4);
  assert.equal(curso.victorias, 2);
  assert.equal(curso.estudiantes, 3);
  assert.equal(curso.estudiantes_activos, 2);
  assert.equal(curso.porcentaje_victorias, 50);
  assert.deepEqual(curso.por_estudiante.map((s) => s.nombre_usuario), ["ana", "bruno", "carla"]);
  assert.equal(curso.por_estudiante[0].cartas_obtenidas, 3);
});
