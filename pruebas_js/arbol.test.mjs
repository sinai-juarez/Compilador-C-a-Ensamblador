import { test } from "node:test";
import assert from "node:assert/strict";
import { parsearArbol, distribuir } from "../js/arbol-grafo.js";
import { resaltarVhdl } from "../js/resaltado.js";

const TEXTO = `Programa()
  .decls:
    Funcion(nombre=suma, tipo_retorno=int)
      .params:
        Parametro(nombre=a, tipo=int)
        Parametro(nombre=b, tipo=int)
      .cuerpo:
        Bloque(es_cuerpo_funcion=True)
          .sentencias:
            Return()
              .expr:
                Binario(op=+)  : int
                  .izq:
                    Ident(nombre=a)  : int
                  .der:
                    Ident(nombre=b)  : int
`;

test("parsearArbol arma la jerarquía con el campo de cada arista", () => {
  const raiz = parsearArbol(TEXTO);
  assert.equal(raiz.clase, "Programa");
  assert.equal(raiz.hijos.length, 1);
  const f = raiz.hijos[0];
  assert.equal(f.campo, "decls");
  assert.equal(f.nodo.clase, "Funcion");
  assert.deepEqual(f.nodo.atributos, ["nombre=suma", "tipo_retorno=int"]);
  assert.deepEqual(f.nodo.hijos.map((h) => [h.campo, h.nodo.clase]),
    [["params", "Parametro"], ["params", "Parametro"], ["cuerpo", "Bloque"]]);
  const bin = f.nodo.hijos[2].nodo.hijos[0].nodo.hijos[0].nodo;
  assert.equal(bin.clase, "Binario");
  assert.deepEqual(bin.atributos, ["op=+"]);
  assert.equal(bin.tipo, "int");
  assert.deepEqual(bin.hijos.map((h) => `${h.campo}:${h.nodo.atributos[0]}`), ["izq:nombre=a", "der:nombre=b"]);
});

test("parsearArbol tolera texto vacío", () => {
  assert.equal(parsearArbol(""), null);
});

test("distribuir: los padres quedan centrados sobre sus hijos y nada se encima", () => {
  const raiz = parsearArbol(TEXTO);
  const { nodos } = distribuir(raiz);
  const bin = nodos.find((n) => n.nodo.clase === "Binario");
  const [i, d] = nodos.filter((n) => n.nodo.clase === "Ident");
  assert.ok(Math.abs(bin.x - (i.x + d.x) / 2) < 1e-6);
  assert.ok(i.y > bin.y);
  // mismo nivel: sin encimarse
  const porNivel = {};
  for (const n of nodos) (porNivel[n.y] ??= []).push(n);
  for (const fila of Object.values(porNivel)) {
    fila.sort((a, b) => a.x - b.x);
    for (let k = 1; k < fila.length; k++) {
      assert.ok(fila[k].x - fila[k - 1].x >= (fila[k].ancho + fila[k - 1].ancho) / 2, "nodos encimados");
    }
  }
});

test("resaltarVhdl: palabras clave, comentarios y escape", () => {
  const h = resaltarVhdl('entity tb is -- prueba <x>\n  signal a : std_logic := x"0F";\nend entity;');
  assert.match(h, /<span class="vhd-clave">entity<\/span>/);
  assert.match(h, /<span class="vhd-coment">-- prueba &lt;x&gt;<\/span>/);
  assert.match(h, /<span class="vhd-valor">x&quot;0F&quot;<\/span>/);
  assert.ok(!h.includes("<x>"));
});
