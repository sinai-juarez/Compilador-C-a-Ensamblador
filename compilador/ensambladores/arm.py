"""
Ensamblador ARM (ARMv7-A, modo ARM de 32 bits, sintaxis unificada GNU).

Todas las instrucciones llevan un campo de condición de 4 bits (bits 31-28):
  eq ne hs/cs lo/cc mi pl vs vc hi ls ge lt gt le al(por defecto)

Formatos soportados:
  Procesamiento de datos  cond 00 I opcode S Rn Rd operando2
      operando2 = #inmediato (8 bits rotados) | Rm | Rm, <desp> #n | Rm, <desp> Rs
  Multiplicación          cond 000000 0 S Rd 0000 Rs 1001 Rm
  ldr/str/ldrb/strb       cond 01 I P U B W L Rn Rd desplazamiento12
  ldrsb/ldrh/ldrsh/strh   cond 000 P U I W L Rn Rd immH 1 S H 1 immL
  b / bl                  cond 101 L desplazamiento24   (relativo a PC + 8)
  bx                      cond 0001 0010 1111 1111 1111 0001 Rm
  movw / movt             cond 0011 0000/0100 imm4 Rd imm12
  sxtb                    cond 0110 1010 1111 Rd 0000 0111 Rm
  svc                     cond 1111 imm24

Pseudo-instrucciones:
  ldr rX, =valor      -> mov/mvn (si cabe) o movw + movt (sin literal pool:
                         la memoria de instrucciones y la de datos están separadas)
  lsl/lsr/asr/ror     -> mov con desplazamiento
  nop                 -> mov r0, r0

Limitaciones del procesador VHDL (se rechazan con un mensaje claro):
  push/pop/ldm/stm, escrituras en pc (salvo b/bl/bx), str con registro de
  desplazamiento, modos con escritura de vuelta ([rn, #4]!).
"""
import re

from compilador.ensambladores.base import Ensamblador

REGISTROS = {f"r{k}": k for k in range(16)}
REGISTROS.update({"fp": 11, "ip": 12, "sp": 13, "lr": 14, "pc": 15, "sl": 10, "sb": 9})

CONDICIONES = {"eq": 0, "ne": 1, "cs": 2, "hs": 2, "cc": 3, "lo": 3, "mi": 4, "pl": 5,
               "vs": 6, "vc": 7, "hi": 8, "ls": 9, "ge": 10, "lt": 11, "gt": 12, "le": 13, "al": 14}

OPCODES = {"and": 0, "eor": 1, "sub": 2, "rsb": 3, "add": 4, "adc": 5, "sbc": 6, "rsc": 7,
           "tst": 8, "teq": 9, "cmp": 10, "cmn": 11, "orr": 12, "mov": 13, "bic": 14, "mvn": 15}
COMPARACIONES = {"tst", "teq", "cmp", "cmn"}
MOVIMIENTOS = {"mov", "mvn"}
DESPLAZ = {"lsl": 0, "lsr": 1, "asr": 2, "ror": 3}
MEM = {"ldr": (1, 0), "str": (0, 0), "ldrb": (1, 1), "strb": (0, 1)}
MEM_MISC = {"ldrsb": (1, 1, 0), "ldrh": (1, 0, 1), "ldrsh": (1, 1, 1), "strh": (0, 0, 1)}
BASES = sorted(list(OPCODES) + list(DESPLAZ) + list(MEM) + list(MEM_MISC) +
               ["mul", "movw", "movt", "sxtb", "svc", "swi", "nop", "push", "pop",
                "ldm", "stm", "ldmia", "stmdb", "bx", "bl", "b"], key=len, reverse=True)


def inmediato_rotado(v):
    """Devuelve (rot, imm8) si v se puede codificar como inmediato ARM, o None."""
    v &= 0xFFFFFFFF
    for rot in range(16):
        x = ((v << (2 * rot)) | (v >> (32 - 2 * rot))) & 0xFFFFFFFF if rot else v
        if x <= 0xFF:
            return rot, x
    return None


class EnsambladorArm(Ensamblador):
    arquitectura = "arm"
    comentarios = ("@", ";")
    BASE_TEXTO = 0x00000000
    BASE_DATOS = 0x10010000

    # ---------- utilidades ----------
    def reg(self, t, ln):
        t = t.strip().lower()
        if t not in REGISTROS:
            self.error(f"registro inválido '{t}'", ln)
        return REGISTROS[t]

    def num(self, t, ln):
        t = t.strip()
        if not t.startswith("#"):
            self.error(f"se esperaba un inmediato '#n', se encontró '{t}'", ln)
        return self.valor(t[1:], ln)

    def separar_mnemonico(self, m, ln):
        """'subseq' -> ('sub', True, 0);  'blt' -> ('b', False, 11);  'bl' -> ('bl', False, 14)"""
        # Los saltos primero: 'blt' es b + lt, 'bls' es b + ls, 'bleq' es bl + eq
        for base in ("bx", "b", "bl"):
            if m.startswith(base) and m[len(base):] in CONDICIONES:
                return base, False, CONDICIONES[m[len(base):]]
        if m in ("b", "bl", "bx"):
            return m, False, 14
        for base in BASES:
            if base in ("b", "bl", "bx") or not m.startswith(base):
                continue
            resto = m[len(base):]
            s = False
            if resto.startswith("s") and (resto[1:] in CONDICIONES or resto == "s"):
                s, resto = True, resto[1:]
            elif resto.endswith("s") and resto[:-1] in CONDICIONES:       # sintaxis antigua: subeqs
                s, resto = True, resto[:-1]
            if resto == "":
                return base, s, 14
            if resto in CONDICIONES:
                return base, s, CONDICIONES[resto]
        self.error(f"instrucción ARM desconocida '{m}'", ln)

    def operando2(self, ops, ln, carry_irrelevante=True):
        """Codifica el operando 2. Devuelve (I, bits11_0)."""
        if len(ops) == 1 and ops[0].strip().startswith("#"):
            v = self.num(ops[0], ln)
            r = inmediato_rotado(v)
            if r is None:
                self.error(f"el inmediato {v} no se puede codificar en ARM (8 bits rotados)", ln)
            return 1, (r[0] << 8) | r[1]
        rm = self.reg(ops[0], ln)
        if len(ops) == 1:
            return 0, rm
        m = re.match(r"^(lsl|lsr|asr|ror)\s+(.+)$", ops[1].strip().lower())
        if not m:
            if ops[1].strip().lower() == "rrx":
                return 0, (3 << 5) | rm
            self.error(f"desplazamiento inválido '{ops[1]}'", ln)
        tipo, cant = DESPLAZ[m.group(1)], m.group(2).strip()
        if cant.startswith("#"):
            n = self.num(cant, ln)
            if not 0 <= n <= 32 or (n == 32 and tipo in (0, 3)):
                self.error(f"desplazamiento fuera de rango ({n})", ln)
            return 0, ((n & 31) << 7) | (tipo << 5) | rm
        return 0, (self.reg(cant, ln) << 8) | (tipo << 5) | 0x10 | rm

    # ---------- 1ª pasada ----------
    def tamano(self, m, o, ln):
        base, _, _ = self.separar_mnemonico(m, ln)
        if base == "ldr" and len(o) == 2 and o[1].strip().startswith("="):
            v = o[1].strip()[1:]
            try:
                n = int(v, 0)
            except ValueError:
                return 2                                   # etiqueta: movw + movt
            if inmediato_rotado(n) or inmediato_rotado(~n) or 0 <= (n & 0xFFFFFFFF) <= 0xFFFF:
                return 1
            return 2
        return 1

    # ---------- 2ª pasada ----------
    def codificar(self, m, o, pc, ln):
        base, s, cond = self.separar_mnemonico(m, ln)
        c = cond << 28
        R = lambda k: self.reg(o[k], ln)

        def no_pc(r, que="destino"):
            if r == 15:
                self.error(f"el procesador no admite pc como {que} (use b, bl o bx)", ln)
            return r

        if base in ("push", "pop", "ldm", "stm", "ldmia", "stmdb"):
            self.error(f"'{base}' (varios registros) no está soportado por el procesador VHDL; "
                       "use sub/str/ldr", ln)

        if base == "nop":
            return [c | 0x01A00000]                                         # mov r0, r0

        # ----- procesamiento de datos -----
        if base in OPCODES:
            op = OPCODES[base]
            if base in COMPARACIONES:
                rd, rn, resto, s = 0, R(0), o[1:], True
            elif base in MOVIMIENTOS:
                rd, rn, resto = no_pc(R(0)), 0, o[1:]
            else:
                if len(o) == 2:                                             # add r0, r1  ==  add r0, r0, r1
                    o = [o[0]] + o
                rd, rn, resto = no_pc(R(0)), R(1), o[2:]
            if not resto:
                self.error(f"faltan operandos en '{m}'", ln)
            i, op2 = self.operando2(resto, ln)
            if i == 0 and op2 & 0x10 and base not in MOVIMIENTOS:
                self.error("desplazamiento por registro solo con mov/mvn/lsl/lsr/asr/ror "
                           "(el procesador lee 2 registros por instrucción)", ln)
            return [c | (i << 25) | (op << 21) | (int(s) << 20) | (rn << 16) | (rd << 12) | op2]

        # lsl/lsr/asr/ror rd, rm, #n|rs  ->  mov rd, rm, <desp>
        if base in DESPLAZ:
            if len(o) != 3:
                self.error(f"'{base}' espera 3 operandos", ln)
            rd, rm = no_pc(R(0)), R(1)
            cant = o[2].strip()
            if cant.startswith("#") and self.num(cant, ln) == 0:
                op2 = rm
            else:
                op2 = self.operando2([o[1], f"{base} {cant}"], ln)[1]
            return [c | (OPCODES["mov"] << 21) | (int(s) << 20) | (rd << 12) | op2]

        if base == "mul":
            if len(o) == 2:
                o = [o[0]] + o
            rd, rm, rs = no_pc(R(0)), R(1), R(2)
            return [c | (int(s) << 20) | (rd << 16) | (rs << 8) | 0x90 | rm]

        if base in ("movw", "movt"):
            rd, v = no_pc(R(0)), self.num(o[1], ln)
            if not 0 <= v <= 0xFFFF:
                self.error(f"'{base}' admite 16 bits sin signo", ln)
            return [c | (0x03000000 if base == "movw" else 0x03400000) | ((v >> 12) << 16) | (rd << 12) | (v & 0xFFF)]

        if base == "sxtb":
            return [c | 0x06AF0070 | (no_pc(R(0)) << 12) | R(1)]

        if base in ("svc", "swi"):
            v = self.num(o[0], ln) if o else 0
            return [c | 0x0F000000 | (v & 0xFFFFFF)]

        if base in ("b", "bl"):
            if len(o) != 1:
                self.error(f"'{base}' espera una etiqueta", ln)
            off = self.valor(o[0], ln) - (pc + 8)
            if off % 4 or not -(1 << 25) <= off < (1 << 25):
                self.error(f"salto a '{o[0]}' fuera de alcance", ln)
            return [c | (0x0A000000 if base == "b" else 0x0B000000) | ((off >> 2) & 0xFFFFFF)]

        if base == "bx":
            return [c | 0x012FFF10 | R(0)]

        # ----- memoria -----
        if base == "ldr" and len(o) == 2 and o[1].strip().startswith("="):
            rd = no_pc(R(0))
            v = self.valor(o[1].strip()[1:], ln) & 0xFFFFFFFF
            texto = o[1].strip()[1:]
            es_numero = re.match(r"^-?(0x[0-9a-fA-F]+|\d+)$", texto) is not None
            if es_numero:
                r = inmediato_rotado(v)
                if r:
                    return [c | (1 << 25) | (13 << 21) | (rd << 12) | (r[0] << 8) | r[1]]          # mov
                r = inmediato_rotado(~v)
                if r:
                    return [c | (1 << 25) | (15 << 21) | (rd << 12) | (r[0] << 8) | r[1]]          # mvn
            movw = c | 0x03000000 | (((v & 0xFFFF) >> 12) << 16) | (rd << 12) | (v & 0xFFF)
            if es_numero and v <= 0xFFFF:
                return [movw]
            hi = v >> 16
            movt = c | 0x03400000 | ((hi >> 12) << 16) | (rd << 12) | (hi & 0xFFF)
            return [movw, movt]

        if base in MEM or base in MEM_MISC:
            if len(o) != 2:
                self.error(f"'{base}' espera 2 operandos", ln)
            rd = no_pc(R(0), "registro de datos")
            mm = re.match(r"^\[\s*(\w+)\s*(?:,\s*(.+?))?\s*\]$", o[1].strip())
            if not mm:
                if o[1].strip().endswith("!") or "]," in o[1].replace(" ", ""):
                    self.error("modos con escritura de vuelta ([rn, #n]! o [rn], #n) no soportados", ln)
                self.error(f"operando de memoria inválido '{o[1]}'", ln)
            rn = self.reg(mm.group(1), ln)
            desp = mm.group(2)
            if base in MEM:
                L, B = MEM[base]
                if desp is None or desp.startswith("#"):
                    n = self.num(desp, ln) if desp else 0
                    if not -4095 <= n <= 4095:
                        self.error(f"desplazamiento {n} fuera de rango (±4095)", ln)
                    u = 1 if n >= 0 else 0
                    return [c | (1 << 26) | (1 << 24) | (u << 23) | (B << 22) | (L << 20) |
                            (rn << 16) | (rd << 12) | abs(n)]
                if not L:
                    self.error("str con registro de desplazamiento no soportado (el procesador lee 2 registros)", ln)
                partes = self.separar_operandos(desp)
                u = 0 if partes[0].strip().startswith("-") else 1
                partes[0] = partes[0].strip().lstrip("+-")
                _, op2 = self.operando2(partes, ln)
                if op2 & 0x10:
                    self.error("el desplazamiento del registro debe ser inmediato", ln)
                return [c | (1 << 26) | (1 << 25) | (1 << 24) | (u << 23) | (B << 22) | (L << 20) |
                        (rn << 16) | (rd << 12) | op2]
            L, S, H = MEM_MISC[base]
            if desp is None or desp.startswith("#"):
                n = self.num(desp, ln) if desp else 0
                if not -255 <= n <= 255:
                    self.error(f"desplazamiento {n} fuera de rango (±255)", ln)
                u = 1 if n >= 0 else 0
                n = abs(n)
                return [c | (1 << 24) | (u << 23) | (1 << 22) | (L << 20) | (rn << 16) | (rd << 12) |
                        ((n >> 4) << 8) | 0x90 | (S << 6) | (H << 5) | (n & 0xF)]
            if not L:
                self.error("strh con registro de desplazamiento no soportado", ln)
            u = 0 if desp.strip().startswith("-") else 1
            rm = self.reg(desp.strip().lstrip("+-"), ln)
            return [c | (1 << 24) | (u << 23) | (L << 20) | (rn << 16) | (rd << 12) |
                    0x90 | (S << 6) | (H << 5) | rm]

        self.error(f"instrucción ARM no soportada '{m}'", ln)


def ensamblar(asm: str):
    return EnsambladorArm().ensamblar(asm)
