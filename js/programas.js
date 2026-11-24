// "Mis programas": programas del usuario guardados en el navegador (localStorage).
const CLAVE = "cc.misProgramas";
const NO_DISPONIBLE = "No se puede guardar en este navegador";

function probar(storage) {
  try {
    if (!storage) return false;
    const k = "cc.__prueba";
    storage.setItem(k, "1");
    storage.removeItem(k);
    return true;
  } catch {
    return false;
  }
}

export function crearAlmacen(storage) {
  if (arguments.length === 0) {
    // Con cookies bloqueadas, solo leer localStorage ya lanza SecurityError.
    try { storage = globalThis.localStorage; } catch { storage = null; }
  }
  const disponible = probar(storage);

  function leer() {
    if (!disponible) return {};
    try {
      const datos = JSON.parse(storage.getItem(CLAVE) || "{}");
      return datos && typeof datos === "object" ? datos : {};
    } catch {
      return {};
    }
  }

  function escribir(datos) {
    if (!disponible) throw new Error(NO_DISPONIBLE);
    try {
      storage.setItem(CLAVE, JSON.stringify(datos));
    } catch {
      throw new Error(NO_DISPONIBLE);
    }
  }

  return {
    disponible,
    listar: () => Object.keys(leer()).sort((a, b) => a.localeCompare(b, "es")),
    obtener: (nombre) => leer()[nombre] ?? null,
    existe: (nombre) => Object.prototype.hasOwnProperty.call(leer(), nombre),
    guardar(nombre, codigo) {
      const d = leer();
      d[nombre] = codigo;
      escribir(d);
    },
    renombrar(viejo, nuevo) {
      const d = leer();
      if (!(viejo in d) || viejo === nuevo) return;
      d[nuevo] = d[viejo];
      delete d[viejo];
      escribir(d);
    },
    borrar(nombre) {
      const d = leer();
      delete d[nombre];
      escribir(d);
    },
  };
}

export function normalizarNombre(s) {
  if (typeof s !== "string") return null;
  const n = s.trim();
  if (!n || /[\/\\]/.test(n)) return null;
  return /\.[ch]$/i.test(n) ? n : `${n}.c`;
}
