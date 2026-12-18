import assert from "node:assert/strict";
import test from "node:test";
import {
  type CartaCatalogoValidacion,
  type CartaMazoInput,
  validarMazo,
} from "./reglas.ts";

function construirEscenario(cantidadCartas: number): {
  cartas: CartaMazoInput[];
  initialEffectId: string;
  catalogoPorId: Map<string, CartaCatalogoValidacion>;
  coleccionPorId: Map<string, number>;
} {
  const catalogoPorId = new Map<string, CartaCatalogoValidacion>();
  const coleccionPorId = new Map<string, number>();
  const cartas: CartaMazoInput[] = [];

  catalogoPorId.set("loyalty", {
    id: "loyalty",
    tipo: "initial_effect",
    activa: true,
  });
  coleccionPorId.set("loyalty", 1);

  for (let i = 0; i < cantidadCartas; i++) {
    const id = `creature-${i}`;
    catalogoPorId.set(id, { id, tipo: "creature", activa: true });
    coleccionPorId.set(id, 3);
    cartas.push({ carta_id: id, cantidad: 1 });
  }

  return {
    cartas,
    initialEffectId: "loyalty",
    catalogoPorId,
    coleccionPorId,
  };
}

test("acepta mazos de 20 a 25 cartas con 1 Initial Effect valido", () => {
  for (const tamano of [20, 22, 25]) {
    const escenario = construirEscenario(tamano);
    const violaciones = validarMazo(escenario);
    assert.deepEqual(violaciones, [], `Falló para ${tamano} cartas`);
  }
});

test("DECK_SIZE: rechaza menos de 20 cartas", () => {
  const escenario = construirEscenario(17);
  const violaciones = validarMazo(escenario);
  assert.equal(violaciones.length, 1);
  assert.equal(violaciones[0].regla, "DECK_SIZE");
  assert.equal(violaciones[0].actual, 17);
  assert.equal(violaciones[0].esperado, 20);
});

test("DECK_SIZE: rechaza mas de 25 cartas", () => {
  const escenario = construirEscenario(27);
  const violaciones = validarMazo(escenario);
  assert.equal(violaciones.length, 1);
  assert.equal(violaciones[0].regla, "DECK_SIZE");
  assert.equal(violaciones[0].actual, 27);
  assert.equal(violaciones[0].esperado, 25);
});

test("MAX_COPIES: permite hasta 3 copias pero rechaza 4", () => {
  const escenarioOk = construirEscenario(18);
  escenarioOk.catalogoPorId.set("meditating-brush", {
    id: "meditating-brush",
    tipo: "item",
    activa: true,
  });
  escenarioOk.coleccionPorId.set("meditating-brush", 4);
  escenarioOk.cartas.push({ carta_id: "meditating-brush", cantidad: 3 });
  assert.deepEqual(validarMazo(escenarioOk), []);

  const escenarioMal = construirEscenario(17);
  escenarioMal.catalogoPorId.set("meditating-brush", {
    id: "meditating-brush",
    tipo: "item",
    activa: true,
  });
  escenarioMal.coleccionPorId.set("meditating-brush", 4);
  escenarioMal.cartas.push({ carta_id: "meditating-brush", cantidad: 4 });

  const violaciones = validarMazo(escenarioMal);
  assert.equal(violaciones.length, 1);
  assert.equal(violaciones[0].regla, "MAX_COPIES");
  assert.equal(violaciones[0].carta_id, "meditating-brush");
  assert.equal(violaciones[0].actual, 4);
});

test("MAX_COPIES: suma copias repetidas en entradas separadas por carta_id", () => {
  const escenario = construirEscenario(17);
  escenario.catalogoPorId.set("same-card", {
    id: "same-card",
    tipo: "creature",
    activa: true,
  });
  escenario.coleccionPorId.set("same-card", 4);
  escenario.cartas.push(
    { carta_id: "same-card", cantidad: 2 },
    { carta_id: "same-card", cantidad: 2 },
  );

  const violaciones = validarMazo(escenario);
  assert.equal(violaciones.length, 1);
  assert.equal(violaciones[0].regla, "MAX_COPIES");
  assert.equal(violaciones[0].actual, 4);
});

test("INITIAL_EFFECT_COUNT: rechaza falta de Initial Effect o carta que no es IE", () => {
  const sinIe = construirEscenario(20);
  sinIe.initialEffectId = "";
  const v1 = validarMazo(sinIe);
  assert.equal(v1.length, 1);
  assert.equal(v1[0].regla, "INITIAL_EFFECT_COUNT");

  const ieNoEsIe = construirEscenario(20);
  ieNoEsIe.initialEffectId = "creature-0";
  const v2 = validarMazo(ieNoEsIe);
  assert.equal(v2.length, 1);
  assert.equal(v2[0].regla, "INITIAL_EFFECT_COUNT");

  const ieEnCartas = construirEscenario(19);
  ieEnCartas.cartas.push({ carta_id: "loyalty", cantidad: 1 });
  const v3 = validarMazo(ieEnCartas);
  assert.equal(v3.length, 1);
  assert.equal(v3[0].regla, "INITIAL_EFFECT_COUNT");
});

test("CARD_INACTIVE: rechaza carta desactivada y la reporta una sola vez", () => {
  const escenario = construirEscenario(18);
  escenario.catalogoPorId.set("disabled-card", {
    id: "disabled-card",
    tipo: "item",
    activa: false,
  });
  escenario.coleccionPorId.set("disabled-card", 3);
  escenario.cartas.push(
    { carta_id: "disabled-card", cantidad: 2 },
    { carta_id: "disabled-card", cantidad: 1 },
  );

  const violaciones = validarMazo(escenario);
  assert.equal(violaciones.length, 1);
  assert.equal(violaciones[0].regla, "CARD_INACTIVE");
  assert.equal(violaciones[0].carta_id, "disabled-card");
});

test("CARD_INACTIVE: rechaza Initial Effect desactivado", () => {
  const escenario = construirEscenario(20);
  escenario.catalogoPorId.set("loyalty", {
    id: "loyalty",
    tipo: "initial_effect",
    activa: false,
  });

  const violaciones = validarMazo(escenario);
  assert.equal(violaciones.length, 1);
  assert.equal(violaciones[0].regla, "CARD_INACTIVE");
  assert.equal(violaciones[0].carta_id, "loyalty");
});

test("CARD_NOT_OWNED: rechaza cartas no poseidas o con menos copias que las usadas", () => {
  const escenario = construirEscenario(19);
  escenario.catalogoPorId.set("rare-dragon", {
    id: "rare-dragon",
    tipo: "creature",
    activa: true,
  });
  escenario.coleccionPorId.set("rare-dragon", 1);
  escenario.cartas.push({ carta_id: "rare-dragon", cantidad: 2 });

  const v1 = validarMazo(escenario);
  assert.equal(v1.length, 1);
  assert.equal(v1[0].regla, "CARD_NOT_OWNED");
  assert.equal(v1[0].carta_id, "rare-dragon");
  assert.equal(v1[0].actual, 1);
  assert.equal(v1[0].esperado, 2);

  // Initial Effect que el estudiante no posee
  const sinIePropio = construirEscenario(20);
  sinIePropio.coleccionPorId.delete("loyalty");
  const v2 = validarMazo(sinIePropio);
  assert.equal(v2.length, 1);
  assert.equal(v2[0].regla, "CARD_NOT_OWNED");
  assert.equal(v2[0].carta_id, "loyalty");
});

test("reporta multiples violaciones en el orden esperado", () => {
  const escenario = construirEscenario(0);
  escenario.initialEffectId = "";
  const violaciones = validarMazo(escenario);
  assert.deepEqual(
    violaciones.map((v) => v.regla),
    ["DECK_SIZE", "INITIAL_EFFECT_COUNT"],
  );
});
