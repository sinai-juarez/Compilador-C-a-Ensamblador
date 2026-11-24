// Lado de la página: habla con js/worker.js y devuelve promesas por cada compilación.
const RECARGAR = "El compilador dejó de responder; recarga la página.";

function workerReal() {
  return new Worker(new URL("./worker.js", import.meta.url), { type: "module" });
}

export function crearCompilador({
  alProgreso = () => {}, alListo = () => {}, alFallo = () => {}, crearWorker = workerReal,
} = {}) {
  const worker = crearWorker();
  const pendientes = new Map(); // id -> { resolve, destino }
  let siguienteId = 1;
  let listo = false;
  let muerto = false;

  function errorInterno(destino, detalle) {
    const mensaje = `Error interno del compilador: ${detalle ? `${detalle}. ` : ""}${RECARGAR}`;
    return { ok: false, destino, avisos: [], error: { fase: "interno", linea: 0, columna: 0, mensaje, texto: mensaje } };
  }

  worker.onmessage = ({ data }) => {
    if (data.tipo === "progreso") alProgreso(data.texto);
    else if (data.tipo === "listo") { listo = true; alListo(); }
    else if (data.tipo === "fallo") alFallo(data.texto);
    else if (data.tipo === "resultado") {
      pendientes.get(data.id)?.resolve(data.r);
      pendientes.delete(data.id);
    }
  };
  worker.onerror = (e) => {
    muerto = true;
    const detalle = e?.message || "";
    // Nada queda esperando para siempre: cada compilación pendiente termina con error.
    for (const { resolve, destino } of pendientes.values()) resolve(errorInterno(destino, detalle));
    pendientes.clear();
    if (!listo) alFallo(detalle || "El compilador no pudo iniciar");
  };

  return {
    compilar(codigo, destino) {
      if (muerto) return Promise.resolve(errorInterno(destino, ""));
      const id = siguienteId++;
      return new Promise((resolve) => {
        pendientes.set(id, { resolve, destino });
        worker.postMessage({ tipo: "compilar", id, codigo, destino });
      });
    },
  };
}
