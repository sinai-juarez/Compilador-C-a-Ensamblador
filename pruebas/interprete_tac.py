"""
Intérprete del código intermedio (TAC), solo para pruebas.

Ejecuta el TAC con una memoria de bytes, igual que lo haría el procesador,
para comprobar que las fases 1-4 generan código correcto sin depender
de ningún simulador de ensamblador.
"""
import struct

from compilador.tipos import alineacion, tamano

MEM_TAM = 1 << 22
BASE_GLOBALES = 0x1000
TOPE_PILA = MEM_TAM - 16


def _w(x):
    x &= 0xFFFFFFFF
    return x - 0x100000000 if x >= 0x80000000 else x


class ErrorEjecucion(Exception):
    pass


class Interprete:
    def __init__(self, prog, limite_pasos=20_000_000):
        self.prog = prog
        self.mem = bytearray(MEM_TAM)
        self.funcs = {f.nombre: f for f in prog.funciones}
        self.dir_global = {}
        self.pasos = 0
        self.limite = limite_pasos
        d = BASE_GLOBALES
        for g in prog.globales + prog.cadenas:
            d = (d + 3) & ~3
            self.dir_global[id(g)] = d
            for off, tam, val in g.init or []:
                if isinstance(val, str):
                    val = None  # se resuelve abajo
                if val is not None:
                    self.escribir(d + off, tam, val)
            d += max(tamano(g.tipo), 1)
        # direcciones de etiquetas en inicializadores (char *s = "hola")
        por_nombre = {g.nombre: self.dir_global[id(g)] for g in prog.globales + prog.cadenas}
        for g in prog.globales:
            for off, tam, val in g.init or []:
                if isinstance(val, str):
                    self.escribir(self.dir_global[id(g)] + off, tam, por_nombre[val])

    # ----- memoria -----
    def leer(self, d, tam):
        if not (0 < d <= MEM_TAM - tam):
            raise ErrorEjecucion(f"acceso a memoria inválido en 0x{d & 0xFFFFFFFF:x}")
        if tam == 1:
            b = self.mem[d]
            return b - 256 if b >= 128 else b
        return struct.unpack_from("<i", self.mem, d)[0]

    def escribir(self, d, tam, v):
        if not (0 < d <= MEM_TAM - tam):
            raise ErrorEjecucion(f"acceso a memoria inválido en 0x{d & 0xFFFFFFFF:x}")
        if tam == 1:
            self.mem[d] = v & 0xFF
        else:
            struct.pack_into("<I", self.mem, d, v & 0xFFFFFFFF)

    # ----- ejecución -----
    def ejecutar(self, nombre="main", args=()):
        return self.llamar(nombre, list(args), TOPE_PILA)

    def llamar(self, nombre, args, sp):
        f = self.funcs[nombre]
        # Marco: cada parámetro/local en su propio espacio de la pila
        slots = {}
        off = 0
        for s in f.params + f.locales:
            t = max(tamano(s.tipo), 1)
            off += (t + 3) // 4 * 4
            off = (off + alineacion(s.tipo) - 1) // alineacion(s.tipo) * alineacion(s.tipo)
            slots[id(s)] = sp - off
        sp -= off + 16
        if sp < MEM_TAM // 2:
            raise ErrorEjecucion("desbordamiento de pila (¿recursión infinita?)")
        for s, v in zip(f.params, args):
            self.escribir(slots[id(s)], 1 if tamano(s.tipo) == 1 else 4, v)
        temps = {}
        etiquetas = {ins.etiqueta: k for k, ins in enumerate(f.codigo) if ins.op == "etiq"}

        def dir_var(v):
            s = v.simbolo
            return slots[id(s)] if s.clase != "global" else self.dir_global[id(s)]

        def val(o):
            if o is None:
                return 0
            n = type(o).__name__
            if n == "Const":
                return o.valor
            if n == "Temp":
                return temps.get(o.n, 0)
            return self.leer(dir_var(o), 1 if tamano(o.simbolo.tipo) == 1 else 4)

        def asignar(o, v):
            v = _w(v)
            if type(o).__name__ == "Temp":
                temps[o.n] = v
            else:
                self.escribir(dir_var(o), 1 if tamano(o.simbolo.tipo) == 1 else 4, v)

        pc = 0
        codigo = f.codigo
        while pc < len(codigo):
            self.pasos += 1
            if self.pasos > self.limite:
                raise ErrorEjecucion("demasiados pasos (¿ciclo infinito?)")
            ins = codigo[pc]
            pc += 1
            op = ins.op
            if op == "mov":
                asignar(ins.dst, val(ins.a))
            elif op == "bin":
                a, b = val(ins.a), val(ins.b)
                o = ins.o
                if o in ("/", "%"):
                    if b == 0:
                        raise ErrorEjecucion("división entre cero")
                    q = abs(a) // abs(b)
                    q = q if (a >= 0) == (b >= 0) else -q
                    r = q if o == "/" else a - q * b
                elif o == "<<":
                    r = a << (b & 31)
                elif o == ">>":
                    r = a >> (b & 31)
                else:
                    r = {"+": a + b, "-": a - b, "*": a * b, "&": a & b, "|": a | b, "^": a ^ b,
                         "==": int(a == b), "!=": int(a != b), "<": int(a < b), "<=": int(a <= b),
                         ">": int(a > b), ">=": int(a >= b)}[o]
                asignar(ins.dst, r)
            elif op == "un":
                a = val(ins.a)
                r = {"neg": -a, "not": int(a == 0), "bnot": ~a, "achar": ((a & 0xFF) ^ 0x80) - 0x80}[ins.o]
                asignar(ins.dst, r)
            elif op == "dir":
                asignar(ins.dst, dir_var(ins.a))
            elif op == "cargar":
                asignar(ins.dst, self.leer(val(ins.a), ins.tam))
            elif op == "guardar":
                self.escribir(val(ins.a), ins.tam, val(ins.b))
            elif op == "etiq":
                pass
            elif op == "salto":
                pc = etiquetas[ins.etiqueta]
            elif op == "si_falso":
                if val(ins.a) == 0:
                    pc = etiquetas[ins.etiqueta]
            elif op == "si_cierto":
                if val(ins.a) != 0:
                    pc = etiquetas[ins.etiqueta]
            elif op == "llamar":
                r = self.llamar(ins.nombre, [val(a) for a in ins.args], sp)
                if ins.dst is not None:
                    asignar(ins.dst, r)
            elif op == "retornar":
                return val(ins.a) if ins.a is not None else 0
        return 0
