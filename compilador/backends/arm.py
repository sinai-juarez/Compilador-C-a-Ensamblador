"""
FASE 5b: TAC -> ensamblador ARM (ARMv7-A, 32 bits, sintaxis GNU).

Registros usados:
  fp (r11)   puntero de marco
  r0         resultado          r1, r2   operandos
  ip (r12)   auxiliar (direcciones de globales, desplazamientos grandes)
  r0..r3     argumentos;  r0 también es el valor de retorno
  lr         dirección de retorno

La división (/ y %) se hace con una rutina por software (__division),
porque varios núcleos ARMv7 (p. ej. Cortex-A9, el de CPUlator) no tienen sdiv.

Para que el código también corra en el procesador segmentado en VHDL:
  - no se usa push/pop (varios registros por instrucción): el marco se arma
    con sub/str/ldr y se regresa con 'bx lr';
  - toda instrucción lee como máximo dos registros (los desplazamientos grandes
    se calculan primero en ip).
"""
from compilador.backends.base import Backend

OPS = {"+": "add", "-": "sub", "*": "mul", "&": "and", "|": "orr", "^": "eor",
       "<<": "lsl", ">>": "asr"}
CONDICION = {"==": "eq", "!=": "ne", "<": "lt", ">": "gt", "<=": "le", ">=": "ge"}


def inmediato_arm(v):
    """¿v se puede codificar como inmediato ARM (8 bits rotados un número par)?"""
    v &= 0xFFFFFFFF
    for rot in range(0, 32, 2):
        x = ((v << rot) | (v >> (32 - rot))) & 0xFFFFFFFF if rot else v
        if x <= 0xFF:
            return True
    return False


class Arm(Backend):
    nombre = "ARM"
    comentario = "@"
    REG_ARGS = ["r0", "r1", "r2", "r3"]
    REG_RET = "r0"
    R0, R1, R2 = "r0", "r1", "r2"
    RESERVADO = 0        # fp y lr quedan por encima de fp (push {fp, lr})
    ALIN_PILA = 8

    def encabezado(self):
        self.coment("Generado por el compilador C -> ARM (ARMv7-A)")
        self.coment("Al terminar main se llama a exit(r0) de Linux (svc #0, r7 = 1)")
        self.emitir(".syntax unified")
        self.emitir(".arch armv7-a")
        self.emitir(".arm")
        self.emitir()

    def seccion_texto(self):
        self.emitir(".text")
        self.emitir(".global _start")
        self.etiqueta("_start")
        self.emitir("bl main")
        self.emitir("mov r7, #1            @ exit(r0)")
        self.emitir("svc #0")
        self.etiqueta("_fin_programa")
        self.emitir("b _fin_programa")

    # ----- marco -----
    def prologo(self, tam):
        # equivale a: push {fp, lr} ; mov fp, sp
        self.emitir("sub sp, sp, #8")
        self.emitir("str lr, [sp, #4]")
        self.emitir("str fp, [sp]")
        self.emitir("mov fp, sp")
        if tam:
            if inmediato_arm(tam):
                self.emitir(f"sub sp, sp, #{tam}")
            else:
                self.emitir(f"ldr ip, ={tam}")
                self.emitir("sub sp, sp, ip")

    def epilogo(self):
        # equivale a: mov sp, fp ; pop {fp, pc}
        self.emitir("mov sp, fp")
        self.emitir("ldr lr, [sp, #4]")
        self.emitir("ldr fp, [sp]")
        self.emitir("add sp, sp, #8")
        self.emitir("bx lr")

    def fin_de_funcion(self):
        self.emitir(".ltorg                 @ constantes de 'ldr rX, =valor'")

    def mem_pila(self, instr, reg, off, limite):
        if off <= limite:
            self.emitir(f"{instr} {reg}, [fp, #-{off}]")
        else:
            self.emitir(f"ldr ip, ={off}")
            self.emitir("sub ip, fp, ip")
            self.emitir(f"{instr} {reg}, [ip]")

    # ----- operandos -----
    def cargar_const(self, reg, v):
        if inmediato_arm(v):
            self.emitir(f"mov {reg}, #{v & 0xFFFFFFFF}")
        elif inmediato_arm(~v):
            self.emitir(f"mvn {reg}, #{~v}")
        else:
            self.emitir(f"ldr {reg}, ={v}")

    def cargar_pila(self, reg, off, byte):
        if byte:
            self.mem_pila("ldrsb", reg, off, 255)
        else:
            self.mem_pila("ldr", reg, off, 4095)

    def guardar_pila(self, reg, off, byte):
        self.mem_pila("strb" if byte else "str", reg, off, 4095)

    def cargar_global(self, reg, nombre, byte):
        self.emitir(f"ldr ip, ={nombre}")
        self.emitir(f"{'ldrsb' if byte else 'ldr'} {reg}, [ip]")

    def guardar_global(self, reg, nombre, byte):
        self.emitir(f"ldr ip, ={nombre}")
        self.emitir(f"{'strb' if byte else 'str'} {reg}, [ip]")

    def dir_pila(self, reg, off):
        if inmediato_arm(off):
            self.emitir(f"sub {reg}, fp, #{off}")
        else:
            self.emitir(f"ldr ip, ={off}")
            self.emitir(f"sub {reg}, fp, ip")

    def dir_global(self, reg, nombre):
        self.emitir(f"ldr {reg}, ={nombre}")

    def leer_mem(self, rd, rdir, tam):
        self.emitir(f"{'ldrsb' if tam == 1 else 'ldr'} {rd}, [{rdir}]")

    def escribir_mem(self, rs, rdir, tam):
        self.emitir(f"{'strb' if tam == 1 else 'str'} {rs}, [{rdir}]")

    # ----- operaciones -----
    def op_binaria(self, o, rd, ra, rb):
        if o in OPS:
            self.emitir(f"{OPS[o]} {rd}, {ra}, {rb}")
        elif o in ("/", "%"):
            # __division: r0 = r0 / r1, r1 = r0 % r1
            self.emitir(f"mov r0, {ra}")
            self.emitir(f"mov r1, {rb}")
            self.emitir("bl __division")
            if o == "%":
                self.emitir(f"mov {rd}, r1")
            elif rd != "r0":
                self.emitir(f"mov {rd}, r0")
        elif o in CONDICION:
            self.emitir(f"cmp {ra}, {rb}")
            self.comparacion(o, rd)
        else:
            raise AssertionError(o)

    def comparacion(self, o, rd):
        self.emitir(f"mov {rd}, #0")
        self.emitir(f"mov{CONDICION[o]} {rd}, #1")

    def op_inmediato(self, o, rd, ra, v):
        if o in ("+", "-", "&", "|", "^") and inmediato_arm(v):
            self.emitir(f"{OPS[o]} {rd}, {ra}, #{v & 0xFFFFFFFF}")
        elif o in ("+", "-") and inmediato_arm(-v):
            self.emitir(f"{OPS['-' if o == '+' else '+']} {rd}, {ra}, #{-v}")
        elif o in ("<<", ">>") and 0 <= v <= 31:
            self.emitir(f"{OPS[o]} {rd}, {ra}, #{v}")
        elif o in CONDICION and inmediato_arm(v) and v >= 0:
            self.emitir(f"cmp {ra}, #{v}")
            self.comparacion(o, rd)
        else:
            return False
        return True

    def op_unaria(self, o, rd, ra):
        if o == "neg":
            self.emitir(f"rsb {rd}, {ra}, #0")
        elif o == "not":
            self.emitir(f"cmp {ra}, #0")
            self.emitir(f"moveq {rd}, #1")
            self.emitir(f"movne {rd}, #0")
        elif o == "bnot":
            self.emitir(f"mvn {rd}, {ra}")
        elif o == "achar":
            self.emitir(f"sxtb {rd}, {ra}")

    # ----- control -----
    def saltar(self, etiqueta):
        self.emitir(f"b {etiqueta}")

    def saltar_si(self, reg, si_distinto, etiqueta):
        self.emitir(f"cmp {reg}, #0")
        self.emitir(f"{'bne' if si_distinto else 'beq'} {etiqueta}")

    def llamar(self, nombre):
        self.emitir(f"bl {nombre}")

    # ----- rutina de división -----
    def rutinas_auxiliares(self):
        if not self.usa_division:
            return
        rutina = """
    @ ---------- rutina auxiliar: división entera con signo ----------
    @ Entrada: r0 = dividendo, r1 = divisor
    @ Salida:  r0 = cociente (trunca hacia cero), r1 = residuo (signo del dividendo)
__division:
    sub sp, sp, #8
    str r4, [sp, #4]        @ se preservan r4 y r5
    str r5, [sp]
    eor r4, r0, r1          @ bit 31 de r4 = signo del cociente
    mov r5, r0              @ signo del residuo = signo del dividendo
    cmp r0, #0
    rsblt r0, r0, #0        @ r0 = |r0|
    cmp r1, #0
    rsblt r1, r1, #0        @ r1 = |r1|
    mov r2, #0              @ cociente
    mov r3, #0              @ residuo parcial
    mov ip, #32             @ 32 iteraciones (división por restas sucesivas)
__division_ciclo:
    lsls r0, r0, #1         @ siguiente bit del dividendo -> acarreo
    adc r3, r3, r3          @ residuo = residuo*2 + bit
    lsl r2, r2, #1
    cmp r3, r1
    subhs r3, r3, r1        @ si residuo >= divisor: restar
    orrhs r2, r2, #1        @ y poner un 1 en el cociente
    subs ip, ip, #1
    bne __division_ciclo
    cmp r4, #0
    rsblt r2, r2, #0        @ aplicar signo al cociente
    cmp r5, #0
    rsblt r3, r3, #0        @ aplicar signo al residuo
    mov r0, r2
    mov r1, r3
    ldr r4, [sp, #4]
    ldr r5, [sp]
    add sp, sp, #8
    bx lr"""
        self.salida.extend(rutina.split("\n"))


def generar(tac) -> str:
    return Arm(tac).generar()
