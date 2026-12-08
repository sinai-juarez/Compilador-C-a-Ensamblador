"""
FASE 5c: TAC -> ensamblador MIPS (MIPS32). Se puede probar en MARS.

Registros usados:
  $fp        puntero de marco
  $t0        resultado         $t1, $t2  operandos
  $t9        auxiliar (direcciones de globales, desplazamientos grandes)
  $a0..$a3   argumentos;  $v0 valor de retorno
  $ra        dirección de retorno

Nota: no se usan ranuras de retardo (delay slots). En MARS vienen
desactivadas por defecto; el ensamblador GNU las rellena solo (.set reorder).
"""
from compilador.backends.base import Backend

OPS = {"+": "addu", "-": "subu", "*": "mul", "&": "and", "|": "or", "^": "xor",
       "<<": "sllv", ">>": "srav", "<": "slt"}


def cabe16(v):
    return -32768 <= v <= 32767


class Mips(Backend):
    nombre = "MIPS"
    comentario = "#"
    REG_ARGS = ["$a0", "$a1", "$a2", "$a3"]
    REG_RET = "$v0"
    R0, R1, R2 = "$t0", "$t1", "$t2"
    RESERVADO = 8        # $ra y $fp anterior
    ALIN_PILA = 8

    def encabezado(self):
        self.coment("Generado por el compilador C -> MIPS (MIPS32)")
        self.coment("Se puede ejecutar en MARS: el resultado de main es el código de salida")
        self.emitir()

    def seccion_texto(self):
        self.emitir(".text")
        self.emitir(".globl _start")
        self.etiqueta("_start")
        self.emitir("jal main")
        self.emitir("move $a0, $v0")
        self.emitir("li $v0, 17            # exit2 (MARS): termina con código $a0")
        self.emitir("syscall")

    # ----- marco -----
    def prologo(self, tam):
        self.emitir("addiu $sp, $sp, -8")
        self.emitir("sw $ra, 4($sp)")
        self.emitir("sw $fp, 0($sp)")
        self.emitir("addiu $fp, $sp, 8")
        if tam:
            if cabe16(-tam):
                self.emitir(f"addiu $sp, $sp, {-tam}")
            else:
                self.emitir(f"li $t9, {tam}")
                self.emitir("subu $sp, $sp, $t9")

    def epilogo(self):
        self.emitir("addiu $sp, $fp, -8")
        self.emitir("lw $ra, 4($sp)")
        self.emitir("lw $fp, 0($sp)")
        self.emitir("addiu $sp, $sp, 8")
        self.emitir("jr $ra")

    def mem_pila(self, instr, reg, off):
        if cabe16(-off):
            self.emitir(f"{instr} {reg}, {-off}($fp)")
        else:
            self.emitir(f"li $t9, {-off}")
            self.emitir("addu $t9, $t9, $fp")
            self.emitir(f"{instr} {reg}, 0($t9)")

    # ----- operandos -----
    def cargar_const(self, reg, v):
        self.emitir(f"li {reg}, {v}")

    def cargar_pila(self, reg, off, byte):
        self.mem_pila("lb" if byte else "lw", reg, off)

    def guardar_pila(self, reg, off, byte):
        self.mem_pila("sb" if byte else "sw", reg, off)

    def cargar_global(self, reg, nombre, byte):
        self.emitir(f"la $t9, {nombre}")
        self.emitir(f"{'lb' if byte else 'lw'} {reg}, 0($t9)")

    def guardar_global(self, reg, nombre, byte):
        self.emitir(f"la $t9, {nombre}")
        self.emitir(f"{'sb' if byte else 'sw'} {reg}, 0($t9)")

    def dir_pila(self, reg, off):
        if cabe16(-off):
            self.emitir(f"addiu {reg}, $fp, {-off}")
        else:
            self.emitir(f"li {reg}, {-off}")
            self.emitir(f"addu {reg}, {reg}, $fp")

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
        elif o in ("/", "%"):
            self.emitir(f"div {ra}, {rb}")                  # LO = cociente, HI = residuo
            self.emitir(f"{'mflo' if o == '/' else 'mfhi'} {rd}")
        elif o == "==":
            self.emitir(f"subu {rd}, {ra}, {rb}")
            self.emitir(f"sltiu {rd}, {rd}, 1")
        elif o == "!=":
            self.emitir(f"subu {rd}, {ra}, {rb}")
            self.emitir(f"sltu {rd}, $zero, {rd}")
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
        if o == "+" and cabe16(v):
            self.emitir(f"addiu {rd}, {ra}, {v}")
        elif o == "-" and cabe16(-v):
            self.emitir(f"addiu {rd}, {ra}, {-v}")
        elif o in ("&", "|", "^") and 0 <= v <= 0xFFFF:
            self.emitir(f"{ {'&': 'andi', '|': 'ori', '^': 'xori'}[o] } {rd}, {ra}, {v}")
        elif o in ("<<", ">>") and 0 <= v <= 31:
            self.emitir(f"{'sll' if o == '<<' else 'sra'} {rd}, {ra}, {v}")
        elif o == "<" and cabe16(v):
            self.emitir(f"slti {rd}, {ra}, {v}")
        else:
            return False
        return True

    def op_unaria(self, o, rd, ra):
        if o == "neg":
            self.emitir(f"subu {rd}, $zero, {ra}")
        elif o == "not":
            self.emitir(f"sltiu {rd}, {ra}, 1")
        elif o == "bnot":
            self.emitir(f"nor {rd}, {ra}, $zero")
        elif o == "achar":
            self.emitir(f"sll {rd}, {ra}, 24")
            self.emitir(f"sra {rd}, {rd}, 24")

    # ----- control -----
    def saltar(self, etiqueta):
        self.emitir(f"j {etiqueta}")

    def saltar_si(self, reg, si_distinto, etiqueta):
        self.emitir(f"{'bne' if si_distinto else 'beq'} {reg}, $zero, {etiqueta}")

    def llamar(self, nombre):
        self.emitir(f"jal {nombre}")


def generar(tac) -> str:
    return Mips(tac).generar()
