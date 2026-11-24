// Árbol sintáctico como grafo: lee el texto de imprimir_arbol() y lo dibuja en SVG
// (arriba → abajo), con zoom, arrastre y nodos que se pliegan con un clic.

const DECLARACIONES = new Set(["Programa", "Funcion", "Parametro", "DeclVar", "ListaInit"]);
const SENTENCIAS = new Set(["Bloque", "If", "While", "DoWhile", "For", "Return", "Break", "Continue",
  "Switch", "Case", "SentExpr", "Vacia"]);
export function categoria(clase) {
  if (DECLARACIONES.has(clase)) return "decl";
  if (SENTENCIAS.has(clase)) return "sent";
  return "expr";
}

// ---------- 1. Texto → árbol ----------
function nodoDeLinea(linea) {
  const m = linea.match(/^(\w+)\((.*)\)(?:\s+:\s+(.+))?$/);
  if (!m) return { clase: linea, atributos: [], tipo: null, hijos: [] };
  const atributos = m[2] ? m[2].split(/, (?=\w+=)/) : [];
  return { clase: m[1], atributos, tipo: m[3] ?? null, hijos: [] };
}

export function parsearArbol(texto) {
  let raiz = null;
  const pila = []; // { sangria, nodo, campo? }
  for (const cruda of (texto || "").split("\n")) {
    if (!cruda.trim()) continue;
    const sangria = cruda.length - cruda.trimStart().length;
    const linea = cruda.trim();
    while (pila.length && pila[pila.length - 1].sangria >= sangria) pila.pop();
    const campo = linea.match(/^\.(\w+):$/);
    if (campo) {
      if (pila.length) pila.push({ sangria, nodo: pila[pila.length - 1].nodo, campo: campo[1] });
      continue;
    }
    const nodo = nodoDeLinea(linea);
    const arriba = pila[pila.length - 1];
    if (!arriba) raiz ??= nodo;
    else arriba.nodo.hijos.push({ campo: arriba.campo ?? "", nodo });
    pila.push({ sangria, nodo });
  }
  return raiz;
}

// ---------- 2. Distribución (árbol ordenado, sin encimar nodos) ----------
const SEP_X = 18;
const NIVEL = 92;
const ALTO = 44;

export function medir(nodo) {
  const textos = [nodo.clase, [...nodo.atributos, nodo.tipo ? `: ${nodo.tipo}` : ""].filter(Boolean).join(" ")];
  const largo = Math.max(...textos.map((t) => t.length));
  return Math.min(240, Math.max(64, largo * 7.2 + 24));
}

export function distribuir(raiz, plegados = new Set()) {
  const nodos = [];
  const aristas = [];
  // ancho que ocupa cada subárbol
  const anchoSub = new Map();
  function calcular(n) {
    const propio = medir(n);
    const hijos = plegados.has(n) ? [] : n.hijos;
    const suma = hijos.reduce((s, h) => s + calcular(h.nodo), 0) + SEP_X * Math.max(0, hijos.length - 1);
    const w = Math.max(propio, suma);
    anchoSub.set(n, w);
    return w;
  }
  function colocar(n, izquierda, profundidad, padre, campo) {
    const w = anchoSub.get(n);
    const hijos = plegados.has(n) ? [] : n.hijos;
    const suma = hijos.reduce((s, h) => s + anchoSub.get(h.nodo), 0) + SEP_X * Math.max(0, hijos.length - 1);
    let x0 = izquierda + (w - suma) / 2;
    const centros = [];
    for (const h of hijos) {
      centros.push(colocar(h.nodo, x0, profundidad + 1, n, h.campo));
      x0 += anchoSub.get(h.nodo) + SEP_X;
    }
    const x = centros.length ? (centros[0] + centros[centros.length - 1]) / 2 : izquierda + w / 2;
    const item = { nodo: n, x, y: profundidad * NIVEL, ancho: medir(n), alto: ALTO, padre, campo,
      plegado: plegados.has(n), tieneHijos: n.hijos.length > 0 };
    nodos.push(item);
    return x;
  }
  if (!raiz) return { nodos, aristas, ancho: 0, alto: 0 };
  const total = calcular(raiz);
  colocar(raiz, 0, 0, null, "");
  const porNodo = new Map(nodos.map((it) => [it.nodo, it]));
  for (const it of nodos) if (it.padre) aristas.push({ de: porNodo.get(it.padre), a: it, campo: it.campo });
  const profundidad = Math.max(...nodos.map((it) => it.y));
  return { nodos, aristas, ancho: total, alto: profundidad + ALTO };
}

// ---------- 3. Dibujo en SVG ----------
const SVG = "http://www.w3.org/2000/svg";
const svgEl = (tag, attrs = {}) => {
  const e = document.createElementNS(SVG, tag);
  for (const [k, v] of Object.entries(attrs)) e.setAttribute(k, v);
  return e;
};

export function dibujarGrafo(contenedor, texto) {
  const raiz = parsearArbol(texto);
  const plegados = new Set();
  const marco = document.createElement("div");
  marco.className = "grafo";
  const barra = document.createElement("div");
  barra.className = "grafo-barra";
  barra.innerHTML = `
    <span class="grafo-leyenda"><i class="l-decl"></i>Declaración <i class="l-sent"></i>Sentencia <i class="l-expr"></i>Expresión</span>
    <span class="grafo-ayuda">Arrastra para moverte · rueda para acercar · clic en un nodo para plegarlo</span>
    <span class="grafo-botones">
      <button type="button" class="boton chico" data-z="-" aria-label="Alejar">−</button>
      <button type="button" class="boton chico" data-z="+" aria-label="Acercar">+</button>
      <button type="button" class="boton chico" data-z="inicio">Tamaño real</button>
      <button type="button" class="boton chico" data-z="todo">Ver todo</button>
      <button type="button" class="boton chico" data-z="expandir">Expandir todo</button>
    </span>`;
  const svg = svgEl("svg", { class: "grafo-svg", role: "img", "aria-label": "Árbol sintáctico" });
  const capa = svgEl("g");
  svg.append(capa);
  marco.append(barra, svg);
  contenedor.replaceChildren(marco);
  if (!raiz) return;

  let vista = { x: 0, y: 0, w: 1, h: 1 };
  const aplicar = () => svg.setAttribute("viewBox", `${vista.x} ${vista.y} ${vista.w} ${vista.h}`);
  let medidas;

  function pintar() {
    medidas = distribuir(raiz, plegados);
    capa.replaceChildren();
    for (const a of medidas.aristas) {
      const y1 = a.de.y + ALTO, y2 = a.a.y, ym = (y1 + y2) / 2;
      capa.append(svgEl("path", { class: "grafo-arista", d: `M${a.de.x},${y1} C${a.de.x},${ym} ${a.a.x},${ym} ${a.a.x},${y2}` }));
      if (a.campo) {
        const t = svgEl("text", { class: "grafo-campo", x: (a.de.x + a.a.x) / 2, y: ym - 3, "text-anchor": "middle" });
        t.textContent = a.campo;
        capa.append(t);
      }
    }
    for (const it of medidas.nodos) {
      const g = svgEl("g", { class: `grafo-nodo n-${categoria(it.nodo.clase)}${it.tieneHijos ? " plegable" : ""}`,
        transform: `translate(${it.x - it.ancho / 2},${it.y})`, tabindex: it.tieneHijos ? "0" : "-1" });
      g.append(svgEl("rect", { width: it.ancho, height: ALTO, rx: 9 }));
      const t1 = svgEl("text", { class: "grafo-clase", x: it.ancho / 2, y: 18, "text-anchor": "middle" });
      t1.textContent = it.nodo.clase + (it.plegado ? ` (+${contarDescendientes(it.nodo)})` : "");
      const detalle = [...it.nodo.atributos, it.nodo.tipo ? `: ${it.nodo.tipo}` : ""].filter(Boolean).join("  ");
      const t2 = svgEl("text", { class: "grafo-detalle", x: it.ancho / 2, y: 34, "text-anchor": "middle" });
      t2.textContent = detalle.length > 32 ? detalle.slice(0, 31) + "…" : detalle;
      const titulo = svgEl("title");
      titulo.textContent = `${it.nodo.clase}(${it.nodo.atributos.join(", ")})${it.nodo.tipo ? " : " + it.nodo.tipo : ""}`;
      g.append(titulo, t1, t2);
      if (it.tieneHijos) {
        const alternar = () => { plegados.has(it.nodo) ? plegados.delete(it.nodo) : plegados.add(it.nodo); pintar(); };
        g.addEventListener("click", (e) => { if (!movido) alternar(); e.stopPropagation(); });
        g.addEventListener("keydown", (e) => { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); alternar(); } });
      }
      capa.append(g);
    }
  }
  const contarDescendientes = (n) => n.hijos.reduce((s, h) => s + 1 + contarDescendientes(h.nodo), 0);

  // Al abrir: tamaño real (1:1), con la raíz centrada arriba, para que el texto se lea.
  function inicial() {
    const r = svg.getBoundingClientRect();
    const m = 24;
    vista.w = r.width || 800;
    vista.h = r.height || 400;
    const raizX = medidas.nodos.find((it) => it.nodo === raiz).x;
    vista.x = medidas.ancho + 2 * m <= vista.w ? -m - (vista.w - medidas.ancho - 2 * m) / 2 : raizX - vista.w / 2;
    vista.y = -m;
    aplicar();
  }
  // "Ver todo": todo el árbol en el recuadro, aunque se vea más chico.
  function verTodo() {
    const r = svg.getBoundingClientRect();
    const m = 24;
    const w = medidas.ancho + 2 * m, h = medidas.alto + 2 * m;
    const proporcion = (r.width || 800) / (r.height || 400);
    vista.w = Math.max(w, h * proporcion);
    vista.h = vista.w / proporcion;
    vista.x = -m - (vista.w - w) / 2;
    vista.y = -m - (vista.h - h) / 2;
    aplicar();
  }
  function zoom(f, cx = vista.x + vista.w / 2, cy = vista.y + vista.h / 2) {
    const nw = Math.min(Math.max(vista.w * f, 160), Math.max(medidas.ancho, medidas.alto, 400) * 3);
    const k = nw / vista.w;
    vista = { x: cx - (cx - vista.x) * k, y: cy - (cy - vista.y) * k, w: nw, h: vista.h * k };
    aplicar();
  }

  // arrastrar para moverse
  let arrastre = null, movido = false;
  svg.addEventListener("pointerdown", (e) => {
    arrastre = { x: e.clientX, y: e.clientY, vx: vista.x, vy: vista.y };
    movido = false;
    svg.setPointerCapture(e.pointerId);
  });
  svg.addEventListener("pointermove", (e) => {
    if (!arrastre) return;
    const r = svg.getBoundingClientRect();
    const dx = (e.clientX - arrastre.x) * (vista.w / r.width), dy = (e.clientY - arrastre.y) * (vista.h / r.height);
    if (Math.abs(e.clientX - arrastre.x) + Math.abs(e.clientY - arrastre.y) > 4) movido = true;
    vista.x = arrastre.vx - dx; vista.y = arrastre.vy - dy;
    aplicar();
  });
  svg.addEventListener("pointerup", () => { arrastre = null; setTimeout(() => { movido = false; }, 0); });
  svg.addEventListener("wheel", (e) => {
    e.preventDefault();
    const r = svg.getBoundingClientRect();
    const cx = vista.x + ((e.clientX - r.left) / r.width) * vista.w;
    const cy = vista.y + ((e.clientY - r.top) / r.height) * vista.h;
    zoom(e.deltaY > 0 ? 1.15 : 1 / 1.15, cx, cy);
  }, { passive: false });
  barra.addEventListener("click", (e) => {
    const z = e.target.closest("[data-z]")?.dataset.z;
    if (z === "+") zoom(1 / 1.25);
    if (z === "-") zoom(1.25);
    if (z === "inicio") inicial();
    if (z === "todo") verTodo();
    if (z === "expandir") { plegados.clear(); pintar(); inicial(); }
  });

  pintar();
  requestAnimationFrame(inicial);
}
