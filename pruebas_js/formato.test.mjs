import { test } from "node:test";
import assert from "node:assert/strict";
import { EXTENSION, nombreDescarga, textoError, filasTokens, validarArchivoC } from "../js/formato.js";

test("EXTENSION por destino", () => {
  assert.deepEqual(EXTENSION, { riscv: ".s", arm: ".s", mips: ".asm" });
});

test("nombreDescarga", () => {
  assert.equal(nombreDescarga("mips", "asm"), "programa_mips.asm");
  assert.equal(nombreDescarga("riscv", "asm"), "programa_riscv.s");
  assert.equal(nombreDescarga("arm", "vhd"), "programa_arm.vhd");
});

test("textoError con línea y columna", () => {
  assert.equal(
    textoError({ fase: "sintáctico", linea: 3, columna: 5, mensaje: "se esperaba ;" }),
    "sintáctico · línea 3, columna 5: se esperaba ;",
  );
});

test("textoError sin línea", () => {
  assert.equal(
    textoError({ fase: "interno", linea: 0, columna: 0, mensaje: "Error interno del compilador: X" }),
    "interno: Error interno del compilador: X",
  );
  assert.equal(textoError({ fase: "interno", linea: null, mensaje: "m" }), "interno: m");
});

test("filasTokens convierte tuplas en objetos", () => {
  assert.deepEqual(filasTokens([["INT", "int", 1, 1], ["ID", "main", 1, 5]]), [
    { tipo: "INT", valor: "int", linea: 1, columna: 1 },
    { tipo: "ID", valor: "main", linea: 1, columna: 5 },
  ]);
  assert.deepEqual(filasTokens(null), []);
});

test("validarArchivoC", () => {
  assert.equal(validarArchivoC("a.txt", 10).ok, false);
  assert.ok(validarArchivoC("a.txt", 10).motivo);
  assert.equal(validarArchivoC("a.c", 300000).ok, false);
  assert.equal(validarArchivoC("a.c", 100).ok, true);
  assert.equal(validarArchivoC("A.C", 100).ok, true);
  assert.equal(validarArchivoC("defs.h", 100).ok, true);
  assert.equal(validarArchivoC("a.c", 200000).ok, true);
});
