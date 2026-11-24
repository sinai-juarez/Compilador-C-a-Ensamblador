// Menú "Programas": Mis programas (del usuario), ejemplos incluidos, Nuevo, Abrir .c, Descargar .c.
import { crearAlmacen, normalizarNombre } from "./programas.js";
import { validarArchivoC } from "./formato.js";

const NUEVO = "int main() {\n    return 0;\n}\n";

export function iniciarMenu({ editor, ejemplos, consola, ponerNombre, obtenerNombre, descargar, alCambiarMios = () => {} }) {
  const almacen = crearAlmacen();
  const boton = document.getElementById("btn-programas");
  const lista = document.getElementById("menu-lista");
  const entrada = document.getElementById("abrir-archivo");
  const zona = document.getElementById("editor");

  function abrirPrograma(nombre, codigo, origen) {
    editor.poner(codigo);
    editor.marcarError(null);
    ponerNombre(nombre);
    consola([{ clase: "info", texto: `Abierto ${nombre}${origen ? ` (${origen})` : ""}. Presiona Compilar.` }]);
  }

  function cerrar() {
    lista.hidden = true;
    boton.setAttribute("aria-expanded", "false");
  }
  function abrir() {
    pintar();
    lista.hidden = false;
    boton.setAttribute("aria-expanded", "true");
  }

  function guardarActual() {
    const nombre = normalizarNombre(prompt("Nombre del programa:", obtenerNombre()));
    if (nombre === null) return;
    if (almacen.existe(nombre) && !confirm(`Ya existe "${nombre}". ¿Reemplazarlo?`)) return;
    try {
      almacen.guardar(nombre, editor.obtener());
      ponerNombre(nombre);
      consola([{ clase: "exito", texto: `✓ Guardado en Mis programas como ${nombre}` }]);
      alCambiarMios();
    } catch (e) {
      consola([{ clase: "error", texto: `✗ ${e.message}` }]);
    }
  }

  function renombrar(viejo) {
    const nuevo = normalizarNombre(prompt("Nuevo nombre:", viejo));
    if (nuevo === null || nuevo === viejo) return;
    if (almacen.existe(nuevo) && !confirm(`Ya existe "${nuevo}". ¿Reemplazarlo?`)) return;
    try {
      almacen.renombrar(viejo, nuevo);
      if (obtenerNombre() === viejo) ponerNombre(nuevo);
    } catch (e) {
      consola([{ clase: "error", texto: `✗ ${e.message}` }]);
    }
    pintar();
    alCambiarMios();
  }

  function borrar(nombre) {
    if (!confirm(`¿Borrar "${nombre}" de Mis programas?`)) return;
    try { almacen.borrar(nombre); } catch (e) { consola([{ clase: "error", texto: `✗ ${e.message}` }]); }
    pintar();
    alCambiarMios();
  }

  function item(nombre, alClic, extras = []) {
    const fila = document.createElement("div");
    fila.className = "item";
    fila.tabIndex = 0;
    fila.setAttribute("role", "menuitem");
    const span = Object.assign(document.createElement("span"), { className: "nombre", textContent: nombre });
    fila.append(span, ...extras);
    fila.addEventListener("click", (e) => { if (e.target === fila || e.target === span) { alClic(); cerrar(); } });
    fila.addEventListener("keydown", (e) => { if (e.key === "Enter" && e.target === fila) { alClic(); cerrar(); } });
    return fila;
  }
  function icono(texto, titulo, fn) {
    const b = Object.assign(document.createElement("button"), { type: "button", className: "icono", textContent: texto, title: titulo });
    b.setAttribute("aria-label", titulo);
    b.addEventListener("click", (e) => { e.stopPropagation(); fn(); });
    return b;
  }
  function accion(texto, fn) {
    const b = item(texto, fn);
    b.classList.add("accion");
    return b;
  }
  const titulo = (t) => Object.assign(document.createElement("h3"), { textContent: t });
  const nota = (t) => Object.assign(document.createElement("p"), { className: "nota", textContent: t });

  function pintar() {
    const hijos = [
      accion("Nuevo", () => abrirPrograma("programa.c", NUEVO)),
      accion("Abrir .c…", () => entrada.click()),
      accion("Descargar .c", () => descargar(obtenerNombre(), editor.obtener())),
      document.createElement("hr"),
      titulo("Mis programas"),
    ];
    if (!almacen.disponible) {
      hijos.push(nota("No se puede guardar en este navegador (almacenamiento bloqueado)."));
    } else {
      const mios = almacen.listar();
      if (!mios.length) hijos.push(nota("Aún no guardas programas. Se guardan solo en este navegador."));
      for (const n of mios) {
        hijos.push(item(n, () => abrirPrograma(n, almacen.obtener(n) ?? "", "Mis programas"), [
          icono("✎", `Renombrar ${n}`, () => renombrar(n)),
          icono("🗑", `Borrar ${n}`, () => borrar(n)),
        ]));
      }
      hijos.push(accion("+ Guardar actual…", guardarActual));
    }
    hijos.push(document.createElement("hr"), titulo("Ejemplos incluidos"));
    for (const [n, codigo] of Object.entries(ejemplos)) {
      hijos.push(item(n, () => abrirPrograma(n, codigo, "ejemplo")));
    }
    lista.replaceChildren(...hijos);
  }

  async function abrirArchivo(archivo) {
    if (!archivo) return;
    const v = validarArchivoC(archivo.name, archivo.size);
    if (!v.ok) {
      consola([{ clase: "error", texto: `✗ ${v.motivo}` }]);
      return;
    }
    const texto = await archivo.text();
    if (texto.includes("\0")) {
      consola([{ clase: "error", texto: `✗ "${archivo.name}" no es un archivo de texto` }]);
      return;
    }
    abrirPrograma(archivo.name, texto, "archivo");
  }

  boton.addEventListener("click", () => (lista.hidden ? abrir() : cerrar()));
  document.addEventListener("click", (e) => {
    if (!lista.hidden && !e.target.closest("#menu-programas")) cerrar();
  });
  document.addEventListener("keydown", (e) => { if (e.key === "Escape" && !lista.hidden) { cerrar(); boton.focus(); } });

  entrada.addEventListener("change", async () => {
    await abrirArchivo(entrada.files[0]);
    entrada.value = "";
  });

  zona.addEventListener("dragover", (e) => {
    if ([...e.dataTransfer.types].includes("Files")) { e.preventDefault(); zona.classList.add("arrastrando"); }
  });
  zona.addEventListener("dragleave", () => zona.classList.remove("arrastrando"));
  zona.addEventListener("drop", (e) => {
    if (!e.dataTransfer.files.length) return;
    e.preventDefault();
    e.stopPropagation();
    zona.classList.remove("arrastrando");
    abrirArchivo(e.dataTransfer.files[0]);
  });

  return { abrirArchivo, pintar, abrirPrograma, guardarActual, renombrar, borrar, almacen, nuevo: () => abrirPrograma("programa.c", NUEVO), abrirSelector: () => entrada.click() };
}
