import assert from "node:assert/strict";
import test from "node:test";
import { type CartaCatalogoMazo, mazoDeRespaldo, validarMazoInicial } from "./mazo_inicial.ts";

const catalogo: CartaCatalogoMazo[] = [
  { id: "ie", tipo: "initial_effect", activa: true },
  { id: "ie-off", tipo: "initial_effect", activa: false },
  { id: "off", tipo: "creature", activa: false },
];
for (const tipo of ["creature", "item", "effect"]) {
  for (let i = 0; i < 8; i++) catalogo.push({ id: `${tipo}-${i}`, tipo, activa: true });
}
const porId = new Map(catalogo.map((c) => [c.id, c]));

const mazo21 = () =>
  ["creature", "item", "effect"].flatMap((t) =>
    Array.from({ length: 7 }, (_, i) => ({ carta_id: `${t}-${i}`, cantidad: 1 }))
  );

test("acepta 21 cartas más un Initial Effect y agrupa repetidas", () => {
  const cartas = [...mazo21(), { carta_id: "creature-0", cantidad: 1 }];
  const r = validarMazoInicial(cartas, "ie", porId);
  assert.equal(r.ok, true);
  if (r.ok) {
    assert.equal(r.cartas.find((c) => c.carta_id === "creature-0")?.cantidad, 2);
    assert.equal(r.cartas.length, 21);
  }
});

test("rechaza tamaño, copias, cartas inactivas y Initial Effect inválido", () => {
  const casos: Array<[unknown, unknown, string]> = [
    [mazo21().slice(0, 10), "ie", "DECK_SIZE"],
    [[...mazo21().slice(0, 18), { carta_id: "item-7", cantidad: 4 }], "ie", "MAX_COPIES"],
    [[...mazo21().slice(1), { carta_id: "off", cantidad: 1 }], "ie", "CARD_INACTIVE"],
    [[...mazo21().slice(1), { carta_id: "ie", cantidad: 1 }], "ie", "INITIAL_EFFECT_COUNT"],
    [[...mazo21().slice(1), { carta_id: "nope", cantidad: 1 }], "ie", "CARD_NOT_FOUND"],
    [mazo21(), "creature-0", "INITIAL_EFFECT_COUNT"],
    [mazo21(), "ie-off", "CARD_INACTIVE"],
    [mazo21(), null, "INITIAL_EFFECT_COUNT"],
    ["x", "ie", "VALIDATION_ERROR"],
  ];
  for (const [cartas, ie, regla] of casos) {
    const r = validarMazoInicial(cartas, ie, porId);
    assert.equal(r.ok, false);
    if (!r.ok) assert.equal(r.regla, regla);
  }
});

test("el mazo de respaldo tiene 7 de cada tipo y un Initial Effect activo", () => {
  const r = mazoDeRespaldo(catalogo, () => 0.42);
  assert.ok(r);
  assert.equal(r.cartas.length, 21);
  assert.equal(r.initialEffectId, "ie");
  assert.equal(validarMazoInicial(r.cartas, r.initialEffectId, porId).ok, true);
});
