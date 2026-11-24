// Web Worker (type: "module"): corre Pyodide fuera del hilo de la página para que no se congele.
import { iniciarMotor } from "./motor.js";

const PYODIDE = "https://cdn.jsdelivr.net/pyodide/v0.26.4/full/";
const RAIZ_WEB = new URL("../", import.meta.url);

const listo = iniciarMotor({
  cargarPyodide: async () => {
    const { loadPyodide } = await import(`${PYODIDE}pyodide.mjs`);
    return loadPyodide({ indexURL: PYODIDE });
  },
  leerTexto: async (ruta) => {
    const resp = await fetch(new URL(ruta, RAIZ_WEB));
    if (!resp.ok) throw new Error(`No se pudo descargar ${ruta} (${resp.status})`);
    return resp.text();
  },
  alProgreso: (texto) => postMessage({ tipo: "progreso", texto }),
});

listo.then(
  () => postMessage({ tipo: "listo" }),
  (e) => postMessage({ tipo: "fallo", texto: String(e?.message || e) }),
);

onmessage = async ({ data }) => {
  if (data?.tipo !== "compilar") return;
  const motor = await listo;
  let r;
  try {
    r = await motor.compilar(data.codigo, data.destino);
  } catch (e) {
    const mensaje = `Error interno del compilador: ${e?.message || e}`;
    r = { ok: false, destino: data.destino, avisos: [],
          error: { fase: "interno", linea: 0, columna: 0, mensaje, texto: mensaje } };
  }
  postMessage({ tipo: "resultado", id: data.id, r });
};
