// Resaltado sencillo de ensamblador. El inicio de comentario depende de la arquitectura:
// RISC-V y MIPS usan "#"; ARM usa "@" o "//" ("#" en ARM marca un inmediato, p. ej. #5).
const COMENTARIO = {
  riscv: /^(.*?)(\s*#.*)?$/,
  mips: /^(.*?)(\s*#.*)?$/,
  arm: /^(.*?)(\s*(?:@|\/\/).*)?$/,
};

export function escapar(s) {
  return s.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
}

export function resaltarAsm(texto, destino) {
  const patron = COMENTARIO[destino] || COMENTARIO.riscv;
  return texto.split("\n").map((linea) => {
    const m = linea.match(patron);
    let cod = escapar(m[1]);
    const com = m[2] ? `<span class="asm-coment">${escapar(m[2])}</span>` : "";
    cod = cod
      .replace(/^(\s*)([\w.$]+:)/, '$1<span class="asm-etiqueta">$2</span>')
      .replace(/^(\s*)(\.\w+)/, '$1<span class="asm-directiva">$2</span>')
      .replace(/(\$[a-z0-9]+|\b(?:x[0-9]{1,2}|[astr][0-9]{1,2}|sp|fp|ra|lr|pc|zero|gp|tp)\b)/g, '<span class="asm-registro">$1</span>')
      .replace(/(#-?(?:0x[0-9a-fA-F]+|\d+)\b|(?<![\w#])-?\b(?:0x[0-9a-fA-F]+|\d+)\b)(?![^<]*>)/g, '<span class="asm-numero">$1</span>');
    return cod + com;
  }).join("\n");
}

// Resaltado sencillo de VHDL para la vista previa.
const CLAVES_VHDL = new Set(("library use entity architecture is of begin end port map signal constant type subtype " +
  "array range downto to in out inout process if then else elsif case when others for loop while generate component " +
  "function procedure return variable package body wait until and or not xor nor nand rising_edge falling_edge " +
  "integer natural std_logic std_logic_vector unsigned signed boolean report severity assert null after all").split(" "));

export function resaltarVhdl(texto) {
  return texto.split("\n").map((linea) => {
    const i = linea.indexOf("--");
    const codigo = i >= 0 ? linea.slice(0, i) : linea;
    const comentario = i >= 0 ? `<span class="vhd-coment">${escapar(linea.slice(i))}</span>` : "";
    const cod = escapar(codigo)
      .replace(/\b[xXbBoO]?&quot;[^&]*?&quot;|'[01XZUL-]'|\b\d+\b/g, (v) => `<span class="vhd-valor">${v}</span>`)
      .replace(/\b[a-zA-Z_]\w*\b(?![^<]*>)/g, (w) => (CLAVES_VHDL.has(w.toLowerCase()) ? `<span class="vhd-clave">${w}</span>` : w));
    return cod + comentario;
  }).join("\n");
}
