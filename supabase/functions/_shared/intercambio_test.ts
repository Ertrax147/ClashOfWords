import { test } from "node:test";
import assert from "node:assert/strict";
import { codigoErrorRpc, validarIntercambio } from "./intercambio.ts";

const PARTIDA = "11111111-1111-4111-8111-111111111111";
const ANA = "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa";
const BETO = "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb";

test("acepta un intercambio con ids y carta entregada", () => {
  const r = validarIntercambio({
    partida_id: PARTIDA,
    ganador_id: ANA,
    perdedor_id: BETO,
    carta_ganada_id: "fire-dragon",
    carta_entregada_id: "ice-wolf",
  });
  assert.equal(r.ok, true);
  if (r.ok) {
    assert.deepEqual(r.intercambio.ganador, { id: ANA });
    assert.equal(r.intercambio.carta_entregada_id, "ice-wolf");
  }
});

test("acepta nombres de usuario y sin carta entregada (el ganador solo recibe)", () => {
  const r = validarIntercambio({
    partida_id: PARTIDA,
    ganador_nombre_usuario: "ana",
    perdedor_nombre_usuario: "beto",
    carta_ganada_id: "fire-dragon",
  });
  assert.equal(r.ok, true);
  if (r.ok) {
    assert.deepEqual(r.intercambio.perdedor, { nombre_usuario: "beto" });
    assert.equal(r.intercambio.carta_entregada_id, null);
  }
});

test("rechaza partida_id inválido, jugadores faltantes o iguales", () => {
  assert.equal(validarIntercambio({ partida_id: "x" }).ok, false);
  const sinPerdedor = validarIntercambio({
    partida_id: PARTIDA,
    ganador_id: ANA,
    carta_ganada_id: "c",
  });
  assert.equal(sinPerdedor.ok, false);
  if (!sinPerdedor.ok) assert.equal(sinPerdedor.campo, "perdedor");
  const iguales = validarIntercambio({
    partida_id: PARTIDA,
    ganador_id: ANA,
    perdedor_id: ANA.toUpperCase(),
    carta_ganada_id: "c",
  });
  assert.equal(iguales.ok, false);
});

test("rechaza sin carta ganada o con carta entregada vacía", () => {
  assert.equal(
    validarIntercambio({ partida_id: PARTIDA, ganador_id: ANA, perdedor_id: BETO }).ok,
    false,
  );
  assert.equal(
    validarIntercambio({
      partida_id: PARTIDA,
      ganador_id: ANA,
      perdedor_id: BETO,
      carta_ganada_id: "c",
      carta_entregada_id: "  ",
    }).ok,
    false,
  );
});

test("reconoce los códigos de error de la RPC", () => {
  assert.equal(codigoErrorRpc("CARD_NOT_OWNED"), "CARD_NOT_OWNED");
  assert.equal(codigoErrorRpc("otro error"), null);
  assert.equal(codigoErrorRpc(undefined), null);
});
