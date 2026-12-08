"""
Base común de los ensambladores (texto ensamblador -> código máquina).

Funciona en dos pasadas:
  1ª pasada: recorre el programa, asigna una dirección a cada etiqueta y
             calcula cuántas palabras ocupa cada instrucción (las
             pseudo-instrucciones pueden ocupar 1 o 2).
  2ª pasada: codifica cada instrucción en palabras de 32 bits, ya con
             todas las etiquetas conocidas.

Resultado: una Imagen con la memoria de instrucciones (lista de palabras),
la memoria de datos (bytes) y un listado dirección / código / fuente.
"""
import re
from dataclasses import dataclass, field

from compilador.errores import ErrorCompilacion


@dataclass
class LineaListado:
    direccion: int
    palabras: list          # palabras de 32 bits generadas
    fuente: str             # instrucción original
    linea: int


@dataclass
class Imagen:
    arquitectura: str
    texto: list             # palabras de 32 bits (memoria de instrucciones)
    datos: bytearray        # bytes de la sección .data
    base_texto: int
    base_datos: int
    simbolos: dict
    listado: list = field(default_factory=list)
    entrada: int = 0        # dirección de _start

    def listado_texto(self) -> str:
        filas = []
        for l in self.listado:
            for k, p in enumerate(l.palabras):
                fuente = l.fuente if k == 0 else ""
                filas.append(f"0x{l.direccion + 4 * k:08x}  {p:08x}  {fuente}")
        return "\n".join(filas)


class Ensamblador:
    arquitectura = ""
    comentarios = ("#",)
    BASE_TEXTO = 0x00000000
    BASE_DATOS = 0x10010000

    def __init__(self):
        self.simbolos = {}

    # ---------- utilidades ----------
    def error(self, msg, linea=0):
        raise ErrorCompilacion("Ensamblador", msg, linea, 0)

    def quitar_comentario(self, ln):
        en_cadena = False
        for k, c in enumerate(ln):
            if c == '"':
                en_cadena = not en_cadena
            elif not en_cadena and c in self.comentarios:
                return ln[:k]
        return ln

    @staticmethod
    def separar_operandos(s):
        ops, prof, act, en_cadena = [], 0, "", False
        for c in s:
            if c == '"':
                en_cadena = not en_cadena
            if not en_cadena:
                if c in "[{(":
                    prof += 1
                elif c in "]})":
                    prof -= 1
                if c == "," and prof == 0:
                    ops.append(act.strip())
                    act = ""
                    continue
            act += c
        if act.strip():
            ops.append(act.strip())
        return ops

    def valor(self, texto, linea):
        """Número o etiqueta (con +/- desplazamiento opcional)."""
        t = texto.strip()
        try:
            return int(t, 0)
        except ValueError:
            pass
        m = re.match(r"^([A-Za-z_.$][\w.$]*)\s*([+-]\s*\d+)?$", t)
        if m and m.group(1) in self.simbolos:
            return self.simbolos[m.group(1)] + (int(m.group(2).replace(" ", "")) if m.group(2) else 0)
        if m:
            self.error(f"etiqueta no definida '{m.group(1)}'", linea)
        self.error(f"valor inválido '{texto}'", linea)

    # ---------- ensamblado ----------
    def ensamblar(self, asm: str) -> Imagen:
        seccion = "text"
        dir_texto = self.BASE_TEXTO
        datos = bytearray()
        instrucciones = []    # (dirección, mnemónico, operandos, fuente, línea)
        pendientes = []       # (offset en datos, tamaño, texto, línea): .word etiqueta

        for num, ln_original in enumerate(asm.split("\n"), 1):
            ln = self.quitar_comentario(ln_original).strip()
            # Etiquetas (puede haber varias en la misma línea)
            while True:
                m = re.match(r"^([A-Za-z_.$][\w.$]*):\s*(.*)$", ln)
                if not m:
                    break
                nombre = m.group(1)
                if nombre in self.simbolos:
                    self.error(f"etiqueta repetida '{nombre}'", num)
                self.simbolos[nombre] = dir_texto if seccion == "text" else self.BASE_DATOS + len(datos)
                ln = m.group(2).strip()
            if not ln:
                continue
            partes = ln.split(None, 1)
            mnem = partes[0].lower()
            resto = partes[1].strip() if len(partes) > 1 else ""

            if mnem.startswith("."):
                if mnem == ".text":
                    seccion = "text"
                elif mnem == ".data":
                    seccion = "data"
                elif seccion == "data" or mnem in (".align", ".balign"):
                    if seccion != "data":
                        continue
                    self.directiva_datos(mnem, resto, datos, pendientes, num)
                # .globl, .syntax, .arch, .ltorg, etc. no generan nada aquí
                continue

            if seccion != "text":
                self.error(f"instrucción '{mnem}' fuera de la sección .text", num)
            ops = self.separar_operandos(resto)
            n = self.tamano(mnem, ops, num)
            instrucciones.append((dir_texto, mnem, ops, ln, num))
            dir_texto += 4 * n

        for off, tam, texto, num in pendientes:
            v = self.valor(texto, num)
            datos[off:off + tam] = (v & ((1 << (8 * tam)) - 1)).to_bytes(tam, "little")

        texto = []
        listado = []
        for direccion, mnem, ops, fuente, num in instrucciones:
            palabras = self.codificar(mnem, ops, direccion, num)
            esperado = (len(texto) * 4) + self.BASE_TEXTO
            assert esperado == direccion, "tamaño de pseudo-instrucción inconsistente"
            texto.extend(p & 0xFFFFFFFF for p in palabras)
            listado.append(LineaListado(direccion, [p & 0xFFFFFFFF for p in palabras], fuente, num))

        return Imagen(self.arquitectura, texto, datos, self.BASE_TEXTO, self.BASE_DATOS,
                      dict(self.simbolos), listado, self.simbolos.get("_start", self.BASE_TEXTO))

    def directiva_datos(self, d, resto, datos, pendientes, num):
        if d in (".align", ".balign"):
            a = int(resto, 0)
            a = (1 << a) if d == ".align" else a
            while len(datos) % a:
                datos.append(0)
        elif d == ".space":
            datos.extend(bytes(int(resto, 0)))
        elif d in (".byte", ".half", ".word"):
            tam = {".byte": 1, ".half": 2, ".word": 4}[d]
            for v in self.separar_operandos(resto):
                try:
                    n = int(v, 0)
                    datos.extend((n & ((1 << (8 * tam)) - 1)).to_bytes(tam, "little"))
                except ValueError:
                    pendientes.append((len(datos), tam, v, num))
                    datos.extend(bytes(tam))
        elif d in (".ascii", ".asciz", ".asciiz", ".string"):
            m = re.match(r'^"(.*)"$', resto)
            if not m:
                self.error(f"cadena inválida en {d}", num)
            s = m.group(1).encode().decode("unicode_escape").encode("latin-1")
            datos.extend(s)
            if d != ".ascii":
                datos.append(0)
        else:
            self.error(f"directiva no soportada '{d}'", num)

    # ---------- a implementar por cada arquitectura ----------
    def tamano(self, mnem, ops, linea) -> int:
        """Número de palabras que ocupa la instrucción (1ª pasada)."""
        raise NotImplementedError

    def codificar(self, mnem, ops, direccion, linea) -> list:
        """Palabras de 32 bits de la instrucción (2ª pasada)."""
        raise NotImplementedError
