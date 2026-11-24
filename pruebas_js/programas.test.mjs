import { test } from "node:test";
import assert from "node:assert/strict";
import { crearAlmacen, normalizarNombre } from "../js/programas.js";

function storageEnMemoria() {
  const m = new Map();
  return {
    getItem: (k) => (m.has(k) ? m.get(k) : null),
    setItem: (k, v) => m.set(k, String(v)),
    removeItem: (k) => m.delete(k),
  };
}

const storageQueLanza = {
  getItem() { throw new Error("SecurityError"); },
  setItem() { throw new Error("SecurityError"); },
  removeItem() { throw new Error("SecurityError"); },
};

test("guardar, listar ordenado, obtener, existe", () => {
  const a = crearAlmacen(storageEnMemoria());
  assert.equal(a.disponible, true);
  a.guardar("zeta.c", "int z;");
  a.guardar("alfa.c", "int a;");
  assert.deepEqual(a.listar(), ["alfa.c", "zeta.c"]);
  assert.equal(a.obtener("alfa.c"), "int a;");
  assert.equal(a.obtener("nada.c"), null);
  assert.equal(a.existe("zeta.c"), true);
});

test("persiste entre instancias del almacén (recargar la página)", () => {
  const s = storageEnMemoria();
  crearAlmacen(s).guardar("x.c", "int x;");
  assert.equal(crearAlmacen(s).obtener("x.c"), "int x;");
});

test("renombrar y borrar", () => {
  const a = crearAlmacen(storageEnMemoria());
  a.guardar("viejo.c", "int v;");
  a.renombrar("viejo.c", "nuevo.c");
  assert.deepEqual(a.listar(), ["nuevo.c"]);
  assert.equal(a.obtener("nuevo.c"), "int v;");
  a.borrar("nuevo.c");
  assert.deepEqual(a.listar(), []);
});

test("almacenamiento bloqueado: no disponible y guardar avisa", () => {
  const a = crearAlmacen(storageQueLanza);
  assert.equal(a.disponible, false);
  assert.deepEqual(a.listar(), []);
  assert.throws(() => a.guardar("a.c", "x"), { message: "No se puede guardar en este navegador" });
});

test("sin localStorage en absoluto", () => {
  const a = crearAlmacen(undefined);
  assert.equal(a.disponible, false);
  assert.deepEqual(a.listar(), []);
});

test("normalizarNombre", () => {
  assert.equal(normalizarNombre("  mi prueba "), "mi prueba.c");
  assert.equal(normalizarNombre(""), null);
  assert.equal(normalizarNombre("   "), null);
  assert.equal(normalizarNombre(null), null);
  assert.equal(normalizarNombre("a/b"), null);
  assert.equal(normalizarNombre("a\\b"), null);
  assert.equal(normalizarNombre("x.c"), "x.c");
});

test("localStorage cuyo getter lanza (cookies bloqueadas) no rompe el almacén", () => {
  const original = Object.getOwnPropertyDescriptor(globalThis, "localStorage");
  Object.defineProperty(globalThis, "localStorage", {
    configurable: true,
    get() { throw new Error("SecurityError"); },
  });
  try {
    const a = crearAlmacen();
    assert.equal(a.disponible, false);
    assert.deepEqual(a.listar(), []);
  } finally {
    if (original) Object.defineProperty(globalThis, "localStorage", original);
    else delete globalThis.localStorage;
  }
});
