"""
Base común de los generadores de ensamblador (FASE 5).

Estrategia de generación (sencilla y siempre correcta):
  - Cada variable local, parámetro y temporal tiene un lugar fijo en la pila,
    a una distancia constante del registro de marco (fp / s0).
  - Cada instrucción TAC se traduce por separado: se cargan los operandos en
    registros, se opera y el resultado se guarda de vuelta en su lugar.
  - Los parámetros llegan en registros (a0.., r0.., $a0..) y en el prólogo se
    copian a su lugar en la pila. El resultado se devuelve en a0 / r0 / $v0.

Marco de pila de una función (crece hacia direcciones bajas):

        dirección alta
        +------------------+  <- fp (valor de sp al entrar)
        | reservado        |     (ra y fp anterior, según la arquitectura)
        +------------------+
        | parámetros       |
        | variables locales|
        | temporales       |
        +------------------+  <- sp
        dirección baja

Cada arquitectura (riscv.py, arm.py, mips.py) solo define cómo cargar, guardar
y operar con sus registros; el recorrido del TAC es el mismo para todas.
"""
from compilador.intermedio import Const, Temp, Var
from compilador.tipos import alineacion, tamano


class Marco:
    """Asigna a cada parámetro/local/temporal su distancia (positiva) por debajo de fp."""

    def __init__(self, f, reservado, alin_pila):
        self.offset = {}
        pos = reservado
        for s in f.params + f.locales:
            t = (max(tamano(s.tipo), 1) + 3) // 4 * 4
            a = max(alineacion(s.tipo), 4)
            pos = (pos + t + a - 1) // a * a
            self.offset[id(s)] = pos          # la variable empieza en fp - pos
        self.temp_base = pos
        pos += 4 * f.num_temps
        self.tam_locales = (pos - reservado + alin_pila - 1) // alin_pila * alin_pila
        # Que reservado + locales quede alineado
        while (reservado + self.tam_locales) % alin_pila:
            self.tam_locales += 4

    def de_var(self, sim):
        return self.offset[id(sim)]

    def de_temp(self, n):
        return self.temp_base + 4 * n


class Backend:
    nombre = ""
    comentario = "#"
    REG_ARGS = []          # registros de argumentos
    REG_RET = ""           # registro de retorno
    R0, R1, R2 = "", "", ""   # registros de trabajo: resultado y operandos
    RESERVADO = 8          # bytes reservados en el marco antes de las variables
    ALIN_PILA = 8

    def __init__(self, tac):
        self.tac = tac
        self.salida = []
        self.usa_division = False

    # ---------- emisión ----------
    def emitir(self, texto=""):
        self.salida.append(("    " + texto) if texto else "")

    def etiqueta(self, nombre):
        self.salida.append(f"{nombre}:")

    def coment(self, texto):
        self.salida.append(f"    {self.comentario} {texto}")

    def etq(self, l):
        """Nombre en ensamblador de una etiqueta TAC (L3 -> _L3)."""
        return f"_{l}"

    # ---------- operandos ----------
    def es_byte(self, op):
        return isinstance(op, Var) and tamano(op.simbolo.tipo) == 1

    def off(self, op):
        if isinstance(op, Temp):
            return self.marco.de_temp(op.n)
        return self.marco.de_var(op.simbolo)

    def cargar(self, reg, op):
        """reg <- valor del operando."""
        if isinstance(op, Const):
            self.cargar_const(reg, op.valor)
        elif isinstance(op, Var) and op.simbolo.clase == "global":
            self.cargar_global(reg, op.simbolo.nombre, self.es_byte(op))
        else:
            self.cargar_pila(reg, self.off(op), self.es_byte(op))

    def guardar(self, reg, op):
        """operando <- reg."""
        if isinstance(op, Var) and op.simbolo.clase == "global":
            self.guardar_global(reg, op.simbolo.nombre, self.es_byte(op))
        else:
            self.guardar_pila(reg, self.off(op), self.es_byte(op))

    # ---------- programa ----------
    def generar(self) -> str:
        self.encabezado()
        self.seccion_datos()
        self.seccion_texto()
        for f in self.tac.funciones:
            self.funcion(f)
        self.rutinas_auxiliares()
        return "\n".join(self.salida) + "\n"

    def seccion_datos(self):
        objetos = self.tac.globales + self.tac.cadenas
        if not objetos:
            return
        self.emitir(".data")
        for g in objetos:
            self.objeto_datos(g)
        self.emitir()

    def objeto_datos(self, g):
        tam = max(tamano(g.tipo), 1)
        if alineacion(g.tipo) > 1:
            self.emitir(".align 2")
        self.etiqueta(g.nombre)
        if not g.init:
            self.emitir(f".space {tam}")
            return
        pos = 0
        bytes_pend = []

        def vaciar_bytes():
            for k in range(0, len(bytes_pend), 16):
                self.emitir(".byte " + ", ".join(map(str, bytes_pend[k:k + 16])))
            bytes_pend.clear()

        for off, t, val in sorted(g.init, key=lambda x: x[0]):
            if off > pos:
                vaciar_bytes()
                self.emitir(f".space {off - pos}")
            if t == 1:
                bytes_pend.append(val)
            else:
                vaciar_bytes()
                self.emitir(f".word {val}")
            pos = off + t
        vaciar_bytes()
        if pos < tam:
            self.emitir(f".space {tam - pos}")

    def funcion(self, f):
        self.f = f
        self.marco = Marco(f, self.RESERVADO, self.ALIN_PILA)
        if len(f.params) > len(self.REG_ARGS):
            from compilador.errores import ErrorCompilacion
            raise ErrorCompilacion(
                "Generación", f"'{f.nombre}' tiene {len(f.params)} parámetros; "
                f"{self.nombre} admite hasta {len(self.REG_ARGS)}")
        self.emitir()
        self.coment(f"---------- función {f.nombre} ----------")
        self.emitir(f".globl {f.nombre}")
        self.etiqueta(f.nombre)
        self.prologo(self.marco.tam_locales)
        for k, p in enumerate(f.params):
            self.coment(f"parámetro {p.nombre} <- {self.REG_ARGS[k]}")
            self.guardar(self.REG_ARGS[k], Var(p, p.nombre))
        for k, ins in enumerate(f.codigo):
            if ins.op != "etiq":
                self.coment(str(ins))
            self.instruccion(ins, es_ultima=(k == len(f.codigo) - 1))
        self.etiqueta(self.fin_funcion())
        self.epilogo()
        self.fin_de_funcion()

    def fin_funcion(self):
        return f"_fin_{self.f.nombre}"

    def instruccion(self, ins, es_ultima):
        op = ins.op
        R0, R1, R2 = self.R0, self.R1, self.R2
        if op == "mov":
            self.cargar(R0, ins.a)
            self.guardar(R0, ins.dst)
        elif op == "bin":
            if ins.o in ("/", "%"):
                self.usa_division = True
            self.cargar(R1, ins.a)
            if isinstance(ins.b, Const) and self.op_inmediato(ins.o, R0, R1, ins.b.valor):
                pass
            else:
                self.cargar(R2, ins.b)
                self.op_binaria(ins.o, R0, R1, R2)
            self.guardar(R0, ins.dst)
        elif op == "un":
            self.cargar(R1, ins.a)
            self.op_unaria(ins.o, R0, R1)
            self.guardar(R0, ins.dst)
        elif op == "dir":
            s = ins.a.simbolo
            if s.clase == "global":
                self.dir_global(R0, s.nombre)
            else:
                self.dir_pila(R0, self.marco.de_var(s))
            self.guardar(R0, ins.dst)
        elif op == "cargar":
            self.cargar(R1, ins.a)
            self.leer_mem(R0, R1, ins.tam)
            self.guardar(R0, ins.dst)
        elif op == "guardar":
            self.cargar(R1, ins.a)
            self.cargar(R2, ins.b)
            self.escribir_mem(R2, R1, ins.tam)
        elif op == "etiq":
            self.etiqueta(self.etq(ins.etiqueta))
        elif op == "salto":
            self.saltar(self.etq(ins.etiqueta))
        elif op in ("si_falso", "si_cierto"):
            self.cargar(R0, ins.a)
            self.saltar_si(R0, op == "si_cierto", self.etq(ins.etiqueta))
        elif op == "llamar":
            if len(ins.args) > len(self.REG_ARGS):
                from compilador.errores import ErrorCompilacion
                raise ErrorCompilacion("Generación", f"llamada a '{ins.nombre}' con demasiados argumentos para {self.nombre}")
            for k, a in enumerate(ins.args):
                self.cargar(self.REG_ARGS[k], a)
            self.llamar(ins.nombre)
            if ins.dst is not None:
                self.guardar(self.REG_RET, ins.dst)
        elif op == "retornar":
            if ins.a is not None:
                self.cargar(self.REG_RET, ins.a)
            if not es_ultima:
                self.saltar(self.fin_funcion())
        else:
            raise AssertionError(op)

    # ---------- a implementar por cada arquitectura ----------
    def encabezado(self): ...
    def seccion_texto(self): ...
    def prologo(self, tam_locales): ...
    def epilogo(self): ...
    def fin_de_funcion(self): ...
    def rutinas_auxiliares(self): ...
    def cargar_const(self, reg, v): ...
    def cargar_pila(self, reg, off, byte): ...
    def guardar_pila(self, reg, off, byte): ...
    def cargar_global(self, reg, nombre, byte): ...
    def guardar_global(self, reg, nombre, byte): ...
    def dir_pila(self, reg, off): ...
    def dir_global(self, reg, nombre): ...
    def leer_mem(self, rd, rdir, tam): ...
    def escribir_mem(self, rs, rdir, tam): ...
    def op_binaria(self, o, rd, ra, rb): ...
    def op_inmediato(self, o, rd, ra, v) -> bool: return False
    def op_unaria(self, o, rd, ra): ...
    def saltar(self, etiqueta): ...
    def saltar_si(self, reg, si_distinto_de_cero, etiqueta): ...
    def llamar(self, nombre): ...
