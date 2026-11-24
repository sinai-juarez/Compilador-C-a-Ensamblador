// Prueba el motor con Pyodide real en Node. Requiere PYODIDE_DIR (carpeta node_modules/pyodide);
// sin ella la prueba se omite.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import path from "node:path";
import { iniciarMotor } from "../js/motor.js";

const WEB = path.join(path.dirname(fileURLToPath(import.meta.url)), "..");
const DIR = process.env.PYODIDE_DIR;

test("motor: compila collatz en los 3 destinos con Pyodide", { skip: !DIR && "sin PYODIDE_DIR", timeout: 180000 }, async () => {
  const { loadPyodide } = await import(path.join(DIR, "pyodide.mjs"));
  const progreso = [];
  const motor = await iniciarMotor({
    cargarPyodide: () => loadPyodide({ indexURL: DIR + "/" }),
    leerTexto: (ruta) => readFile(path.join(WEB, ruta), "utf8"),
    alProgreso: (t) => progreso.push(t),
  });
  assert.ok(progreso.length > 0);
  const ejemplos = JSON.parse(await readFile(path.join(WEB, "data/ejemplos.json"), "utf8"));
  for (const destino of ["riscv", "arm", "mips"]) {
    const r = await motor.compilar(ejemplos["collatz.c"], destino);
    assert.equal(r.ok, true, JSON.stringify(r.error));
    assert.equal(r.destino, destino);
    assert.ok(r.vhdl.length > 1000);
  }
  const malo = await motor.compilar("int main( {", "riscv");
  assert.equal(malo.ok, false);
  assert.equal(malo.error.linea, 1);
});
