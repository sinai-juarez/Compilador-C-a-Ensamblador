import { test } from "node:test";
import assert from "node:assert/strict";
import { resaltarAsm } from "../js/resaltado.js";

test("ARM: #inmediato no es comentario; @ sí", () => {
  const h = resaltarAsm("    mov r0, #5   @ x", "arm");
  assert.ok(!h.includes('asm-coment">'.concat(" #5")), h);
  assert.match(h, /<span class="asm-numero">#5<\/span>/);
  assert.match(h, /<span class="asm-coment">\s*@ x<\/span>/);
});

test("RISC-V y MIPS: # es comentario", () => {
  assert.match(resaltarAsm("    li a7, 93   # exit", "riscv"), /<span class="asm-coment">\s*# exit<\/span>/);
  assert.match(resaltarAsm("    li $v0, 17  # exit2", "mips"), /<span class="asm-coment">\s*# exit2<\/span>/);
});

test("escapa HTML", () => {
  assert.ok(!resaltarAsm("<script>", "riscv").includes("<script>"));
});
