"""
FASE 5a: TAC -> ensamblador RISC-V (RV32IM). Se puede probar en RARS.

Registros usados:
  s0       puntero de marco (fp)
  t0       resultado         t1, t2   operandos
  t6       auxiliar (direcciones de globales, desplazamientos grandes)
  a0..a7   argumentos;  a0 también es el valor de retorno
  ra       dirección de retorno
"""
from compilador.backends.base import Backend

OPS = {"+": "add", "-": "sub", "*": "mul", "/": "div", "%": "rem",
       "&": "and", "|": "or", "^": "xor", "<<": "sll", ">>": "sra"}
OPS_INM = {"+": "addi", "&": "andi", "|": "ori", "^": "xori", "<": "slti"}


def cabe12(v):
    return -2048 <= v <= 2047


class RiscV(Backend):
    nombre = "RISC-V"
    comentario = "#"
    REG_ARGS = ["a0", "a1", "a2", "a3", "a4", "a5", "a6", "a7"]
    REG_RET = "a0"
    R0, R1, R2 = "t0", "t1", "t2"
    RESERVADO = 8        # ra y s0 anterior
    ALIN_PILA = 16

    def encabezado(self):
        self.coment("Generado por el compilador C -> RISC-V (RV32IM)")
        self.coment("Se puede ejecutar en RARS: el resultado de main queda en a0 y es el código de salida")
        self.emitir()

    def seccion_texto(self):
        self.emitir(".text")
        self.emitir(".globl _start")
        self.etiqueta("_start")
        self.emitir("call main")
        self.emitir("li a7, 93            # exit(a0)")
        self.emitir("ecall")

    # ----- marco -----
    def prologo(self, tam):
        self.emitir("addi sp, sp, -8")
        self.emitir("sw ra, 4(sp)")
        self.emitir("sw s0, 0(sp)")
        self.emitir("addi s0, sp, 8")
        if tam:
            self.sumar_sp(-tam)

    def epilogo(self):
        self.emitir("addi sp, s0, -8")
        self.emitir("lw ra, 4(sp)")
        self.emitir("lw s0, 0(sp)")
        self.emitir("addi sp, sp, 8")
        self.emitir("ret")

    def sumar_sp(self, v):
        if cabe12(v):
            self.emitir(f"addi sp, sp, {v}")
        else:
            self.emitir(f"li t6, {v}")
            self.emitir("add sp, sp, t6")

    def mem_pila(self, instr, reg, off):
        if cabe12(-off):
            self.emitir(f"{instr} {reg}, {-off}(s0)")
        else:
            self.emitir(f"li t6, {-off}")
            self.emitir("add t6, t6, s0")
            self.emitir(f"{instr} {reg}, 0(t6)")

    # ----- operandos -----
    def cargar_const(self, reg, v):
        self.emitir(f"li {reg}, {v}")

    def cargar_pila(self, reg, off, byte):
        self.mem_pila("lb" if byte else "lw", reg, off)

    def guardar_pila(self, reg, off, byte):
        self.mem_pila("sb" if byte else "sw", reg, off)

    def cargar_global(self, reg, nombre, byte):
        self.emitir(f"la t6, {nombre}")
        self.emitir(f"{'lb' if byte else 'lw'} {reg}, 0(t6)")

    def guardar_global(self, reg, nombre, byte):
        self.emitir(f"la t6, {nombre}")
        self.emitir(f"{'sb' if byte else 'sw'} {reg}, 0(t6)")

    def dir_pila(self, reg, off):
        if cabe12(-off):
            self.emitir(f"addi {reg}, s0, {-off}")
        else:
            self.emitir(f"li {reg}, {-off}")
            self.emitir(f"add {reg}, {reg}, s0")

    def dir_global(self, reg, nombre):
        self.emitir(f"la {reg}, {nombre}")

    def leer_mem(self, rd, rdir, tam):
        self.emitir(f"{'lb' if tam == 1 else 'lw'} {rd}, 0({rdir})")

    def escribir_mem(self, rs, rdir, tam):
        self.emitir(f"{'sb' if tam == 1 else 'sw'} {rs}, 0({rdir})")

    # ----- operaciones -----
    def op_binaria(self, o, rd, ra, rb):
        if o in OPS:
            self.emitir(f"{OPS[o]} {rd}, {ra}, {rb}")
        elif o == "==":
            self.emitir(f"sub {rd}, {ra}, {rb}")
            self.emitir(f"seqz {rd}, {rd}")
        elif o == "!=":
            self.emitir(f"sub {rd}, {ra}, {rb}")
            self.emitir(f"snez {rd}, {rd}")
        elif o == "<":
            self.emitir(f"slt {rd}, {ra}, {rb}")
        elif o == ">":
            self.emitir(f"slt {rd}, {rb}, {ra}")
        elif o == "<=":
            self.emitir(f"slt {rd}, {rb}, {ra}")
            self.emitir(f"xori {rd}, {rd}, 1")
        elif o == ">=":
            self.emitir(f"slt {rd}, {ra}, {rb}")
            self.emitir(f"xori {rd}, {rd}, 1")
        else:
            raise AssertionError(o)

    def op_inmediato(self, o, rd, ra, v):
        if o == "-" and cabe12(-v):
            self.emitir(f"addi {rd}, {ra}, {-v}")
            return True
        if o in OPS_INM and cabe12(v):
            self.emitir(f"{OPS_INM[o]} {rd}, {ra}, {v}")
            return True
        if o in ("<<", ">>") and 0 <= v <= 31:
            self.emitir(f"{'slli' if o == '<<' else 'srai'} {rd}, {ra}, {v}")
            return True
        return False

    def op_unaria(self, o, rd, ra):
        if o == "neg":
            self.emitir(f"neg {rd}, {ra}")
        elif o == "not":
            self.emitir(f"seqz {rd}, {ra}")
        elif o == "bnot":
            self.emitir(f"not {rd}, {ra}")
        elif o == "achar":   # extender el signo del byte bajo
            self.emitir(f"slli {rd}, {ra}, 24")
            self.emitir(f"srai {rd}, {rd}, 24")

    # ----- control -----
    def saltar(self, etiqueta):
        self.emitir(f"j {etiqueta}")

    def saltar_si(self, reg, si_distinto, etiqueta):
        self.emitir(f"{'bnez' if si_distinto else 'beqz'} {reg}, {etiqueta}")

    def llamar(self, nombre):
        self.emitir(f"call {nombre}")


def relajar_saltos(asm: str) -> str:
    """
    beqz/bnez solo alcanzan ±4 KiB. Si una etiqueta queda más lejos se invierte
    la condición y se salta con 'j' (alcance ±1 MiB):
        beqz t0, LEJOS   ->   bnez t0, _cerca_N
                              j LEJOS
                          _cerca_N:
    """
    lineas = asm.split("\n")
    pos, dir_etq = [], {}
    d = 0
    for ln in lineas:
        pos.append(d)
        t = ln.strip()
        if not t or t.startswith("#"):
            continue
        if t.endswith(":") and not ln.startswith(" "):
            dir_etq[t[:-1]] = d
        elif ln.startswith("    ") and not t.startswith("."):
            d += 8 if t.split()[0] in ("li", "la", "call") else 4   # pseudo-instrucciones: hasta 2
    salida, n = [], 0
    for k, ln in enumerate(lineas):
        partes = ln.split()
        if len(partes) == 3 and partes[0] in ("beqz", "bnez") and partes[2] in dir_etq:
            if abs(dir_etq[partes[2]] - pos[k]) > 3500:
                n += 1
                inv = "bnez" if partes[0] == "beqz" else "beqz"
                salida += [f"    {inv} {partes[1]} _cerca_{n}", f"    j {partes[2]}", f"_cerca_{n}:"]
                continue
        salida.append(ln)
    return "\n".join(salida)


def generar(tac) -> str:
    return relajar_saltos(RiscV(tac).generar())
