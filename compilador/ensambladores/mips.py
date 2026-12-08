"""
Ensamblador MIPS (MIPS32, enteros): texto -> código máquina.

Formatos de instrucción (32 bits):
  R  | op(6)=0 | rs(5) | rt(5) | rd(5) | shamt(5) | funct(6) |   addu, subu, sll, jr...
  I  | op(6)   | rs(5) | rt(5) |      inmediato(16)          |   addiu, lw, sw, beq...
  J  | op(6)   |            destino(26)                      |   j, jal

Mapa de memoria (como MARS): código desde 0x00400000, datos desde 0x10010000.
Sin ranuras de retardo (delay slots), igual que MARS por defecto: el
desplazamiento de un salto se cuenta desde PC + 4.

Pseudo-instrucciones: li, la, move, nop, neg, not, b, beqz, bnez,
                      blt, bgt, ble, bge (usan $at)
"""
import re

from compilador.ensambladores.base import Ensamblador

NOMBRES = ["zero", "at", "v0", "v1", "a0", "a1", "a2", "a3",
           "t0", "t1", "t2", "t3", "t4", "t5", "t6", "t7",
           "s0", "s1", "s2", "s3", "s4", "s5", "s6", "s7",
           "t8", "t9", "k0", "k1", "gp", "sp", "fp", "ra"]
REGISTROS = {f"${n}": k for k, n in enumerate(NOMBRES)}
REGISTROS.update({f"${k}": k for k in range(32)})
REGISTROS["$s8"] = 30

# Tipo R con tres registros: funct
R3 = {"add": 0x20, "addu": 0x21, "sub": 0x22, "subu": 0x23, "and": 0x24, "or": 0x25,
      "xor": 0x26, "nor": 0x27, "slt": 0x2A, "sltu": 0x2B}
R_VAR = {"sllv": 0x04, "srlv": 0x06, "srav": 0x07}          # rd, rt, rs
R_SHAMT = {"sll": 0x00, "srl": 0x02, "sra": 0x03}           # rd, rt, shamt
R_HILO = {"mult": 0x18, "multu": 0x19, "div": 0x1A, "divu": 0x1B}   # rs, rt
R_MF = {"mfhi": 0x10, "mflo": 0x12}                          # rd
I_ALU = {"addi": 0x08, "addiu": 0x09, "slti": 0x0A, "sltiu": 0x0B,
         "andi": 0x0C, "ori": 0x0D, "xori": 0x0E}
I_SIN_SIGNO = {"andi", "ori", "xori"}
MEMORIA = {"lb": 0x20, "lh": 0x21, "lw": 0x23, "lbu": 0x24, "lhu": 0x25,
           "sb": 0x28, "sh": 0x29, "sw": 0x2B}
SALTO_2R = {"beq": 0x04, "bne": 0x05}
SALTO_1R = {"blez": (0x06, 0), "bgtz": (0x07, 0), "bltz": (0x01, 0), "bgez": (0x01, 1)}
# pseudo: (rs, rt intercambiados?, salto si $at != 0 ?)  usando slt $at
PSEUDO_CMP = {"blt": (False, True), "bge": (False, False), "bgt": (True, True), "ble": (True, False)}

AT = 1


def r_tipo(rs, rt, rd, shamt, funct, op=0):
    return (op << 26) | (rs << 21) | (rt << 16) | (rd << 11) | (shamt << 6) | funct


def i_tipo(op, rs, rt, imm):
    return (op << 26) | (rs << 21) | (rt << 16) | (imm & 0xFFFF)


class EnsambladorMips(Ensamblador):
    arquitectura = "mips"
    comentarios = ("#",)
    BASE_TEXTO = 0x00400000
    BASE_DATOS = 0x10010000

    def reg(self, t, linea):
        t = t.strip()
        if t not in REGISTROS:
            self.error(f"registro inválido '{t}'", linea)
        return REGISTROS[t]

    def imm(self, t, linea, con_signo=True):
        v = self.valor(t, linea)
        if con_signo and not -32768 <= v <= 32767:
            self.error(f"inmediato {v} fuera de rango (16 bits con signo)", linea)
        if not con_signo and not 0 <= v <= 0xFFFF and not -32768 <= v < 0:
            self.error(f"inmediato {v} fuera de rango (16 bits)", linea)
        return v

    def memoria(self, t, linea):
        m = re.match(r"^(.*)\((\$\w+)\)$", t.strip())
        if not m:
            self.error(f"operando de memoria inválido '{t}'", linea)
        return self.imm(m.group(1).strip() or "0", linea), self.reg(m.group(2), linea)

    def n_ops(self, o, n, m, ln):
        if len(o) != n:
            self.error(f"'{m}' espera {n} operando(s) y recibió {len(o)}", ln)

    def tamano(self, m, o, ln):
        if m == "la":
            return 2
        if m == "li":
            self.n_ops(o, 2, m, ln)
            try:
                v = int(o[1], 0)
            except ValueError:
                self.error(f"'li' requiere un número, recibió '{o[1]}'", ln)
            return 1 if -32768 <= v <= 0xFFFF else 2
        if m in PSEUDO_CMP:
            return 2
        return 1

    def codificar(self, m, o, pc, ln):
        R = lambda k: self.reg(o[k], ln)

        def rel(etq):
            off = self.valor(etq, ln) - (pc + 4)
            if off % 4 or not -(1 << 17) <= off < (1 << 17):
                self.error(f"salto a '{etq}' fuera de alcance", ln)
            return off >> 2

        def absoluto(etq, pc_salto):
            d = self.valor(etq, ln)
            if (d & 0xF0000000) != ((pc_salto + 4) & 0xF0000000) or d % 4:
                self.error(f"destino '{etq}' fuera de la región de 256 MB del salto", ln)
            return (d >> 2) & 0x3FFFFFF

        if m in R3:
            self.n_ops(o, 3, m, ln)
            return [r_tipo(R(1), R(2), R(0), 0, R3[m])]
        if m in R_VAR:
            self.n_ops(o, 3, m, ln)
            return [r_tipo(R(2), R(1), R(0), 0, R_VAR[m])]
        if m in R_SHAMT:
            self.n_ops(o, 3, m, ln)
            sh = self.valor(o[2], ln)
            if not 0 <= sh <= 31:
                self.error("desplazamiento fuera de rango (0-31)", ln)
            return [r_tipo(0, R(1), R(0), sh, R_SHAMT[m])]
        if m in R_HILO:
            if len(o) == 3:     # forma de 3 operandos de 'div': div rd, rs, rt  (pseudo)
                self.error(f"use la forma '{m} rs, rt' seguida de mflo/mfhi", ln)
            self.n_ops(o, 2, m, ln)
            return [r_tipo(R(0), R(1), 0, 0, R_HILO[m])]
        if m in R_MF:
            self.n_ops(o, 1, m, ln)
            return [r_tipo(0, 0, R(0), 0, R_MF[m])]
        if m == "mul":
            self.n_ops(o, 3, m, ln)
            return [r_tipo(R(1), R(2), R(0), 0, 0x02, op=0x1C)]
        if m == "jr":
            self.n_ops(o, 1, m, ln)
            return [r_tipo(R(0), 0, 0, 0, 0x08)]
        if m == "jalr":
            if len(o) == 1:
                return [r_tipo(R(0), 0, 31, 0, 0x09)]
            self.n_ops(o, 2, m, ln)
            return [r_tipo(R(1), 0, R(0), 0, 0x09)]
        if m == "syscall":
            return [0x0000000C]
        if m in I_ALU:
            self.n_ops(o, 3, m, ln)
            return [i_tipo(I_ALU[m], R(1), R(0), self.imm(o[2], ln, m not in I_SIN_SIGNO))]
        if m == "lui":
            self.n_ops(o, 2, m, ln)
            return [i_tipo(0x0F, 0, R(0), self.imm(o[1], ln, False))]
        if m in MEMORIA:
            self.n_ops(o, 2, m, ln)
            d, b = self.memoria(o[1], ln)
            return [i_tipo(MEMORIA[m], b, R(0), d)]
        if m in SALTO_2R:
            self.n_ops(o, 3, m, ln)
            return [i_tipo(SALTO_2R[m], R(0), R(1), rel(o[2]))]
        if m in SALTO_1R:
            self.n_ops(o, 2, m, ln)
            op, rt = SALTO_1R[m]
            return [i_tipo(op, R(0), rt, rel(o[1]))]
        if m in ("j", "jal"):
            self.n_ops(o, 1, m, ln)
            return [((0x02 if m == "j" else 0x03) << 26) | absoluto(o[0], pc)]

        # ----- pseudo-instrucciones -----
        if m == "nop":
            return [0]
        if m == "move":
            self.n_ops(o, 2, m, ln)
            return [r_tipo(R(1), 0, R(0), 0, 0x21)]                  # addu rd, rs, $zero
        if m == "neg":
            self.n_ops(o, 2, m, ln)
            return [r_tipo(0, R(1), R(0), 0, 0x23)]                  # subu rd, $zero, rs
        if m == "not":
            self.n_ops(o, 2, m, ln)
            return [r_tipo(R(1), 0, R(0), 0, 0x27)]                  # nor rd, rs, $zero
        if m == "li":
            v = int(o[1], 0)
            if -32768 <= v <= 32767:
                return [i_tipo(0x09, 0, R(0), v)]                    # addiu rt, $zero, v
            if 0 <= v <= 0xFFFF:
                return [i_tipo(0x0D, 0, R(0), v)]                    # ori rt, $zero, v
            v &= 0xFFFFFFFF
            return [i_tipo(0x0F, 0, R(0), v >> 16), i_tipo(0x0D, R(0), R(0), v & 0xFFFF)]
        if m == "la":
            self.n_ops(o, 2, m, ln)
            v = self.valor(o[1], ln) & 0xFFFFFFFF
            return [i_tipo(0x0F, 0, R(0), v >> 16), i_tipo(0x0D, R(0), R(0), v & 0xFFFF)]
        if m == "b":
            self.n_ops(o, 1, m, ln)
            return [i_tipo(0x04, 0, 0, rel(o[0]))]
        if m in ("beqz", "bnez"):
            self.n_ops(o, 2, m, ln)
            return [i_tipo(0x04 if m == "beqz" else 0x05, R(0), 0, rel(o[1]))]
        if m in PSEUDO_CMP:
            self.n_ops(o, 3, m, ln)
            intercambiar, si_uno = PSEUDO_CMP[m]
            a, b = (R(1), R(0)) if intercambiar else (R(0), R(1))
            slt = r_tipo(a, b, AT, 0, 0x2A)
            off = self.valor(o[2], ln) - (pc + 8)                    # el salto es la 2ª palabra
            return [slt, i_tipo(0x05 if si_uno else 0x04, AT, 0, off >> 2)]
        self.error(f"instrucción MIPS desconocida '{m}'", ln)


def ensamblar(asm: str):
    return EnsambladorMips().ensamblar(asm)
