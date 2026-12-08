"""
Ensamblador RISC-V (RV32IM): texto -> código máquina.

Formatos de instrucción (32 bits):
  R  | funct7 | rs2 | rs1 | funct3 | rd          | opcode |   add, sub, mul...
  I  |   imm[11:0]  | rs1 | funct3 | rd          | opcode |   addi, lw, jalr...
  S  | imm[11:5]| rs2 | rs1 | funct3 | imm[4:0]  | opcode |   sw, sb
  B  | imm[12|10:5] | rs2 | rs1 | funct3 | imm[4:1|11] | opcode |   beq, bne...
  U  |        imm[31:12]          | rd          | opcode |   lui, auipc
  J  | imm[20|10:1|11|19:12]      | rd          | opcode |   jal

Pseudo-instrucciones soportadas (como en RARS):
  li, la, mv, not, neg, seqz, snez, sltz, sgtz, nop, j, jr, jal etiqueta,
  call, ret, beqz, bnez, blez, bgez, bltz, bgtz, bgt, ble, bgtu, bleu
  (la se expande a lui+addi con dirección absoluta)
"""
import re

from compilador.ensambladores.base import Ensamblador

REGISTROS = {f"x{k}": k for k in range(32)}
REGISTROS.update({
    "zero": 0, "ra": 1, "sp": 2, "gp": 3, "tp": 4, "t0": 5, "t1": 6, "t2": 7,
    "s0": 8, "fp": 8, "s1": 9, "a0": 10, "a1": 11, "a2": 12, "a3": 13, "a4": 14,
    "a5": 15, "a6": 16, "a7": 17, "s2": 18, "s3": 19, "s4": 20, "s5": 21, "s6": 22,
    "s7": 23, "s8": 24, "s9": 25, "s10": 26, "s11": 27, "t3": 28, "t4": 29, "t5": 30, "t6": 31,
})

# opcodes
OP, OP_IMM, LOAD, STORE, BRANCH = 0b0110011, 0b0010011, 0b0000011, 0b0100011, 0b1100011
JAL, JALR, LUI, AUIPC, SYSTEM = 0b1101111, 0b1100111, 0b0110111, 0b0010111, 0b1110011

# Tipo R: (funct7, funct3)
TIPO_R = {
    "add": (0x00, 0), "sub": (0x20, 0), "sll": (0x00, 1), "slt": (0x00, 2), "sltu": (0x00, 3),
    "xor": (0x00, 4), "srl": (0x00, 5), "sra": (0x20, 5), "or": (0x00, 6), "and": (0x00, 7),
    "mul": (0x01, 0), "mulh": (0x01, 1), "mulhsu": (0x01, 2), "mulhu": (0x01, 3),
    "div": (0x01, 4), "divu": (0x01, 5), "rem": (0x01, 6), "remu": (0x01, 7),
}
TIPO_I_ALU = {"addi": 0, "slti": 2, "sltiu": 3, "xori": 4, "ori": 6, "andi": 7}
DESPLAZ_I = {"slli": (0x00, 1), "srli": (0x00, 5), "srai": (0x20, 5)}
CARGAS = {"lb": 0, "lh": 1, "lw": 2, "lbu": 4, "lhu": 5}
ALMACEN = {"sb": 0, "sh": 1, "sw": 2}
SALTOS = {"beq": 0, "bne": 1, "blt": 4, "bge": 5, "bltu": 6, "bgeu": 7}
# Pseudo-saltos: (instrucción real, intercambiar operandos, comparar con cero)
PSEUDO_SALTOS = {
    "beqz": ("beq", False, True), "bnez": ("bne", False, True),
    "bltz": ("blt", False, True), "bgez": ("bge", False, True),
    "blez": ("bge", True, True), "bgtz": ("blt", True, True),
    "bgt": ("blt", True, False), "ble": ("bge", True, False),
    "bgtu": ("bltu", True, False), "bleu": ("bgeu", True, False),
}


def hi_lo(v):
    """Divide un valor de 32 bits en (hi20, lo12) tal que (hi << 12) + lo == v."""
    v &= 0xFFFFFFFF
    hi = ((v + 0x800) >> 12) & 0xFFFFF
    lo = v - (hi << 12)
    lo = ((lo + 0x800) & 0xFFF) - 0x800
    return hi, lo


def r_tipo(f7, rs2, rs1, f3, rd, opc):
    return (f7 << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | opc


def i_tipo(imm, rs1, f3, rd, opc):
    return ((imm & 0xFFF) << 20) | (rs1 << 15) | (f3 << 12) | (rd << 7) | opc


def s_tipo(imm, rs2, rs1, f3, opc):
    imm &= 0xFFF
    return ((imm >> 5) << 25) | (rs2 << 20) | (rs1 << 15) | (f3 << 12) | ((imm & 0x1F) << 7) | opc


def b_tipo(imm, rs2, rs1, f3, opc):
    imm &= 0x1FFF
    return (((imm >> 12) & 1) << 31) | (((imm >> 5) & 0x3F) << 25) | (rs2 << 20) | (rs1 << 15) | \
           (f3 << 12) | (((imm >> 1) & 0xF) << 8) | (((imm >> 11) & 1) << 7) | opc


def u_tipo(imm20, rd, opc):
    return ((imm20 & 0xFFFFF) << 12) | (rd << 7) | opc


def j_tipo(imm, rd, opc):
    imm &= 0x1FFFFF
    return (((imm >> 20) & 1) << 31) | (((imm >> 1) & 0x3FF) << 21) | (((imm >> 11) & 1) << 20) | \
           (((imm >> 12) & 0xFF) << 12) | (rd << 7) | opc


class EnsambladorRiscV(Ensamblador):
    arquitectura = "riscv"
    comentarios = ("#",)

    def reg(self, t, linea):
        t = t.strip()
        if t not in REGISTROS:
            self.error(f"registro inválido '{t}'", linea)
        return REGISTROS[t]

    def imm(self, t, linea, bits, con_signo=True):
        v = self.valor(t, linea)
        lo, hi = (-(1 << (bits - 1)), (1 << (bits - 1)) - 1) if con_signo else (0, (1 << bits) - 1)
        if not lo <= v <= hi:
            self.error(f"inmediato {v} fuera de rango ({bits} bits)", linea)
        return v

    def memoria(self, t, linea):
        """'-12(s0)' -> (-12, 8)"""
        m = re.match(r"^(.*)\((\w+)\)$", t.strip())
        if not m:
            self.error(f"operando de memoria inválido '{t}'", linea)
        desp = m.group(1).strip() or "0"
        return self.imm(desp, linea, 12), self.reg(m.group(2), linea)

    def numero_ops(self, ops, n, mnem, linea):
        if len(ops) != n:
            self.error(f"'{mnem}' espera {n} operando(s) y recibió {len(ops)}", linea)

    # ----- 1ª pasada -----
    def tamano(self, mnem, ops, linea):
        if mnem == "la":
            return 2
        if mnem == "li":
            self.numero_ops(ops, 2, mnem, linea)
            try:
                v = int(ops[1], 0)
            except ValueError:
                self.error(f"'li' requiere un número, recibió '{ops[1]}'", linea)
            return 1 if -2048 <= v <= 2047 else 2
        return 1

    # ----- 2ª pasada -----
    def codificar(self, m, o, pc, ln):
        R = lambda k: self.reg(o[k], ln)

        def destino_salto(t, bits):
            off = self.valor(t, ln) - pc
            if off % 2 or not -(1 << (bits - 1)) <= off < (1 << (bits - 1)):
                self.error(f"salto a '{t}' fuera de alcance ({off} bytes)", ln)
            return off

        if m in TIPO_R:
            self.numero_ops(o, 3, m, ln)
            f7, f3 = TIPO_R[m]
            return [r_tipo(f7, R(2), R(1), f3, R(0), OP)]
        if m in TIPO_I_ALU:
            self.numero_ops(o, 3, m, ln)
            return [i_tipo(self.imm(o[2], ln, 12), R(1), TIPO_I_ALU[m], R(0), OP_IMM)]
        if m in DESPLAZ_I:
            self.numero_ops(o, 3, m, ln)
            f7, f3 = DESPLAZ_I[m]
            sh = self.imm(o[2], ln, 5, con_signo=False)
            return [i_tipo((f7 << 5) | sh, R(1), f3, R(0), OP_IMM)]
        if m in CARGAS:
            self.numero_ops(o, 2, m, ln)
            d, b = self.memoria(o[1], ln)
            return [i_tipo(d, b, CARGAS[m], R(0), LOAD)]
        if m in ALMACEN:
            self.numero_ops(o, 2, m, ln)
            d, b = self.memoria(o[1], ln)
            return [s_tipo(d, R(0), b, ALMACEN[m], STORE)]
        if m in SALTOS:
            self.numero_ops(o, 3, m, ln)
            return [b_tipo(destino_salto(o[2], 13), R(1), R(0), SALTOS[m], BRANCH)]
        if m in PSEUDO_SALTOS:
            real, intercambiar, cero = PSEUDO_SALTOS[m]
            if cero:
                self.numero_ops(o, 2, m, ln)
                a, b, etq = R(0), 0, o[1]
            else:
                self.numero_ops(o, 3, m, ln)
                a, b, etq = R(0), R(1), o[2]
            if intercambiar:
                a, b = b, a
            return [b_tipo(destino_salto(etq, 13), b, a, SALTOS[real], BRANCH)]
        if m == "lui" or m == "auipc":
            self.numero_ops(o, 2, m, ln)
            return [u_tipo(self.imm(o[1], ln, 20, con_signo=False), R(0), LUI if m == "lui" else AUIPC)]
        if m == "jal":
            if len(o) == 1:                       # jal etiqueta  ==  jal ra, etiqueta
                return [j_tipo(destino_salto(o[0], 21), 1, JAL)]
            self.numero_ops(o, 2, m, ln)
            return [j_tipo(destino_salto(o[1], 21), R(0), JAL)]
        if m == "jalr":
            if len(o) == 1:                       # jalr rs  ==  jalr ra, 0(rs)
                return [i_tipo(0, R(0), 0, 1, JALR)]
            if len(o) == 2:                       # jalr rd, desp(rs)
                d, b = self.memoria(o[1], ln)
                return [i_tipo(d, b, 0, R(0), JALR)]
            self.numero_ops(o, 3, m, ln)          # jalr rd, rs, desp
            return [i_tipo(self.imm(o[2], ln, 12), R(1), 0, R(0), JALR)]
        if m == "ecall":
            return [0x00000073]
        if m == "ebreak":
            return [0x00100073]

        # ----- pseudo-instrucciones -----
        if m == "nop":
            return [i_tipo(0, 0, 0, 0, OP_IMM)]
        if m == "li":
            v = int(o[1], 0)
            if -2048 <= v <= 2047:
                return [i_tipo(v, 0, 0, R(0), OP_IMM)]
            hi, lo = hi_lo(v)
            return [u_tipo(hi, R(0), LUI), i_tipo(lo, R(0), 0, R(0), OP_IMM)]
        if m == "la":
            self.numero_ops(o, 2, m, ln)
            hi, lo = hi_lo(self.valor(o[1], ln))
            return [u_tipo(hi, R(0), LUI), i_tipo(lo, R(0), 0, R(0), OP_IMM)]
        if m == "mv":
            self.numero_ops(o, 2, m, ln)
            return [i_tipo(0, R(1), 0, R(0), OP_IMM)]
        if m == "not":
            self.numero_ops(o, 2, m, ln)
            return [i_tipo(-1, R(1), 4, R(0), OP_IMM)]
        if m == "neg":
            self.numero_ops(o, 2, m, ln)
            return [r_tipo(0x20, R(1), 0, 0, R(0), OP)]
        if m == "seqz":
            self.numero_ops(o, 2, m, ln)
            return [i_tipo(1, R(1), 3, R(0), OP_IMM)]          # sltiu rd, rs, 1
        if m == "snez":
            self.numero_ops(o, 2, m, ln)
            return [r_tipo(0, R(1), 0, 3, R(0), OP)]          # sltu rd, x0, rs
        if m == "sltz":
            return [r_tipo(0, 0, R(1), 2, R(0), OP)]          # slt rd, rs, x0
        if m == "sgtz":
            return [r_tipo(0, R(1), 0, 2, R(0), OP)]          # slt rd, x0, rs
        if m == "j":
            self.numero_ops(o, 1, m, ln)
            return [j_tipo(destino_salto(o[0], 21), 0, JAL)]
        if m == "call":
            self.numero_ops(o, 1, m, ln)
            return [j_tipo(destino_salto(o[0], 21), 1, JAL)]
        if m == "jr":
            self.numero_ops(o, 1, m, ln)
            return [i_tipo(0, R(0), 0, 0, JALR)]
        if m == "ret":
            return [i_tipo(0, 1, 0, 0, JALR)]                 # jalr x0, 0(ra)
        self.error(f"instrucción RISC-V desconocida '{m}'", ln)


def ensamblar(asm: str):
    return EnsambladorRiscV().ensamblar(asm)
