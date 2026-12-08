"""
Simulador mínimo de ensamblador para pruebas (RISC-V, MIPS y ARM).

Solo implementa las instrucciones y directivas que genera nuestro compilador.
Sirve para comprobar automáticamente el ensamblador generado sin depender
de RARS, MARS o un emulador de ARM. Devuelve el código de salida del programa.
"""
import re
import struct

MEM_TAM = 1 << 24
BASE_DATOS = 0x00100000
TOPE_PILA = 0x00F00000
BASE_TEXTO = 0x00010000


def w(x):
    x &= 0xFFFFFFFF
    return x - 0x100000000 if x >= 0x80000000 else x


def u(x):
    return x & 0xFFFFFFFF


class ErrorSim(Exception):
    pass


def div_c(a, b):
    if b == 0:
        raise ErrorSim("división entre cero")
    q = abs(a) // abs(b)
    q = q if (a >= 0) == (b >= 0) else -q
    return w(q), w(a - q * b)


class Simulador:
    comentario = "#"

    def __init__(self, asm: str, max_pasos=30_000_000):
        self.mem = bytearray(MEM_TAM)
        self.regs = {}
        self.instrs = []        # (mnemónico, [operandos], línea)
        self.etiquetas = {}     # nombre -> dirección (datos) o índice (texto)
        self.max_pasos = max_pasos
        self.ensamblar(asm)

    # ---------- memoria ----------
    def leer(self, d, tam, con_signo=True):
        if not (0 < d <= MEM_TAM - tam):
            raise ErrorSim(f"lectura inválida en 0x{u(d):x}")
        if tam == 1:
            b = self.mem[d]
            return b - 256 if con_signo and b >= 128 else b
        return struct.unpack_from("<i", self.mem, d)[0]

    def escribir(self, d, tam, v):
        if not (0 < d <= MEM_TAM - tam):
            raise ErrorSim(f"escritura inválida en 0x{u(d):x}")
        if tam == 1:
            self.mem[d] = v & 0xFF
        else:
            struct.pack_into("<I", self.mem, d, u(v))

    # ---------- ensamblado ----------
    def quitar_comentario(self, ln):
        k = ln.find(self.comentario)
        return ln[:k] if k >= 0 else ln

    def ensamblar(self, asm):
        seccion = "text"
        dir_datos = BASE_DATOS
        pendientes = []   # (dirección, etiqueta) para .word etiqueta
        for ln in asm.split("\n"):
            ln = self.quitar_comentario(ln).strip()
            if not ln:
                continue
            m = re.match(r"^([A-Za-z_.$][\w.$]*):\s*(.*)$", ln)
            if m:
                nombre, ln = m.group(1), m.group(2).strip()
                self.etiquetas[nombre] = dir_datos if seccion == "data" else BASE_TEXTO + 4 * len(self.instrs)
                if not ln:
                    continue
            partes = ln.split(None, 1)
            mnem = partes[0].lower()
            resto = partes[1] if len(partes) > 1 else ""
            if mnem.startswith("."):
                if mnem == ".data":
                    seccion = "data"
                elif mnem == ".text":
                    seccion = "text"
                elif mnem == ".align":
                    a = 1 << int(resto)
                    dir_datos = (dir_datos + a - 1) // a * a
                elif mnem == ".space":
                    dir_datos += int(resto)
                elif mnem == ".byte":
                    for v in resto.split(","):
                        self.escribir(dir_datos, 1, int(v.strip(), 0))
                        dir_datos += 1
                elif mnem == ".word":
                    for v in resto.split(","):
                        v = v.strip()
                        if re.match(r"^-?\d", v):
                            self.escribir(dir_datos, 4, int(v, 0))
                        else:
                            pendientes.append((dir_datos, v))
                        dir_datos += 4
                continue
            ops = self.separar_operandos(resto)
            self.instrs.append((mnem, ops, ln))
        for d, etq in pendientes:
            self.escribir(d, 4, self.etiquetas[etq])

    @staticmethod
    def separar_operandos(s):
        ops, prof, act = [], 0, ""
        for c in s:
            if c in "[{":
                prof += 1
            elif c in "]}":
                prof -= 1
            if c == "," and prof == 0:
                ops.append(act.strip())
                act = ""
            else:
                act += c
        if act.strip():
            ops.append(act.strip())
        return ops

    def indice(self, etiqueta):
        if etiqueta not in self.etiquetas:
            raise ErrorSim(f"etiqueta desconocida '{etiqueta}'")
        return (self.etiquetas[etiqueta] - BASE_TEXTO) // 4

    # ---------- ejecución ----------
    def ejecutar(self):
        self.pc = self.indice("_start")
        self.iniciar_registros()
        pasos = 0
        while True:
            pasos += 1
            if pasos > self.max_pasos:
                raise ErrorSim("demasiados pasos (¿ciclo infinito?)")
            if not (0 <= self.pc < len(self.instrs)):
                raise ErrorSim(f"pc fuera del programa: {self.pc}")
            mnem, ops, ln = self.instrs[self.pc]
            self.pc += 1
            r = self.paso(mnem, ops)
            if r is not None:
                return r


# ====================================================================
class SimRiscV(Simulador):
    comentario = "#"
    ALIAS = {"zero": "x0", "ra": "x1", "sp": "x2", "s0": "x8", "fp": "x8"}

    def iniciar_registros(self):
        self.regs = {"x0": 0}
        self.regs["x2"] = TOPE_PILA

    def reg(self, n):
        n = self.ALIAS.get(n, n)
        return n

    def g(self, n):
        n = self.reg(n)
        if n == "x0":
            return 0
        return self.regs.get(n, 0)

    def s(self, n, v):
        n = self.reg(n)
        if n != "x0":
            self.regs[n] = w(v)

    def memop(self, op):
        m = re.match(r"^(-?\d+)\((\w+)\)$", op)
        return w(self.g(m.group(2)) + int(m.group(1)))

    def paso(self, m, o):
        g, s = self.g, self.s
        alu = {"add": lambda a, b: a + b, "sub": lambda a, b: a - b, "mul": lambda a, b: a * b,
               "and": lambda a, b: a & b, "or": lambda a, b: a | b, "xor": lambda a, b: a ^ b,
               "sll": lambda a, b: a << (b & 31), "sra": lambda a, b: a >> (b & 31),
               "slt": lambda a, b: int(a < b), "div": lambda a, b: div_c(a, b)[0],
               "rem": lambda a, b: div_c(a, b)[1]}
        if m in alu:
            s(o[0], alu[m](g(o[1]), g(o[2])))
        elif m in ("addi", "andi", "ori", "xori", "slti", "slli", "srai"):
            base = {"addi": "add", "andi": "and", "ori": "or", "xori": "xor", "slti": "slt",
                    "slli": "sll", "srai": "sra"}[m]
            s(o[0], alu[base](g(o[1]), int(o[2])))
        elif m == "li":
            s(o[0], int(o[1]))
        elif m == "la":
            s(o[0], self.etiquetas[o[1]])
        elif m == "mv":
            s(o[0], g(o[1]))
        elif m == "neg":
            s(o[0], -g(o[1]))
        elif m == "not":
            s(o[0], ~g(o[1]))
        elif m == "seqz":
            s(o[0], int(g(o[1]) == 0))
        elif m == "snez":
            s(o[0], int(g(o[1]) != 0))
        elif m == "lw":
            s(o[0], self.leer(self.memop(o[1]), 4))
        elif m == "lb":
            s(o[0], self.leer(self.memop(o[1]), 1))
        elif m == "sw":
            self.escribir(self.memop(o[1]), 4, g(o[0]))
        elif m == "sb":
            self.escribir(self.memop(o[1]), 1, g(o[0]))
        elif m == "j":
            self.pc = self.indice(o[0])
        elif m == "beqz":
            if g(o[0]) == 0:
                self.pc = self.indice(o[1])
        elif m == "bnez":
            if g(o[0]) != 0:
                self.pc = self.indice(o[1])
        elif m == "call":
            s("ra", BASE_TEXTO + 4 * self.pc)
            self.pc = self.indice(o[0])
        elif m == "ret":
            self.pc = (g("ra") - BASE_TEXTO) // 4
        elif m == "ecall":
            if g("a7") == 93:
                return g("a0")
            raise ErrorSim(f"ecall no soportada a7={g('a7')}")
        else:
            raise ErrorSim(f"instrucción RISC-V no soportada: {m}")


# ====================================================================
class SimMips(Simulador):
    comentario = "#"

    def iniciar_registros(self):
        self.regs = {"$sp": TOPE_PILA, "hi": 0, "lo": 0}

    def g(self, n):
        return 0 if n == "$zero" else self.regs.get(n, 0)

    def s(self, n, v):
        if n != "$zero":
            self.regs[n] = w(v)

    def memop(self, op):
        m = re.match(r"^(-?\d+)\((\$\w+)\)$", op)
        return w(self.g(m.group(2)) + int(m.group(1)))

    def paso(self, m, o):
        g, s = self.g, self.s
        alu = {"addu": lambda a, b: a + b, "subu": lambda a, b: a - b, "mul": lambda a, b: a * b,
               "and": lambda a, b: a & b, "or": lambda a, b: a | b, "xor": lambda a, b: a ^ b,
               "nor": lambda a, b: ~(a | b), "slt": lambda a, b: int(a < b),
               "sltu": lambda a, b: int(u(a) < u(b)),
               "sllv": lambda a, b: a << (b & 31), "srav": lambda a, b: a >> (b & 31)}
        if m in alu:
            s(o[0], alu[m](g(o[1]), g(o[2])))
        elif m in ("addiu", "slti", "sltiu"):
            a, i = g(o[1]), int(o[2])
            s(o[0], a + i if m == "addiu" else int(a < i) if m == "slti" else int(u(a) < u(i)))
        elif m in ("andi", "ori", "xori"):
            i = int(o[2]) & 0xFFFF
            a = g(o[1])
            s(o[0], a & i if m == "andi" else a | i if m == "ori" else a ^ i)
        elif m in ("sll", "sra"):
            a, i = g(o[1]), int(o[2])
            s(o[0], a << i if m == "sll" else a >> i)
        elif m == "div":
            self.regs["lo"], self.regs["hi"] = div_c(g(o[0]), g(o[1]))
        elif m == "mflo":
            s(o[0], self.regs["lo"])
        elif m == "mfhi":
            s(o[0], self.regs["hi"])
        elif m == "li":
            s(o[0], int(o[1]))
        elif m == "la":
            s(o[0], self.etiquetas[o[1]])
        elif m == "move":
            s(o[0], g(o[1]))
        elif m == "lw":
            s(o[0], self.leer(self.memop(o[1]), 4))
        elif m == "lb":
            s(o[0], self.leer(self.memop(o[1]), 1))
        elif m == "sw":
            self.escribir(self.memop(o[1]), 4, g(o[0]))
        elif m == "sb":
            self.escribir(self.memop(o[1]), 1, g(o[0]))
        elif m == "j":
            self.pc = self.indice(o[0])
        elif m in ("beq", "bne"):
            if (g(o[0]) == g(o[1])) == (m == "beq"):
                self.pc = self.indice(o[2])
        elif m == "jal":
            s("$ra", BASE_TEXTO + 4 * self.pc)
            self.pc = self.indice(o[0])
        elif m == "jr":
            self.pc = (g(o[0]) - BASE_TEXTO) // 4
        elif m == "syscall":
            if g("$v0") == 17:
                return g("$a0")
            raise ErrorSim(f"syscall no soportada $v0={g('$v0')}")
        else:
            raise ErrorSim(f"instrucción MIPS no soportada: {m}")


# ====================================================================
class SimArm(Simulador):
    comentario = "@"
    ALIAS = {"fp": "r11", "ip": "r12", "sp": "r13", "lr": "r14", "pc": "r15"}
    CONDS = ("eq", "ne", "lt", "gt", "le", "ge", "hs", "lo")

    def iniciar_registros(self):
        self.regs = {f"r{k}": 0 for k in range(16)}
        self.regs["r13"] = TOPE_PILA
        self.N = self.Z = self.C = self.V = False

    def r(self, n):
        return self.ALIAS.get(n, n)

    def g(self, n):
        return self.regs[self.r(n)]

    def s(self, n, v):
        self.regs[self.r(n)] = w(v)

    def valor(self, op):
        if op.startswith("#"):
            return w(int(op[1:], 0))
        return self.g(op)

    def cond_ok(self, c):
        N, Z, C, V = self.N, self.Z, self.C, self.V
        return {"": True, "eq": Z, "ne": not Z, "lt": N != V, "ge": N == V,
                "gt": not Z and N == V, "le": Z or N != V, "hs": C, "lo": not C}[c]

    def flags_resta(self, a, b):
        r = w(a - b)
        self.N, self.Z = r < 0, r == 0
        self.C = u(a) >= u(b)
        self.V = ((a < 0) != (b < 0)) and ((r < 0) != (a < 0))
        return r

    def dir_mem(self, op):
        m = re.match(r"^\[(\w+)(?:,\s*(#?-?\w+))?\]$", op)
        base = self.g(m.group(1))
        desp = self.valor(m.group(2)) if m.group(2) else 0
        return w(base + desp)

    def separar(self, m):
        """'movlt' -> ('mov', 'lt', False);  'subs' -> ('sub', '', True)"""
        for base in ("ldrsb", "strb", "ldr", "str", "push", "pop", "mov", "mvn", "add", "sub", "rsb",
                     "mul", "and", "orr", "eor", "lsl", "asr", "adc", "cmp", "sxtb", "svc", "bx", "bl", "b"):
            if m.startswith(base):
                resto = m[len(base):]
                fl = False
                if resto.startswith("s") and base not in ("b", "bl") and resto[1:] in ("",) + self.CONDS:
                    fl, resto = True, resto[1:]
                if resto in ("",) + self.CONDS:
                    return base, resto, fl
        raise ErrorSim(f"instrucción ARM no soportada: {m}")

    def paso(self, mnem, o):
        base, cond, fl = self.separar(mnem)
        if not self.cond_ok(cond):
            return None
        g, s = self.g, self.s
        if base == "mov":
            s(o[0], self.valor(o[1]))
        elif base == "mvn":
            s(o[0], ~self.valor(o[1]))
        elif base in ("add", "sub", "rsb", "mul", "and", "orr", "eor", "adc"):
            a, b = g(o[1]), self.valor(o[2])
            if base == "sub" and fl:
                r = self.flags_resta(a, b)
            else:
                r = {"add": a + b, "sub": a - b, "rsb": b - a, "mul": a * b, "and": a & b,
                     "orr": a | b, "eor": a ^ b, "adc": a + b + int(self.C)}[base]
            s(o[0], r)
        elif base in ("lsl", "asr"):
            a, b = g(o[1]), self.valor(o[2]) & 0xFF
            if base == "lsl":
                r = u(a) << b if b < 32 else 0
                if fl and b > 0:
                    self.C = bool((u(a) >> (32 - b)) & 1) if b <= 32 else False
            else:
                r = a >> min(b, 31)
            s(o[0], r)
            if fl:
                self.N, self.Z = w(r) < 0, w(r) == 0
        elif base == "cmp":
            self.flags_resta(g(o[0]), self.valor(o[1]))
        elif base == "sxtb":
            v = g(o[1]) & 0xFF
            s(o[0], v - 256 if v >= 128 else v)
        elif base in ("ldr", "ldrsb"):
            if o[1].startswith("="):
                v = o[1][1:]
                s(o[0], int(v, 0) if re.match(r"^-?\d", v) else self.etiquetas[v])
            else:
                s(o[0], self.leer(self.dir_mem(o[1]), 4 if base == "ldr" else 1))
        elif base in ("str", "strb"):
            self.escribir(self.dir_mem(o[1]), 4 if base == "str" else 1, g(o[0]))
        elif base == "push":
            regs = [x.strip() for x in o[0].strip("{}").split(",")]
            sp = g("sp") - 4 * len(regs)
            for k, rg in enumerate(regs):
                self.escribir(sp + 4 * k, 4, g(rg))
            s("sp", sp)
        elif base == "pop":
            regs = [x.strip() for x in o[0].strip("{}").split(",")]
            sp = g("sp")
            for k, rg in enumerate(regs):
                v = self.leer(sp + 4 * k, 4)
                if self.r(rg) == "r15":
                    self.pc = (v - BASE_TEXTO) // 4
                else:
                    s(rg, v)
            s("sp", sp + 4 * len(regs))
        elif base == "bx":
            self.pc = (g(o[0]) - BASE_TEXTO) // 4
        elif base == "b":
            self.pc = self.indice(o[0])
        elif base == "bl":
            s("lr", BASE_TEXTO + 4 * self.pc)
            self.pc = self.indice(o[0])
        elif base == "svc":
            if g("r7") == 1:
                return g("r0")
            raise ErrorSim("svc no soportada")
        return None


SIMULADORES = {"riscv": SimRiscV, "mips": SimMips, "arm": SimArm}


def ejecutar(asm: str, destino: str) -> int:
    return SIMULADORES[destino](asm).ejecutar()
