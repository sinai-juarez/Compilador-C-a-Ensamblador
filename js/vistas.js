// Navegación de la barra lateral (#editor, #ejemplos, #mis-programas, #acerca) y galerías de tarjetas.
const VISTAS = ["editor", "resultados", "ejemplos", "mis-programas", "acerca"];
const LINEAS_VISTA = 14;

function el(tag, props = {}, ...hijos) {
  const e = Object.assign(document.createElement(tag), props);
  e.append(...hijos);
  return e;
}

function tarjeta({ nombre, codigo, meta, alAbrir, botones = [] }) {
  const vista = el("button", { type: "button", className: "tarjeta-vista", title: `Abrir ${nombre} en el editor` },
    el("pre", { textContent: codigo.split("\n").slice(0, LINEAS_VISTA).join("\n") }));
  vista.addEventListener("click", alAbrir);
  return el("article", { className: "tarjeta-pen" },
    vista,
    el("div", { className: "tarjeta-info" },
      el("div", { className: "tarjeta-textos" },
        el("p", { className: "tarjeta-titulo", textContent: nombre }),
        el("p", { className: "tarjeta-meta", textContent: meta })),
      el("div", { className: "tarjeta-botones" }, ...botones)));
}

function botonChico(texto, titulo, fn) {
  const b = el("button", { type: "button", className: "boton chico", textContent: texto, title: titulo });
  b.setAttribute("aria-label", titulo);
  b.addEventListener("click", fn);
  return b;
}

const lineas = (codigo) => `${codigo.split("\n").filter((l) => l.trim()).length} líneas`;

export function iniciarVistas({ ejemplos, menu, alMostrarEditor = () => {} }) {
  function irA(nombre) {
    location.hash = nombre;
  }

  function pintarEjemplos() {
    document.getElementById("tarjetas-ejemplos").replaceChildren(
      ...Object.entries(ejemplos).map(([nombre, codigo]) => tarjeta({
        nombre, codigo, meta: lineas(codigo),
        alAbrir: () => { menu.abrirPrograma(nombre, codigo, "ejemplo"); irA("editor"); },
      })));
  }

  function pintarMios() {
    const cont = document.getElementById("tarjetas-mios");
    const { almacen } = menu;
    document.getElementById("btn-guardar-actual").disabled = !almacen.disponible;
    if (!almacen.disponible) {
      cont.replaceChildren(el("p", { className: "galeria-vacia", textContent: "No se puede guardar en este navegador (almacenamiento bloqueado)." }));
      return;
    }
    const nombres = almacen.listar();
    if (!nombres.length) {
      cont.replaceChildren(el("p", { className: "galeria-vacia", textContent: "Aquí no hay nada todavía. Cuando guardes un programa desde el editor aparecerá en esta lista." }));
      return;
    }
    cont.replaceChildren(...nombres.map((nombre) => {
      const codigo = almacen.obtener(nombre) ?? "";
      return tarjeta({
        nombre, codigo, meta: lineas(codigo),
        alAbrir: () => { menu.abrirPrograma(nombre, codigo, "Mis programas"); irA("editor"); },
        botones: [
          botonChico("✎", `Renombrar ${nombre}`, () => menu.renombrar(nombre)),
          botonChico("🗑", `Borrar ${nombre}`, () => menu.borrar(nombre)),
        ],
      });
    }));
  }

  function contar() {
    document.getElementById("cuenta-ejemplos").textContent = Object.keys(ejemplos).length || "";
    document.getElementById("cuenta-mios").textContent = menu.almacen.disponible ? (menu.almacen.listar().length || "") : "";
  }

  function mostrar() {
    contar();
    const actual = VISTAS.includes(location.hash.slice(1)) ? location.hash.slice(1) : "editor";
    for (const v of VISTAS) document.getElementById(`vista-${v}`).hidden = v !== actual;
    document.querySelector(".principal").dataset.vistaActual = actual;
    for (const a of document.querySelectorAll("[data-vista-nav]")) {
      if (a.dataset.vistaNav === actual) a.setAttribute("aria-current", "page");
      else a.removeAttribute("aria-current");
    }
    if (actual === "ejemplos") pintarEjemplos();
    if (actual === "mis-programas") pintarMios();
    if (actual === "editor") alMostrarEditor();
  }

  document.getElementById("btn-guardar-actual").addEventListener("click", () => menu.guardarActual());
  document.getElementById("btn-abrir-c").addEventListener("click", () => menu.abrirSelector());
  document.getElementById("btn-nuevo").addEventListener("click", () => { menu.nuevo(); irA("editor"); });
  document.getElementById("btn-nuevo-lateral").addEventListener("click", () => { menu.nuevo(); irA("editor"); });
  window.addEventListener("hashchange", mostrar);
  mostrar();

  return {
    irA,
    refrescarMios: () => { contar(); if (location.hash === "#mis-programas") pintarMios(); },
  };
}
