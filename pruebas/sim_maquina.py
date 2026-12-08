"""
Simulador de CÓDIGO MÁQUINA (palabras de 32 bits) para pruebas.

Decodifica las instrucciones igual que lo hará el procesador en VHDL y usa
el mismo mapa de memoria:
  - memoria de instrucciones: palabra = texto[pc / 4]
  - memoria de datos: RAM de 64 KB; solo se usan los 16 bits bajos de la dirección
  - la ejecución termina con ecall; el resultado es a0 (x10)
"""
import struct

RAM_BYTES = 1 << 16


def w(x):
    x &= 0xFFFFFFFF
    return x - 0x100000000 if x >= 0x80000000 else x


def sext(v, bits):
    v &= (1 << bits) - 1
    return v - (1 << bits) if v >> (bits - 1) else v


class ErrorMaquina(Exception):
    pass


def ram_inicial(imagen):
    ram = bytearray(RAM_BYTES)
    off = imagen.base_datos & (RAM_BYTES - 1)
    ram[off:off + len(imagen.datos)] = imagen.datos
    return ram


class SimRV32:
    def __init__(self, imagen, max_pasos=30_000_000):
        self.texto = imagen.texto
        self.ram = ram_inicial(imagen)
        self.x = [0] * 32
        self.x[2] = (imagen.base_datos + RAM_BYTES) & 0xFFFFFFFF   # sp = final de la RAM
        self.pc = imagen.entrada
        self.max_pasos = max_pasos
        self.instrucciones = 0

    def leer(self, d, tam, con_signo):
        d &= RAM_BYTES - 1
        v = int.from_bytes(self.ram[d:d + tam], "little")
        return sext(v, 8 * tam) if con_signo else v

    def escribir(self, d, tam, v):
        d &= RAM_BYTES - 1
        self.ram[d:d + tam] = (v & ((1 << (8 * tam)) - 1)).to_bytes(tam, "little")

    def ejecutar(self):
        x = self.x
        while True:
            self.instrucciones += 1
            if self.instrucciones > self.max_pasos:
                raise ErrorMaquina("demasiadas instrucciones")
            k = self.pc >> 2
            if not 0 <= k < len(self.texto):
                raise ErrorMaquina(f"pc fuera del programa: 0x{self.pc:x}")
            ins = self.texto[k]
            opc = ins & 0x7F
            rd = (ins >> 7) & 31
            f3 = (ins >> 12) & 7
            rs1 = (ins >> 15) & 31
            rs2 = (ins >> 20) & 31
            f7 = ins >> 25
            a, b = x[rs1], x[rs2]
            imm_i = sext(ins >> 20, 12)
            sig = self.pc + 4
            res = None
            if opc == 0b0110011:            # tipo R
                if f7 == 1:
                    ua, ub = a & 0xFFFFFFFF, b & 0xFFFFFFFF
                    if f3 == 0: res = a * b
                    elif f3 == 1: res = (a * b) >> 32
                    elif f3 == 2: res = (a * ub) >> 32
                    elif f3 == 3: res = (ua * ub) >> 32
                    elif f3 in (4, 6):
                        if b == 0:
                            res = -1 if f3 == 4 else a
                        elif a == -(1 << 31) and b == -1:
                            res = a if f3 == 4 else 0
                        else:
                            q = abs(a) // abs(b)
                            q = q if (a >= 0) == (b >= 0) else -q
                            res = q if f3 == 4 else a - q * b
                    else:
                        if ub == 0:
                            res = 0xFFFFFFFF if f3 == 5 else ua
                        else:
                            res = ua // ub if f3 == 5 else ua % ub
                else:
                    sh = b & 31
                    res = {
                        (0, 0): lambda: a + b, (0x20, 0): lambda: a - b,
                        (0, 1): lambda: a << sh, (0, 2): lambda: int(a < b),
                        (0, 3): lambda: int((a & 0xFFFFFFFF) < (b & 0xFFFFFFFF)),
                        (0, 4): lambda: a ^ b, (0, 5): lambda: (a & 0xFFFFFFFF) >> sh,
                        (0x20, 5): lambda: a >> sh, (0, 6): lambda: a | b, (0, 7): lambda: a & b,
                    }[(f7, f3)]()
            elif opc == 0b0010011:          # tipo I aritmética
                sh = rs2
                if f3 == 0: res = a + imm_i
                elif f3 == 2: res = int(a < imm_i)
                elif f3 == 3: res = int((a & 0xFFFFFFFF) < (imm_i & 0xFFFFFFFF))
                elif f3 == 4: res = a ^ imm_i
                elif f3 == 6: res = a | imm_i
                elif f3 == 7: res = a & imm_i
                elif f3 == 1: res = a << sh
                elif f3 == 5: res = a >> sh if f7 == 0x20 else (a & 0xFFFFFFFF) >> sh
            elif opc == 0b0000011:          # cargas
                d = a + imm_i
                res = self.leer(d, {0: 1, 1: 2, 2: 4, 4: 1, 5: 2}[f3], f3 < 4)
            elif opc == 0b0100011:          # almacenamientos
                imm_s = sext(((ins >> 25) << 5) | ((ins >> 7) & 31), 12)
                self.escribir(a + imm_s, {0: 1, 1: 2, 2: 4}[f3], b)
            elif opc == 0b1100011:          # saltos condicionales
                imm_b = sext((((ins >> 31) & 1) << 12) | (((ins >> 7) & 1) << 11) |
                             (((ins >> 25) & 0x3F) << 5) | (((ins >> 8) & 0xF) << 1), 13)
                ua, ub = a & 0xFFFFFFFF, b & 0xFFFFFFFF
                tomar = {0: a == b, 1: a != b, 4: a < b, 5: a >= b, 6: ua < ub, 7: ua >= ub}[f3]
                if tomar:
                    sig = self.pc + imm_b
            elif opc == 0b1101111:          # jal
                imm_j = sext((((ins >> 31) & 1) << 20) | (((ins >> 12) & 0xFF) << 12) |
                             (((ins >> 20) & 1) << 11) | (((ins >> 21) & 0x3FF) << 1), 21)
                res = self.pc + 4
                sig = self.pc + imm_j
            elif opc == 0b1100111:          # jalr
                res = self.pc + 4
                sig = (a + imm_i) & ~1
            elif opc == 0b0110111:          # lui
                res = ins & 0xFFFFF000
            elif opc == 0b0010111:          # auipc
                res = self.pc + (ins & 0xFFFFF000)
            elif opc == 0b1110011:          # ecall: fin del programa
                return w(x[10])
            else:
                raise ErrorMaquina(f"instrucción inválida 0x{ins:08x} en pc=0x{self.pc:x}")
            if res is not None and rd != 0:
                x[rd] = w(res)
            self.pc = sig & 0xFFFFFFFF


class SimMIPS32:
    """Código máquina MIPS32 (sin ranuras de retardo). Termina con syscall; resultado = $a0."""

    def __init__(self, imagen, max_pasos=30_000_000):
        self.texto = imagen.texto
        self.base = imagen.base_texto
        self.ram = ram_inicial(imagen)
        self.r = [0] * 32
        self.r[29] = w(imagen.base_datos + RAM_BYTES)      # $sp = final de la RAM
        self.hi = self.lo = 0
        self.pc = imagen.entrada
        self.max_pasos = max_pasos
        self.instrucciones = 0

    leer = SimRV32.leer
    escribir = SimRV32.escribir

    def ejecutar(self):
        r = self.r
        while True:
            self.instrucciones += 1
            if self.instrucciones > self.max_pasos:
                raise ErrorMaquina("demasiadas instrucciones")
            k = (self.pc - self.base) >> 2
            if not 0 <= k < len(self.texto):
                raise ErrorMaquina(f"pc fuera del programa: 0x{self.pc:x}")
            ins = self.texto[k]
            op, rs, rt, rd = ins >> 26, (ins >> 21) & 31, (ins >> 16) & 31, (ins >> 11) & 31
            sh, fn = (ins >> 6) & 31, ins & 0x3F
            imm = sext(ins & 0xFFFF, 16)
            immz = ins & 0xFFFF
            a, b = r[rs], r[rt]
            ua, ub = a & 0xFFFFFFFF, b & 0xFFFFFFFF
            sig = self.pc + 4
            dest, res = None, None
            if op == 0:
                dest = rd
                if fn == 0x00: res = b << sh
                elif fn == 0x02: res = ub >> sh
                elif fn == 0x03: res = b >> sh
                elif fn == 0x04: res = b << (a & 31)
                elif fn == 0x06: res = ub >> (a & 31)
                elif fn == 0x07: res = b >> (a & 31)
                elif fn == 0x08: sig, dest = a, None
                elif fn == 0x09: res, sig = self.pc + 4, a
                elif fn == 0x0C: return w(r[4])
                elif fn == 0x10: res = self.hi
                elif fn == 0x12: res = self.lo
                elif fn in (0x18, 0x19):
                    p = a * b if fn == 0x18 else ua * ub
                    self.hi, self.lo, dest = w(p >> 32), w(p), None
                elif fn in (0x1A, 0x1B):
                    x, y = (a, b) if fn == 0x1A else (ua, ub)
                    if y == 0:
                        self.hi, self.lo = w(x), -1
                    else:
                        q = abs(x) // abs(y)
                        q = q if (x >= 0) == (y >= 0) else -q
                        self.lo, self.hi = w(q), w(x - q * y)
                    dest = None
                elif fn in (0x20, 0x21): res = a + b
                elif fn in (0x22, 0x23): res = a - b
                elif fn == 0x24: res = a & b
                elif fn == 0x25: res = a | b
                elif fn == 0x26: res = a ^ b
                elif fn == 0x27: res = ~(a | b)
                elif fn == 0x2A: res = int(a < b)
                elif fn == 0x2B: res = int(ua < ub)
                else: raise ErrorMaquina(f"funct inválido 0x{fn:x}")
            elif op == 0x1C and fn == 0x02:
                dest, res = rd, a * b
            elif op in (0x08, 0x09): dest, res = rt, a + imm
            elif op == 0x0A: dest, res = rt, int(a < imm)
            elif op == 0x0B: dest, res = rt, int(ua < (imm & 0xFFFFFFFF))
            elif op == 0x0C: dest, res = rt, a & immz
            elif op == 0x0D: dest, res = rt, a | immz
            elif op == 0x0E: dest, res = rt, a ^ immz
            elif op == 0x0F: dest, res = rt, immz << 16
            elif op in (0x20, 0x21, 0x23, 0x24, 0x25):
                tam, signo = {0x20: (1, 1), 0x21: (2, 1), 0x23: (4, 1), 0x24: (1, 0), 0x25: (2, 0)}[op]
                dest, res = rt, self.leer(a + imm, tam, signo)
            elif op in (0x28, 0x29, 0x2B):
                self.escribir(a + imm, {0x28: 1, 0x29: 2, 0x2B: 4}[op], b)
            elif op in (0x04, 0x05, 0x06, 0x07, 0x01):
                tomar = {0x04: a == b, 0x05: a != b, 0x06: a <= 0, 0x07: a > 0}.get(op)
                if op == 0x01:
                    tomar = a < 0 if rt == 0 else a >= 0
                if tomar:
                    sig = self.pc + 4 + (imm << 2)
            elif op in (0x02, 0x03):
                if op == 0x03:
                    dest, res = 31, self.pc + 4
                sig = ((self.pc + 4) & 0xF0000000) | ((ins & 0x3FFFFFF) << 2)
            else:
                raise ErrorMaquina(f"instrucción inválida 0x{ins:08x}")
            if dest and res is not None:
                r[dest] = w(res)
            self.pc = sig & 0xFFFFFFFF


# ======================= ARM (ARMv7, modo ARM) =======================
def arm_condicion(cond, n, z, c, v):
    return [z, not z, c, not c, n, not n, v, not v, c and not z, (not c) or z,
            n == v, n != v, (not z) and n == v, z or n != v, True, True][cond]


def arm_desplazador(valor, tipo, cant, carry_in, por_registro):
    """Barrel shifter de ARM. Devuelve (resultado, carry). cant ya es 0..255."""
    u = valor & 0xFFFFFFFF
    if not por_registro and cant == 0:
        if tipo == 0:
            return u, carry_in                       # LSL #0: sin cambio
        if tipo in (1, 2):
            cant = 32                                # LSR/ASR #0 significan #32
        else:                                        # ROR #0 = RRX
            return ((int(carry_in) << 31) | (u >> 1)), bool(u & 1)
    if cant == 0:
        return u, carry_in
    if tipo == 0:   # LSL
        if cant < 32:
            return (u << cant) & 0xFFFFFFFF, bool((u >> (32 - cant)) & 1)
        return 0, bool(u & 1) if cant == 32 else False
    if tipo == 1:   # LSR
        if cant < 32:
            return u >> cant, bool((u >> (cant - 1)) & 1)
        return 0, bool(u >> 31) if cant == 32 else False
    if tipo == 2:   # ASR
        if cant < 32:
            return (w(u) >> cant) & 0xFFFFFFFF, bool((u >> (cant - 1)) & 1)
        return (0xFFFFFFFF if u >> 31 else 0), bool(u >> 31)
    cant &= 31      # ROR
    if cant == 0:
        return u, bool(u >> 31)
    r = ((u >> cant) | (u << (32 - cant))) & 0xFFFFFFFF
    return r, bool(r >> 31)


def arm_alu(op, a, b, c_in, c_desp, v_in):
    """ALU de procesamiento de datos. Devuelve (resultado, n, z, c, v)."""
    ua, ub = a & 0xFFFFFFFF, b & 0xFFFFFFFF

    def suma(x, y, cin):
        t = x + y + cin
        r = t & 0xFFFFFFFF
        v = ((x ^ r) & (y ^ r)) >> 31
        return r, bool(t >> 32), bool(v)

    if op in (2, 10):   r, c, v = suma(ua, (~ub) & 0xFFFFFFFF, 1)      # SUB, CMP
    elif op == 3:       r, c, v = suma(ub, (~ua) & 0xFFFFFFFF, 1)      # RSB
    elif op in (4, 11): r, c, v = suma(ua, ub, 0)                      # ADD, CMN
    elif op == 5:       r, c, v = suma(ua, ub, int(c_in))              # ADC
    elif op == 6:       r, c, v = suma(ua, (~ub) & 0xFFFFFFFF, int(c_in))   # SBC
    elif op == 7:       r, c, v = suma(ub, (~ua) & 0xFFFFFFFF, int(c_in))   # RSC
    else:
        r = {0: ua & ub, 1: ua ^ ub, 8: ua & ub, 9: ua ^ ub, 12: ua | ub,
             13: ub, 14: ua & ~ub & 0xFFFFFFFF, 15: (~ub) & 0xFFFFFFFF}[op]
        c, v = c_desp, v_in
    return r, bool(r >> 31), r == 0, c, v


class SimARM32:
    """Código máquina ARM. Termina con svc; resultado = r0."""

    def __init__(self, imagen, max_pasos=30_000_000):
        self.texto = imagen.texto
        self.base = imagen.base_texto
        self.ram = ram_inicial(imagen)
        self.r = [0] * 16
        self.r[13] = w(imagen.base_datos + RAM_BYTES)
        self.n = self.z = self.c = self.v = False
        self.pc = imagen.entrada
        self.max_pasos = max_pasos
        self.instrucciones = 0

    leer = SimRV32.leer
    escribir = SimRV32.escribir

    def reg(self, k):
        return w(self.pc + 8) if k == 15 else self.r[k]

    def ejecutar(self):
        while True:
            self.instrucciones += 1
            if self.instrucciones > self.max_pasos:
                raise ErrorMaquina("demasiadas instrucciones")
            k = (self.pc - self.base) >> 2
            if not 0 <= k < len(self.texto):
                raise ErrorMaquina(f"pc fuera del programa: 0x{self.pc:x}")
            ins = self.texto[k]
            sig = self.pc + 4
            if arm_condicion(ins >> 28, self.n, self.z, self.c, self.v):
                r = self.paso(ins)
                if r == "fin":
                    return w(self.r[0])
                if r is not None:
                    sig = r
            self.pc = sig & 0xFFFFFFFF

    def paso(self, ins):
        rn, rd, rs, rm = (ins >> 16) & 15, (ins >> 12) & 15, (ins >> 8) & 15, ins & 15
        if ins & 0x0F000000 == 0x0F000000:                       # svc
            return "fin"
        if ins & 0x0E000000 == 0x0A000000:                       # b / bl
            off = sext(ins & 0xFFFFFF, 24) << 2
            if ins & 0x01000000:
                self.r[14] = w(self.pc + 4)
            return self.pc + 8 + off
        if ins & 0x0FFFFFF0 == 0x012FFF10:                       # bx
            return self.r[rm] & ~1
        if ins & 0x0FFF03F0 == 0x06AF0070:                       # sxtb
            self.r[rd] = sext(self.r[rm], 8)
            return None
        if ins & 0x0FF00000 in (0x03000000, 0x03400000):         # movw / movt
            imm = ((ins >> 4) & 0xF000) | (ins & 0xFFF)
            if ins & 0x00400000:
                self.r[rd] = w((imm << 16) | (self.r[rd] & 0xFFFF))
            else:
                self.r[rd] = imm
            return None
        if ins & 0x0FC000F0 == 0x00000090:                       # mul
            res = w(self.r[rm] * self.r[rs])
            self.r[(ins >> 16) & 15] = res
            if ins & 0x00100000:
                self.n, self.z = res < 0, res == 0
            return None
        if ins & 0x0E000090 == 0x00000090:                       # ldrsb/ldrh/ldrsh/strh
            u = (ins >> 23) & 1
            off = (((ins >> 8) & 15) << 4 | (ins & 15)) if ins & 0x00400000 else self.reg(rm)
            d = self.reg(rn) + (off if u else -off)
            L, S, H = (ins >> 20) & 1, (ins >> 6) & 1, (ins >> 5) & 1
            if L:
                self.r[rd] = self.leer(d, 2 if H else 1, bool(S))
            else:
                self.escribir(d, 2, self.r[rd])
            return None
        if ins & 0x0C000000 == 0x04000000:                       # ldr/str/ldrb/strb
            u, B, L = (ins >> 23) & 1, (ins >> 22) & 1, (ins >> 20) & 1
            if ins & 0x02000000:
                off, _ = arm_desplazador(self.r[rm], (ins >> 5) & 3, (ins >> 7) & 31, self.c, False)
            else:
                off = ins & 0xFFF
            d = self.reg(rn) + (off if u else -off)
            if L:
                self.r[rd] = self.leer(d, 1 if B else 4, False) if B else self.leer(d, 4, True)
            else:
                self.escribir(d, 1 if B else 4, self.r[rd])
            return None
        if ins & 0x0C000000 == 0x00000000:                       # procesamiento de datos
            op, S = (ins >> 21) & 15, (ins >> 20) & 1
            if ins & 0x02000000:
                rot, imm = (ins >> 8) & 15, ins & 0xFF
                b = ((imm >> (2 * rot)) | (imm << (32 - 2 * rot))) & 0xFFFFFFFF if rot else imm
                cd = bool(b >> 31) if rot else self.c
            else:
                por_reg = bool(ins & 0x10)
                cant = (self.reg(rs) & 0xFF) if por_reg else (ins >> 7) & 31
                b, cd = arm_desplazador(self.reg(rm), (ins >> 5) & 3, cant, self.c, por_reg)
            res, n, z, c, v = arm_alu(op, self.reg(rn), b, self.c, cd, self.v)
            if S:
                self.n, self.z, self.c, self.v = n, z, c, v
            if op not in (8, 9, 10, 11):
                self.r[rd] = w(res)
            return None
        raise ErrorMaquina(f"instrucción ARM no soportada 0x{ins:08x}")
