// Funciones de formato sin DOM (se prueban con node --test).
export const EXTENSION = { riscv: ".s", arm: ".s", mips: ".asm" };
export const TAMANO_MAXIMO = 200000;

export function nombreDescarga(destino, tipo) {
  const ext = tipo === "vhd" ? ".vhd" : EXTENSION[destino];
  return `programa_${destino}${ext}`;
}

export function textoError(err) {
  if (err.linea) {
    return `${err.fase} · línea ${err.linea}, columna ${err.columna}: ${err.mensaje}`;
  }
  return `${err.fase}: ${err.mensaje}`;
}

export function filasTokens(tokens) {
  return (tokens || []).map(([tipo, valor, linea, columna]) => ({ tipo, valor, linea, columna }));
}

export function validarArchivoC(nombre, tamano) {
  if (!/\.[ch]$/i.test(nombre)) {
    return { ok: false, motivo: `"${nombre}" no es un archivo .c o .h` };
  }
  if (tamano > TAMANO_MAXIMO) {
    return { ok: false, motivo: `"${nombre}" es demasiado grande (máximo 200 KB)` };
  }
  return { ok: true };
}
