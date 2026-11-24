// Carga el compilador en Pyodide. Lo usan el worker (navegador) y las pruebas (Node).
const RAIZ_PY = "/home/pyodide";

export async function iniciarMotor({ cargarPyodide, leerTexto, alProgreso = () => {} }) {
  alProgreso("Descargando Python (Pyodide)…");
  const [pyodide, paquete, puente] = await Promise.all([
    cargarPyodide(),
    leerTexto("data/compilador.json").then(JSON.parse),
    leerTexto("py/puente.py"),
  ]);

  alProgreso("Instalando el compilador…");
  for (const [ruta, contenido] of Object.entries(paquete)) {
    const destino = `${RAIZ_PY}/${ruta}`;
    pyodide.FS.mkdirTree(destino.slice(0, destino.lastIndexOf("/")));
    pyodide.FS.writeFile(destino, contenido, { encoding: "utf8" });
  }
  pyodide.FS.writeFile(`${RAIZ_PY}/puente.py`, puente, { encoding: "utf8" });
  pyodide.runPython(`import sys\nif "${RAIZ_PY}" not in sys.path: sys.path.insert(0, "${RAIZ_PY}")`);
  const compilarJson = pyodide.pyimport("puente").compilar_json;

  alProgreso("Listo");
  return {
    async compilar(codigo, destino) {
      return JSON.parse(compilarJson(codigo, destino));
    },
  };
}
