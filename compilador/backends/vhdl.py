"""
FASE 6: ensamblador -> VHDL del PROCESADOR SEGMENTADO RISC-V

El VHDL se genera SIEMPRE para un solo procesador: el RISC-V segmentado de
5 etapas del diagrama (IF/ID, ID/EX, EX/MEM, MEM/WB, Hazard detection unit con
IF.Flush, Forwarding unit, comparador '=' y sumador de saltos en ID, Imm Gen).
Por eso la ROM siempre lleva código máquina RISC-V: si el usuario eligió MIPS
o ARM, compilar() vuelve a generar el ensamblador RISC-V para el VHDL.

1. El ensamblador de la arquitectura elegida convierte el texto en código
   máquina (palabras de 32 bits) y datos iniciales.
2. Se genera el paquete `programa_pkg` con:
     - PROGRAMA: la ROM de instrucciones (cada palabra comentada con su instrucción)
     - DATOS_INICIALES: el contenido inicial de la RAM (.data)
3. Se junta con los archivos fijos del procesador (carpeta compilador/vhdl/<arquitectura>/)
   en un solo archivo .vhd en ASCII, listo para pegar y simular (Active-HDL, GHDL, ModelSim,
   Vivado, Quartus).
"""
import os
import unicodedata

from compilador.errores import ErrorCompilacion

DIR_PLANTILLAS = os.path.join(os.path.dirname(os.path.dirname(__file__)), "vhdl")

PROCESADOR = "riscv"   # el único procesador para el que se genera VHDL

# Orden de compilación de los archivos del procesador (None = programa_pkg generado)
ARCHIVOS = ["riscv_pkg.vhd", None, "alu.vhd", "banco_registros.vhd", "generador_inmediatos.vhd",
            "unidad_control.vhd", "unidad_adelantamiento.vhd", "unidad_riesgos.vhd",
            "memoria_instrucciones.vhd", "memoria_datos.vhd", "procesador_riscv.vhd",
            "tb_procesador_riscv.vhd"]
PAQUETE_BASE = "riscv_pkg"
RAM_BYTES = 1 << 16


def ensamblador_de(destino):
    if destino == "riscv":
        from compilador.ensambladores.riscv import ensamblar
        return ensamblar
    if destino == "mips":
        from compilador.ensambladores.mips import ensamblar
        return ensamblar
    if destino == "arm":
        from compilador.ensambladores.arm import ensamblar
        return ensamblar
    raise ErrorCompilacion("VHDL", f"no hay ensamblador para '{destino}'")


def hexa(v):
    return f'x"{v & 0xFFFFFFFF:08X}"'


def paquete_programa(imagen, destino) -> str:
    """Genera programa_pkg.vhd a partir de la imagen de memoria."""
    n = max(len(imagen.texto), 1)
    sp = (imagen.base_datos + RAM_BYTES) & 0xFFFFFFFF
    if len(imagen.datos) > RAM_BYTES // 2:
        raise ErrorCompilacion("VHDL", f"los datos globales ({len(imagen.datos)} bytes) no caben en la RAM de 64 KB")

    # Comentario por palabra: la instrucción fuente
    fuente = {}
    for l in imagen.listado:
        for k in range(len(l.palabras)):
            fuente[(l.direccion - imagen.base_texto) // 4 + k] = l.fuente + ("" if k == 0 else "  (cont.)")
    etiquetas = {}
    for nombre, d in imagen.simbolos.items():
        if imagen.base_texto <= d < imagen.base_texto + 4 * n and not nombre.startswith("_cerca"):
            etiquetas.setdefault((d - imagen.base_texto) // 4, []).append(nombre)

    filas_rom = []
    for k, p in enumerate(imagen.texto or [0x00000013]):
        for e in etiquetas.get(k, []):
            filas_rom.append(f"        -- {e}:")
        sep = "," if k < n - 1 else " "
        filas_rom.append(f"        {k:5d} => {hexa(p)}{sep}   -- 0x{imagen.base_texto + 4 * k:08x}: {fuente.get(k, '')}")

    # RAM: palabras con datos (desde la base de datos, que cae en el offset base & 0xFFFF)
    datos = bytes(imagen.datos) + bytes((-len(imagen.datos)) % 4)
    inicio = (imagen.base_datos & (RAM_BYTES - 1)) // 4
    nombres_datos = {}
    for nombre, d in imagen.simbolos.items():
        if imagen.base_datos <= d < imagen.base_datos + len(datos):
            nombres_datos.setdefault((d - imagen.base_datos) // 4, []).append(nombre)
    filas_ram = []
    for k in range(len(datos) // 4):
        v = int.from_bytes(datos[4 * k:4 * k + 4], "little")
        nota = f"   -- {', '.join(nombres_datos[k])}" if k in nombres_datos else ""
        if v or nota:
            filas_ram.append(f"        {inicio + k:5d} => {hexa(v)},{nota}")
    filas_ram.append("        others => (others => '0')")

    return f"""-- ============================================================
--  programa_pkg: PROGRAMA COMPILADO (generado automáticamente)
--  ROM de instrucciones: {len(imagen.texto)} palabras
--  RAM de datos: {RAM_BYTES // 1024} KB, datos iniciales: {len(imagen.datos)} bytes en 0x{imagen.base_datos:08x}
-- ============================================================
library ieee;
use ieee.std_logic_1164.all;
use work.{PAQUETE_BASE}.all;

package programa_pkg is
    constant NUM_INSTRUCCIONES : natural := {n};
    constant BASE_TEXTO        : palabra := {hexa(imagen.base_texto)};   -- dirección de la 1ª instrucción
    constant DIR_ENTRADA       : palabra := {hexa(imagen.entrada)};   -- _start
    constant SP_INICIAL        : palabra := {hexa(sp)};   -- pila: final de la RAM
    constant PALABRAS_RAM      : natural := {RAM_BYTES // 4};

    type t_rom is array (0 to NUM_INSTRUCCIONES - 1) of palabra;
    type t_ram is array (0 to PALABRAS_RAM - 1) of palabra;

    constant PROGRAMA : t_rom := (
{chr(10).join(filas_rom)}
    );

    constant DATOS_INICIALES : t_ram := (
{chr(10).join(filas_ram)}
    );
end package;
"""


def _solo_riscv(destino):
    if destino != PROCESADOR:
        raise ErrorCompilacion("VHDL", f"el VHDL solo se genera para el procesador segmentado RISC-V "
                                       f"(se recibió ensamblador '{destino}')")


# Símbolos que no se pueden quitar solo con el acento.
_ASCII = {"→": "->", "←": "<-", "≠": "/=", "≤": "<=", "≥": ">=", "·": "-", "×": "x",
          "–": "-", "—": "-", "“": '"', "”": '"', "‘": "'", "’": "'", "…": "...", "¿": "", "¡": ""}


def a_ascii(texto: str) -> str:
    """Deja el texto en ASCII puro: "operación" -> "operacion", "1ª" -> "1a", "→" -> "->".
    VHDL-93 no acepta UTF-8 ni en los comentarios, y Active-HDL, ModelSim o Quartus muestran basura o
    fallan con caracteres fuera de ASCII. Solo hay acentos en comentarios y mensajes de `report`."""
    for k, v in _ASCII.items():
        texto = texto.replace(k, v)
    texto = unicodedata.normalize("NFKD", texto)
    return "".join(c for c in texto if ord(c) < 128 or not unicodedata.combining(c)).encode("ascii", "replace").decode("ascii")


def archivos_vhdl(asm: str, destino: str = PROCESADOR) -> dict:
    """Devuelve {nombre_archivo: contenido} con todos los archivos del procesador RISC-V (en ASCII)."""
    _solo_riscv(destino)
    imagen = ensamblador_de(PROCESADOR)(asm)
    salida = {}
    for nombre in ARCHIVOS:
        if nombre is None:
            salida["programa_pkg.vhd"] = a_ascii(paquete_programa(imagen, PROCESADOR))
        else:
            with open(os.path.join(DIR_PLANTILLAS, PROCESADOR, nombre), encoding="utf-8") as f:
                salida[nombre] = a_ascii(f.read())
    return salida


def generar(asm: str, destino: str = PROCESADOR) -> str:
    """Un solo archivo .vhd completo (paquetes, procesador, programa y testbench), en ASCII,
    listo para copiar y pegar en Active-HDL, ModelSim, Quartus, Vivado o GHDL.
    `asm` debe ser ensamblador RISC-V."""
    archivos = archivos_vhdl(asm, destino)
    destino = PROCESADOR
    partes = [f"-- ############################################################\n"
              f"--  Procesador {destino.upper()} segmentado + programa compilado\n"
              f"--  Archivo generado por el compilador C -> {destino.upper()} -> VHDL\n"
              f"--  Archivo completo: paquetes, procesador, ROM con el programa y\n"
              f"--  testbench, en el orden de compilacion. Compila en VHDL-93 y VHDL-2008.\n"
              f"--\n"
              f"--  Active-HDL:\n"
              f"--    1) File > New > VHDL Source, pega todo este texto y guardalo (.vhd)\n"
              f"--    2) Compile (F11)\n"
              f"--    3) En Design Browser: clic derecho en tb_procesador_{destino} > Set as Top-Level\n"
              f"--    4) Simulation > Initialize Simulation y luego, en la consola: run -all\n"
              f"--    El resultado de main y los ciclos salen en la consola (report).\n"
              f"--\n"
              f"--  GHDL:  ghdl -a --std=08 <archivo>.vhd\n"
              f"--         ghdl -e --std=08 tb_procesador_{destino}\n"
              f"--         ghdl -r --std=08 tb_procesador_{destino}\n"
              f"-- ############################################################\n"]
    for nombre, contenido in archivos.items():
        partes.append(f"\n-- ==================== {nombre} ====================\n{contenido}")
    return "".join(partes)


def listado(asm: str, destino: str) -> str:
    return ensamblador_de(destino)(asm).listado_texto()
