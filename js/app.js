// Página principal: conecta editor, compilador (worker), paneles, consola, descargas y vistas.
import { crearCompilador } from "./compilador-cliente.js";
import { crearEditor } from "./editor.js";
import { EXTENSION, nombreDescarga, textoError, filasTokens } from "./formato.js";
import { iniciarMenu } from "./menu-programas.js";
import { normalizarNombre } from "./programas.js";
import { escapar, resaltarAsm, resaltarVhdl } from "./resaltado.js";
import { dibujarGrafo } from "./arbol-grafo.js";
import { iniciarVistas } from "./vistas.js";

const $ = (s) => document.querySelector(s);
const NOMBRES = { riscv: "RISC-V", arm: "ARM", mips: "MIPS" };

// ---------- Preferencias (localStorage puede no existir) ----------
export function leerPref(clave) {
  try { return localStorage.getItem(clave); } catch { return null; }
}
export function guardarPref(clave, valor) {
  try { localStorage.setItem(clave, valor); } catch { /* sin almacenamiento: se ignora */ }
}

// ---------- Estado ----------
const estado = {
  destino: ["riscv", "arm", "mips"].includes(leerPref("cc.destino")) ? leerPref("cc.destino") : "riscv",
  pestana: "codigo_maquina",
  resultado: null,      // última compilación correcta
  yaCompilo: false,
  compilando: false,
  listo: false,
  nombre: leerPref("cc.nombre") || "collatz.c",
};

const ejemplos = await fetch("data/ejemplos.json").then((r) => r.json()).catch(() => ({}));
const codigoGuardado = leerPref("cc.codigo");
const editor = crearEditor($("#editor"), codigoGuardado ?? ejemplos["collatz.c"] ?? "int main() {\n    return 0;\n}\n",
  { alCompilar: () => compilar() });

let temporizador;
editor.alCambiar((codigo) => {
  clearTimeout(temporizador);
  temporizador = setTimeout(() => guardarPref("cc.codigo", codigo), 300);
});

// ---------- Consola (desplegable) y barra de estado ----------
function abrirConsola(abrir) {
  $("#consola-panel").hidden = !abrir;
  $("#btn-consola").setAttribute("aria-expanded", String(abrir));
}
function consola(lineas) {
  $("#consola").replaceChildren(...lineas.map(({ clase, texto, linea, columna }) => {
    const div = document.createElement("div");
    div.className = `linea ${clase}`;
    div.textContent = texto;
    if (linea) {
      div.classList.add("clic");
      div.title = "Ir a la línea";
      div.addEventListener("click", () => editor.irA(linea, columna));
    }
    return div;
  }));
  // La barra inferior resume la primera línea; la insignia cuenta errores y avisos.
  const primera = lineas[0];
  const est = $("#estado");
  est.textContent = primera ? primera.texto : "";
  est.className = `estado ${primera?.clase || ""}`;
  const problemas = lineas.filter((l) => l.clase === "error" || l.clase === "aviso").length;
  const insignia = $("#insignia");
  insignia.hidden = problemas === 0;
  insignia.textContent = String(problemas);
  insignia.classList.toggle("error", lineas.some((l) => l.clase === "error"));
  if (lineas.some((l) => l.clase === "error")) abrirConsola(true);
}
$("#btn-consola").addEventListener("click", () => abrirConsola($("#consola-panel").hidden));
$("#estado").addEventListener("click", () => abrirConsola(true));
$("#btn-cerrar-consola").addEventListener("click", () => abrirConsola(false));
$("#btn-limpiar").addEventListener("click", () => consola([]));

// ---------- Selector de destino ----------
function ponerDestino(d) {
  estado.destino = d;
  document.body.dataset.destino = d;
  guardarPref("cc.destino", d);
  for (const b of document.querySelectorAll(".selector button")) {
    b.setAttribute("aria-checked", String(b.dataset.destino === d));
  }
  $("#btn-asm").textContent = `↓ ${EXTENSION[d]}`;
  $("#titulo-asm").textContent = NOMBRES[d];
}
for (const b of document.querySelectorAll(".selector button")) {
  b.addEventListener("click", () => {
    if (b.dataset.destino === estado.destino) return;
    ponerDestino(b.dataset.destino);
    if (estado.yaCompilo) compilar();
  });
}
ponerDestino(estado.destino);

// ---------- Salidas: panel ASM y panel de la fase elegida ----------
// Qué muestra cada fase de la cinta en el panel de abajo.
const VISTAS_FASE = {
  tokens: ["Tokens", "Lo que produce el análisis léxico"],
  arbol: ["Árbol sintáctico", "Clic en un nodo para plegarlo; el nombre sobre cada línea es el campo del padre"],
  semantico: ["Árbol con tipos", "El análisis semántico agrega el tipo de cada expresión (: int, : char…)"],
  tac: ["Código de tres direcciones", "Representación intermedia, igual para las tres arquitecturas"],
  ensamblador: ["Ensamblador generado", "Salida de la generación de código"],
  codigo_maquina: ["Código máquina", "Dirección, palabra de 32 bits e instrucción"],
  vhdl: ["Vista previa del VHDL", "Procesador segmentado, programa en la ROM y testbench en un solo archivo"],
};

function textoPestana(p) {
  const r = estado.resultado;
  if (!r) return "";
  if (p === "tokens") {
    return filasTokens(r.tokens).map((t) => `${t.tipo}\t${t.valor}\t${t.linea}:${t.columna}`).join("\n");
  }
  if (p === "semantico") return r.arbol || "";
  return r[p] || "";
}

function pintarAsm() {
  const r = estado.resultado;
  if (!r) return;
  const pre = document.createElement("pre");
  pre.innerHTML = resaltarAsm(r.ensamblador || "", r.destino);
  $("#salida-asm").replaceChildren(pre);
}

function pintarSalida() {
  const s = $("#salida");
  const p = estado.pestana;
  const [titulo, detalle] = VISTAS_FASE[p];
  $("#titulo-fase").textContent = titulo;
  $("#detalle-fase").textContent = detalle;
  $("#detalle-fase").title = detalle;
  const r = estado.resultado;
  $("#btn-vhdl-panel").hidden = !(p === "vhdl" && r);
  if (!r) return;
  if (p === "tokens") {
    const filas = filasTokens(r.tokens).map((t) =>
      `<tr><td>${escapar(String(t.tipo))}</td><td>${escapar(String(t.valor))}</td><td>${t.linea}</td><td>${t.columna}</td></tr>`).join("");
    s.innerHTML = `<table class="tabla-tokens"><thead><tr><th>Tipo</th><th>Valor</th><th>Línea</th><th>Columna</th></tr></thead><tbody>${filas}</tbody></table>`;
  } else if (p === "arbol" || p === "semantico") {
    // Sintáctico: sin tipos. Semántico: con los tipos que agregó el análisis.
    const texto = p === "arbol" ? (r.arbol || "").replace(/\s+: [^\n]+/g, "") : r.arbol;
    dibujarGrafo(s, texto);
  } else if (p === "vhdl") {
    const lineas = r.vhdl.split("\n").length;
    const info = document.createElement("p");
    info.className = "info-archivo";
    info.textContent = `${nombreDescarga(r.destino, "vhd")} · ${lineas.toLocaleString("es")} líneas · ${(new Blob([r.vhdl]).size / 1024).toFixed(0)} KB`;
    const pre = document.createElement("pre");
    pre.className = "vhd";
    pre.innerHTML = resaltarVhdl(r.vhdl);
    s.replaceChildren(info, pre);
  } else {
    const pre = document.createElement("pre");
    if (p === "ensamblador") pre.innerHTML = resaltarAsm(r.ensamblador || "", r.destino);
    else pre.textContent = r[p] || "";
    s.replaceChildren(pre);
  }
}

// ---------- Cinta de fases: estado del compilador + selector de vista ----------
const cinta = $("#cinta");
const BOTONES_FASE = [...cinta.querySelectorAll("button")];
const FASES = BOTONES_FASE.map((b) => b.dataset.fase);
function pintarCinta(estadoCinta, faseError) {
  cinta.classList.toggle("trabajando", estadoCinta === "trabajando");
  const hasta = estadoCinta === "ok" ? FASES.length : FASES.indexOf(faseError);
  BOTONES_FASE.forEach((b, i) => {
    b.classList.toggle("hecha", estadoCinta !== "trabajando" && i < hasta);
    b.classList.toggle("fallo", estadoCinta === "error" && i === hasta);
    const detalle = b.classList.contains("hecha") ? "completa" : b.classList.contains("fallo") ? "aquí se detuvo" : "pendiente";
    b.setAttribute("aria-label", `${b.dataset.fase}: ${detalle}`);
  });
}
function elegirFase(vista) {
  estado.pestana = vista;
  guardarPref("cc.fase", vista);
  for (const b of BOTONES_FASE) {
    const elegido = b.dataset.vistaFase === vista;
    b.setAttribute("aria-selected", String(elegido));
    b.tabIndex = elegido ? 0 : -1;
  }
  pintarSalida();
}
BOTONES_FASE.forEach((b, i) => {
  // Un clic abre el resultado de esa fase en la vista Resultados.
  b.addEventListener("click", () => { elegirFase(b.dataset.vistaFase); location.hash = "resultados"; });
  // flechas izquierda/derecha entre fases, como un control segmentado
  b.addEventListener("keydown", (e) => {
    const paso = e.key === "ArrowRight" ? 1 : e.key === "ArrowLeft" ? -1 : 0;
    if (!paso) return;
    e.preventDefault();
    const sig = BOTONES_FASE[(i + paso + BOTONES_FASE.length) % BOTONES_FASE.length];
    sig.focus();
    elegirFase(sig.dataset.vistaFase);
  });
});
pintarCinta("pendiente");
elegirFase(VISTAS_FASE[leerPref("cc.fase")] ? leerPref("cc.fase") : "codigo_maquina");

// ---------- Compilar ----------
const compilador = crearCompilador({
  alProgreso: (texto) => { $("#carga-texto").textContent = texto; },
  alListo: () => {
    estado.listo = true;
    $("#carga").classList.add("oculta");
    $("#btn-compilar").disabled = false;
    consola([{ clase: "info", texto: "Compilador listo. Presiona Compilar o Ctrl+Enter." }]);
  },
  alFallo: (texto) => {
    const t = document.querySelector(".tarjeta");
    t.classList.add("fallo");
    t.querySelector("h2").textContent = "No se pudo cargar el compilador";
    $("#carga-texto").textContent = `${texto}. Revisa tu conexión y recarga.`;
    t.querySelector(".giro").hidden = true;
    consola([{ clase: "error", texto: `No se pudo cargar el compilador: ${texto}` }]);
  },
});

export async function compilar() {
  if (!estado.listo || estado.compilando) return;
  if (!["", "#editor", "#resultados"].includes(location.hash)) location.hash = "editor";
  estado.compilando = true;
  const destino = estado.destino;
  const boton = $("#btn-compilar");
  boton.disabled = true;
  boton.textContent = "Compilando…";
  consola([{ clase: "info", texto: `Compilando para ${NOMBRES[destino]}…` }]);
  pintarCinta("trabajando");

  const r = await compilador.compilar(editor.obtener(), destino);
  estado.compilando = false;
  estado.yaCompilo = true;
  boton.disabled = false;
  boton.textContent = "Compilar";

  const avisos = (r.avisos || []).map((a) => ({
    clase: "aviso", texto: `⚠ aviso · línea ${a.linea}: ${a.mensaje}`, linea: a.linea,
  }));

  if (r.ok) {
    estado.resultado = r;
    editor.marcarError(null);
    for (const id of ["#salida", "#salida-asm"]) $(id).classList.remove("obsoleta");
    for (const id of ["#btn-vhdl", "#btn-copiar", "#btn-asm", "#btn-copiar-asm"]) $(id).disabled = false;
    pintarAsm();
    pintarSalida();
    pintarCinta("ok");
    const k = avisos.length;
    consola([{ clase: "exito", texto: `✓ Compilado para ${NOMBRES[destino]} en ${r.ms} ms · ${k} aviso${k === 1 ? "" : "s"}` }, ...avisos]);
  } else {
    editor.marcarError(r.error.linea);
    pintarCinta("error", r.error.fase);
    if (estado.resultado) for (const id of ["#salida", "#salida-asm"]) $(id).classList.add("obsoleta");
    $("#btn-vhdl").disabled = true;
    consola([{ clase: "error", texto: `✗ ${textoError(r.error)}`, linea: r.error.linea, columna: r.error.columna }, ...avisos]);
  }
  // Si el destino cambió mientras compilaba, recompilar con el nuevo.
  if (estado.destino !== destino) compilar();
}
$("#btn-compilar").addEventListener("click", compilar);
document.addEventListener("keydown", (e) => {
  if ((e.ctrlKey || e.metaKey) && e.key === "Enter") { e.preventDefault(); compilar(); }
});

// ---------- Descargas y copiar ----------
export function descargar(nombre, texto) {
  const url = URL.createObjectURL(new Blob([texto], { type: "text/plain;charset=utf-8" }));
  const a = Object.assign(document.createElement("a"), { href: url, download: nombre });
  document.body.append(a);
  a.click();
  a.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
function descargarVhdl() {
  const r = estado.resultado;
  if (r) descargar(nombreDescarga(r.destino, "vhd"), r.vhdl);
}
$("#btn-vhdl").addEventListener("click", descargarVhdl);
$("#btn-vhdl-panel").addEventListener("click", descargarVhdl);
$("#btn-asm").addEventListener("click", () => {
  const r = estado.resultado;
  if (r) descargar(nombreDescarga(r.destino, "asm"), r.ensamblador);
});
async function copiar(boton, texto) {
  try {
    await navigator.clipboard.writeText(texto);
    boton.textContent = "¡Copiado!";
  } catch {
    boton.textContent = "No se pudo";
  }
  setTimeout(() => { boton.textContent = "Copiar"; }, 1400);
}
$("#btn-copiar").addEventListener("click", () => copiar($("#btn-copiar"), textoPestana(estado.pestana)));
$("#btn-copiar-asm").addEventListener("click", () => copiar($("#btn-copiar-asm"), textoPestana("ensamblador")));

// ---------- Editores: siempre lado a lado (C | ensamblador) ----------
const area = $("#area");
area.dataset.vista = "arriba";

// ---------- Menús desplegables simples (Vista, Atajos) ----------
const MENUS = [["#btn-atajos", "#lista-atajos"]];
function cerrarMenus() {
  for (const [b, l] of MENUS) { $(l).hidden = true; $(b).setAttribute("aria-expanded", "false"); }
}
for (const [b, l] of MENUS) {
  $(b).addEventListener("click", (e) => {
    e.stopPropagation();
    const abrir = $(l).hidden;
    cerrarMenus();
    $(l).hidden = !abrir;
    $(b).setAttribute("aria-expanded", String(abrir));
  });
}
document.addEventListener("click", (e) => { if (!e.target.closest("#menu-atajos")) cerrarMenus(); });
document.addEventListener("keydown", (e) => { if (e.key === "Escape") cerrarMenus(); });

// ---------- Divisores arrastrables ----------
const LIMITES = [15, 85];
function ponerTamano(variable, pct) {
  const v = Math.min(LIMITES[1], Math.max(LIMITES[0], pct));
  document.documentElement.style.setProperty(variable, `${v}%`);
  guardarPref(`cc${variable}`, String(v));
}
for (const variable of ["--split-editores"]) {
  const v = parseFloat(leerPref(`cc${variable}`));
  if (v) ponerTamano(variable, v);
}

// El único divisor reparte el ancho entre C y ensamblador.
function config() {
  return { variable: "--split-editores", eje: "x", caja: $("#editores") };
}
function porcentaje(ev, { eje, caja, invertido }) {
  const r = caja.getBoundingClientRect();
  const pct = eje === "x" ? ((ev.clientX - r.left) / r.width) * 100 : ((ev.clientY - r.top) / r.height) * 100;
  return invertido ? 100 - pct : pct;
}
for (const divisor of document.querySelectorAll(".area .divisor")) {
  divisor.addEventListener("pointerdown", (e) => {
    const c = config(divisor);
    divisor.setPointerCapture(e.pointerId);
    divisor.classList.add("activo");
    document.body.style.userSelect = "none";
    const mover = (ev) => ponerTamano(c.variable, porcentaje(ev, c));
    const soltar = () => {
      divisor.classList.remove("activo");
      document.body.style.userSelect = "";
      divisor.removeEventListener("pointermove", mover);
      divisor.removeEventListener("pointerup", soltar);
    };
    divisor.addEventListener("pointermove", mover);
    divisor.addEventListener("pointerup", soltar);
  });
  divisor.addEventListener("keydown", (e) => {
    const c = config(divisor);
    const actual = parseFloat(getComputedStyle(document.documentElement).getPropertyValue(c.variable)) || 50;
    const menos = c.eje === "x" ? "ArrowLeft" : "ArrowUp";
    const mas = c.eje === "x" ? "ArrowRight" : "ArrowDown";
    const signo = c.invertido ? -1 : 1;
    if (e.key === menos) { e.preventDefault(); ponerTamano(c.variable, actual - 2 * signo); }
    if (e.key === mas) { e.preventDefault(); ponerTamano(c.variable, actual + 2 * signo); }
  });
}

// ---------- Nombre del programa (título editable, como en CodePen) ----------
const entradaNombre = $("#nombre-programa");
export function ponerNombre(nombre) {
  estado.nombre = nombre;
  entradaNombre.value = nombre;
  entradaNombre.size = Math.max(nombre.length, 6);
  document.title = `${nombre} · Compilador C a Ensamblador`;
  guardarPref("cc.nombre", nombre);
}
ponerNombre(estado.nombre);
entradaNombre.addEventListener("change", () => {
  const n = normalizarNombre(entradaNombre.value);
  ponerNombre(n ?? estado.nombre);
});
entradaNombre.addEventListener("input", () => { entradaNombre.size = Math.max(entradaNombre.value.length, 6); });
entradaNombre.addEventListener("keydown", (e) => {
  if (e.key === "Enter") entradaNombre.blur();
  if (e.key === "Escape") { entradaNombre.value = estado.nombre; entradaNombre.blur(); }
});

// ---------- Menú de programas y vistas de la barra lateral ----------
let vistas;
const menu = iniciarMenu({
  editor, ejemplos, consola, ponerNombre, descargar,
  obtenerNombre: () => estado.nombre,
  alCambiarMios: () => vistas?.refrescarMios(),
});
vistas = iniciarVistas({ ejemplos, menu, alMostrarEditor: () => editor.enfocar?.() });

export { editor, ejemplos, estado, consola, menu, vistas };
