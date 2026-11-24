// Editor de C con CodeMirror 6. Las versiones están fijadas en el import map de index.html.
import { basicSetup } from "codemirror";
import { EditorView, keymap, Decoration } from "@codemirror/view";
import { EditorState, StateField, StateEffect } from "@codemirror/state";
import { HighlightStyle, syntaxHighlighting } from "@codemirror/language";
import { tags as t } from "@lezer/highlight";
import { cpp } from "@codemirror/lang-cpp";

const tema = EditorView.theme({
  "&": { height: "100%", backgroundColor: "#FFFFFF", color: "#2F2A3D", fontSize: "14px" },
  ".cm-scroller": { fontFamily: '"JetBrains Mono", ui-monospace, monospace', lineHeight: "1.6", fontVariantLigatures: "none", fontFeatureSettings: '"liga" 0, "calt" 0' },
  ".cm-content": { caretColor: "#B23C6E", padding: "10px 0" },
  ".cm-cursor": { borderLeftColor: "#B23C6E", borderLeftWidth: "2px" },
  ".cm-gutters": { backgroundColor: "#FBF6FA", color: "#857D94", border: "none", borderRight: "1px solid #E6DDEC" },
  ".cm-activeLine": { backgroundColor: "#FCEAF199" },
  ".cm-activeLineGutter": { backgroundColor: "#FCEAF1", color: "#5A1E3A" },
  "&.cm-focused .cm-selectionBackground, .cm-selectionBackground, ::selection": { backgroundColor: "#DCE7FB !important" },
  ".cm-matchingBracket": { backgroundColor: "#EEF3FD", outline: "1px solid #3D5FB0" },
  ".cm-linea-error": { backgroundColor: "#FDE6EA !important", boxShadow: "inset 3px 0 0 #B3364F" },
  ".cm-tooltip": { backgroundColor: "#FFFFFF", border: "1px solid #E6DDEC" },
  ".cm-tooltip-autocomplete ul li[aria-selected]": { backgroundColor: "#F6BCD1", color: "#5A1E3A" },
}, { dark: false });

const resaltado = HighlightStyle.define([
  { tag: [t.keyword, t.controlKeyword, t.definitionKeyword, t.modifier, t.processingInstruction], color: "#B23C6E", fontWeight: "600" },
  { tag: [t.typeName, t.standard(t.typeName)], color: "#B23C6E" },
  { tag: [t.number, t.bool, t.null], color: "#3D5FB0" },
  { tag: [t.string, t.character, t.special(t.string)], color: "#2E7D6B" },
  { tag: [t.function(t.variableName), t.function(t.definition(t.variableName)), t.macroName], color: "#8A5A12" },
  { tag: [t.comment, t.lineComment, t.blockComment], color: "#857D94", fontStyle: "italic" },
  { tag: [t.operator, t.punctuation, t.bracket], color: "#6B6480" },
]);

const ponerError = StateEffect.define();
const lineaError = Decoration.line({ class: "cm-linea-error" });
const campoError = StateField.define({
  create: () => Decoration.none,
  update(deco, tr) {
    for (const e of tr.effects) {
      if (e.is(ponerError)) {
        const n = e.value;
        if (!n || n < 1 || n > tr.state.doc.lines) return Decoration.none;
        return Decoration.set([lineaError.range(tr.state.doc.line(n).from)]);
      }
    }
    return tr.docChanged ? Decoration.none : deco;
  },
  provide: (f) => EditorView.decorations.from(f),
});

export function crearEditor(contenedor, codigoInicial, { alCompilar = () => {} } = {}) {
  const oyentes = [];
  const vista = new EditorView({
    parent: contenedor,
    state: EditorState.create({
      doc: codigoInicial,
      extensions: [
        keymap.of([{ key: "Mod-Enter", run: () => { alCompilar(); return true; } }]),
        basicSetup,
        cpp(),
        tema,
        syntaxHighlighting(resaltado),
        campoError,
        EditorView.updateListener.of((u) => {
          if (u.docChanged) oyentes.forEach((fn) => fn(u.state.doc.toString()));
        }),
      ],
    }),
  });

  return {
    obtener: () => vista.state.doc.toString(),
    poner(codigo) {
      vista.dispatch({ changes: { from: 0, to: vista.state.doc.length, insert: codigo } });
    },
    marcarError(linea) {
      vista.dispatch({ effects: ponerError.of(linea || null) });
    },
    irA(linea, columna = 1) {
      if (!linea || linea > vista.state.doc.lines) return;
      const l = vista.state.doc.line(linea);
      const pos = Math.min(l.from + Math.max(0, (columna || 1) - 1), l.to);
      vista.dispatch({ selection: { anchor: pos }, scrollIntoView: true });
      vista.focus();
    },
    alCambiar: (fn) => oyentes.push(fn),
    enfocar: () => vista.focus(),
  };
}
