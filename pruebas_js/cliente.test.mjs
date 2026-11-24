import { test } from "node:test";
import assert from "node:assert/strict";
import { crearCompilador } from "../js/compilador-cliente.js";

function workerFalso() {
  const w = { enviados: [], postMessage(m) { this.enviados.push(m); }, terminate() { this.terminado = true; } };
  return w;
}

test("si el worker muere, la compilación pendiente termina con error y se avisa recargar", async () => {
  const workers = [];
  const c = crearCompilador({ crearWorker: () => { const w = workerFalso(); workers.push(w); return w; } });
  const promesa = c.compilar("int main(){}", "arm");
  workers[0].onerror({ message: "out of memory" });
  const r = await promesa;
  assert.equal(r.ok, false);
  assert.equal(r.destino, "arm");
  assert.equal(r.error.fase, "interno");
  assert.match(r.error.mensaje, /recarga la página/i);
});

test("resultado normal se entrega por id", async () => {
  const workers = [];
  const c = crearCompilador({ crearWorker: () => { const w = workerFalso(); workers.push(w); return w; } });
  const p = c.compilar("x", "riscv");
  const { id } = workers[0].enviados[0];
  workers[0].onmessage({ data: { tipo: "resultado", id, r: { ok: true } } });
  assert.deepEqual(await p, { ok: true });
});
