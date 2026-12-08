"""
FASE 4: CÓDIGO INTERMEDIO (TAC: código de tres direcciones)
Entrada: el programa analizado (AST anotado)
Salida:  ProgramaTAC con una lista de instrucciones por función

Ejemplo:  x = a + b * 2;   ->   t1 = b * 2
                                t2 = a + t1
                                x = t2

El TAC no depende de la arquitectura: lo usan los tres backends
(RISC-V, ARM, MIPS) y también el generador de VHDL.

Instrucciones (campo `op`):
  mov      dst = a
  bin      dst = a <o> b          o: + - * / % & | ^ << >> == != < <= > >=
  un       dst = <o> a            o: neg (-a), not (!a), bnot (~a), achar ((char)a)
  dir      dst = &a               a es una variable (local o global)
  cargar   dst = *a               lee `tam` bytes (1 o 4) de la dirección a
  guardar  *a = b                 escribe `tam` bytes
  etiq     L:
  salto    goto L
  si_falso if a == 0 goto L
  si_cierto if a != 0 goto L
  llamar   dst = call f(args)     (dst es None si la función es void)
  retornar return a               (a puede ser None)
"""
from dataclasses import dataclass, field

from compilador.arbol import (
    Asignacion, Binario, Bloque, Break, Cadena, Coma, Continue, Conversion, DeclVar,
    DoWhile, For, Ident, If, IncDec, Indice, Llamada, Num, Return, SentExpr, Ternario,
    Unario, Vacia, While, Switch, Case,
)
from compilador.semantico import Simbolo, plegar_binario
from compilador.tipos import CHAR, arreglo, decaer, tamano


# ---------------- Operandos ----------------
@dataclass(frozen=True)
class Const:
    valor: int

    def __str__(self):
        return str(self.valor)


@dataclass(frozen=True)
class Temp:
    n: int

    def __str__(self):
        return f"t{self.n}"


@dataclass(frozen=True, eq=False)
class Var:
    simbolo: Simbolo
    nombre: str          # nombre único dentro de la función (x, x.1 si hay sombreado)

    def __str__(self):
        return self.nombre

    def __eq__(self, otro):
        return isinstance(otro, Var) and otro.simbolo is self.simbolo

    def __hash__(self):
        return id(self.simbolo)


# ---------------- Instrucciones ----------------
SIMBOLOS_UN = {"neg": "-", "not": "!", "bnot": "~", "achar": "(char)"}


@dataclass
class Instr:
    op: str
    dst: object = None
    a: object = None
    b: object = None
    o: str = ""              # operador para bin/un
    etiqueta: str = ""       # para etiq/salto/si_*
    nombre: str = ""         # función para llamar
    args: list = field(default_factory=list)
    tam: int = 4             # bytes para cargar/guardar

    def __str__(self):
        op = self.op
        if op == "mov":
            return f"{self.dst} = {self.a}"
        if op == "bin":
            return f"{self.dst} = {self.a} {self.o} {self.b}"
        if op == "un":
            return f"{self.dst} = {SIMBOLOS_UN[self.o]}{self.a}"
        if op == "dir":
            return f"{self.dst} = &{self.a}"
        if op == "cargar":
            return f"{self.dst} = *{self.a}" + (" (byte)" if self.tam == 1 else "")
        if op == "guardar":
            return f"*{self.a} = {self.b}" + (" (byte)" if self.tam == 1 else "")
        if op == "etiq":
            return f"{self.etiqueta}:"
        if op == "salto":
            return f"goto {self.etiqueta}"
        if op == "si_falso":
            return f"ifFalse {self.a} goto {self.etiqueta}"
        if op == "si_cierto":
            return f"if {self.a} goto {self.etiqueta}"
        if op == "llamar":
            llamada = f"call {self.nombre}({', '.join(map(str, self.args))})"
            return f"{self.dst} = {llamada}" if self.dst is not None else llamada
        if op == "retornar":
            return "return" + (f" {self.a}" if self.a is not None else "")
        return op


@dataclass
class FuncionTAC:
    nombre: str
    params: list            # list[Simbolo]
    locales: list           # list[Simbolo]
    num_temps: int
    codigo: list            # list[Instr]
    devuelve_valor: bool

    def __str__(self):
        cab = f"funcion {self.nombre}({', '.join(p.nombre for p in self.params)}):"
        lineas = [cab]
        for ins in self.codigo:
            lineas.append(("" if ins.op == "etiq" else "    ") + str(ins))
        return "\n".join(lineas)


@dataclass
class ProgramaTAC:
    funciones: list         # list[FuncionTAC]
    globales: list          # list[Simbolo] (con .init)
    cadenas: list           # list[Simbolo] de literales de cadena (con .init)

    def __str__(self):
        partes = []
        for g in self.globales + self.cadenas:
            partes.append(f"global {g.nombre} : {g.tipo}  ({tamano(g.tipo)} bytes)")
        if partes:
            partes.append("")
        partes.extend(str(f) + "\n" for f in self.funciones)
        return "\n".join(partes)


# ---------------- Generador ----------------
class GeneradorTAC:
    def __init__(self, prog):
        self.prog = prog
        self.sig_etiqueta = 0
        # Las cadenas literales se tratan como arreglos globales de char
        self.cadenas = {}
        for etiqueta, datos in prog.cadenas:
            s = Simbolo(etiqueta, arreglo(CHAR, len(datos)), "global")
            s.init = [(k, 1, b - 256 if b >= 128 else b) for k, b in enumerate(datos)]
            self.cadenas[etiqueta] = s

    # ----- utilidades -----
    def nueva_etiqueta(self):
        self.sig_etiqueta += 1
        return f"L{self.sig_etiqueta}"

    def temp(self):
        self.num_temps += 1
        return Temp(self.num_temps)

    def emitir(self, **kw):
        ins = Instr(**kw)
        self.codigo.append(ins)
        return ins

    def var(self, sim):
        if sim.clase == "global":
            return Var(sim, sim.nombre)
        if sim not in self.nombres:
            base = sim.nombre
            nombre, k = base, 0
            while nombre in self.usados:
                k += 1
                nombre = f"{base}.{k}"
            self.usados.add(nombre)
            self.nombres[sim] = nombre
        return Var(sim, self.nombres[sim])

    def bin(self, o, a, b):
        """dst = a o b, con plegado de constantes."""
        if isinstance(a, Const) and isinstance(b, Const):
            r = plegar_binario(o, a.valor, b.valor)
            if r is not None:
                return Const(r)
        if o in ("+", "-") and isinstance(b, Const) and b.valor == 0:
            return a
        if o == "*" and isinstance(b, Const) and b.valor == 1:
            return a
        t = self.temp()
        self.emitir(op="bin", dst=t, a=a, b=b, o=o)
        return t

    def un(self, o, a):
        if isinstance(a, Const):
            v = a.valor
            r = {"neg": plegar_binario("-", 0, v), "not": int(v == 0), "bnot": ~v,
                 "achar": ((v & 0xFF) ^ 0x80) - 0x80}[o]
            return Const(r)
        t = self.temp()
        self.emitir(op="un", dst=t, a=a, o=o)
        return t

    def escalar(self, indice, tam):
        """indice * tam (para aritmética de punteros)."""
        return self.bin("*", indice, Const(tam)) if tam != 1 else indice

    def direccion_de(self, sim):
        t = self.temp()
        self.emitir(op="dir", dst=t, a=self.var(sim))
        return t

    # ----- funciones -----
    def funcion(self, nodo) -> FuncionTAC:
        info = nodo.info
        self.codigo = []
        self.num_temps = 0
        self.nombres = {}
        self.usados = set()
        self.pila_break = []
        self.pila_continue = []
        for p in info.params:
            self.var(p)
        self.sent(nodo.cuerpo)
        devuelve = info.tipo_retorno.clase != "void"
        if not self.codigo or self.codigo[-1].op != "retornar":
            # Llegar al final de main equivale a 'return 0'
            self.emitir(op="retornar", a=Const(0) if devuelve else None)
        return FuncionTAC(info.nombre, info.params, info.locales, self.num_temps, self.codigo, devuelve)

    # ----- sentencias -----
    def sent(self, s):
        if isinstance(s, Bloque):
            for x in s.sentencias:
                self.sent(x)
        elif isinstance(s, DeclVar):
            self.decl_local(s)
        elif isinstance(s, SentExpr):
            self.expr(s.expr, valor=False)
        elif isinstance(s, Vacia):
            pass
        elif isinstance(s, If):
            l_sino, l_fin = self.nueva_etiqueta(), self.nueva_etiqueta()
            self.salto_si_falso(s.cond, l_sino if s.sino else l_fin)
            self.sent(s.entonces)
            if s.sino:
                self.emitir(op="salto", etiqueta=l_fin)
                self.emitir(op="etiq", etiqueta=l_sino)
                self.sent(s.sino)
            self.emitir(op="etiq", etiqueta=l_fin)
        elif isinstance(s, While):
            l_cond, l_fin = self.nueva_etiqueta(), self.nueva_etiqueta()
            self.emitir(op="etiq", etiqueta=l_cond)
            self.salto_si_falso(s.cond, l_fin)
            self.ciclo(s.cuerpo, l_fin, l_cond)
            self.emitir(op="salto", etiqueta=l_cond)
            self.emitir(op="etiq", etiqueta=l_fin)
        elif isinstance(s, DoWhile):
            l_cuerpo, l_cont, l_fin = self.nueva_etiqueta(), self.nueva_etiqueta(), self.nueva_etiqueta()
            self.emitir(op="etiq", etiqueta=l_cuerpo)
            self.ciclo(s.cuerpo, l_fin, l_cont)
            self.emitir(op="etiq", etiqueta=l_cont)
            c = self.expr(s.cond)
            self.emitir(op="si_cierto", a=c, etiqueta=l_cuerpo)
            self.emitir(op="etiq", etiqueta=l_fin)
        elif isinstance(s, For):
            l_cond, l_cont, l_fin = self.nueva_etiqueta(), self.nueva_etiqueta(), self.nueva_etiqueta()
            if s.init is not None:
                self.sent(s.init)
            self.emitir(op="etiq", etiqueta=l_cond)
            if s.cond is not None:
                self.salto_si_falso(s.cond, l_fin)
            self.ciclo(s.cuerpo, l_fin, l_cont)
            self.emitir(op="etiq", etiqueta=l_cont)
            if s.paso is not None:
                self.expr(s.paso, valor=False)
            self.emitir(op="salto", etiqueta=l_cond)
            self.emitir(op="etiq", etiqueta=l_fin)
        elif isinstance(s, Return):
            self.emitir(op="retornar", a=self.expr(s.expr) if s.expr is not None else None)
        elif isinstance(s, Switch):
            # Se evalúa la expresión una vez y se compara contra cada 'case' (saltos en cadena)
            v = self.expr(s.expr)
            l_fin = self.nueva_etiqueta()
            destino_default = l_fin
            for c in s.casos:
                c.etiqueta = self.nueva_etiqueta()
                if c.valor is None:
                    destino_default = c.etiqueta
                    continue
                igual = self.bin("==", v, Const(c.valor))
                if isinstance(igual, Const):
                    if igual.valor:
                        self.emitir(op="salto", etiqueta=c.etiqueta)
                else:
                    self.emitir(op="si_cierto", a=igual, etiqueta=c.etiqueta)
            self.emitir(op="salto", etiqueta=destino_default)
            self.pila_break.append(l_fin)      # 'break' sale del switch; 'continue' no cambia
            self.sent(s.cuerpo)
            self.pila_break.pop()
            self.emitir(op="etiq", etiqueta=l_fin)
        elif isinstance(s, Case):
            self.emitir(op="etiq", etiqueta=s.etiqueta)
        elif isinstance(s, Break):
            self.emitir(op="salto", etiqueta=self.pila_break[-1])
        elif isinstance(s, Continue):
            self.emitir(op="salto", etiqueta=self.pila_continue[-1])

    def ciclo(self, cuerpo, l_break, l_continue):
        self.pila_break.append(l_break)
        self.pila_continue.append(l_continue)
        self.sent(cuerpo)
        self.pila_break.pop()
        self.pila_continue.pop()

    def salto_si_falso(self, cond, etiqueta):
        c = self.expr(cond)
        if isinstance(c, Const):
            if c.valor == 0:
                self.emitir(op="salto", etiqueta=etiqueta)
            return
        self.emitir(op="si_falso", a=c, etiqueta=etiqueta)

    def decl_local(self, d: DeclVar):
        if not d.entradas_init:
            return
        sim = d.simbolo
        if sim.tipo.clase != "array":
            v = self.expr(d.entradas_init[0].expr) if d.entradas_init[0].expr is not None else Const(0)
            self.emitir(op="mov", dst=self.var(sim), a=v)
            return
        # Arreglo local inicializado: { ... } o "cadena"
        es_cero = lambda en: en.expr is None or (isinstance(en.expr, Num) and en.expr.valor == 0)
        ceros = sum(1 for en in d.entradas_init if es_cero(en))
        base = self.direccion_de(sim)
        usar_ciclo = ceros > 16
        if usar_ciclo:
            # Poner todo el arreglo en cero con un ciclo (palabra por palabra)
            tam = (tamano(sim.tipo) + 3) // 4 * 4
            p, fin = self.temp(), self.temp()
            l = self.nueva_etiqueta()
            self.emitir(op="mov", dst=p, a=base)
            self.emitir(op="bin", dst=fin, a=base, b=Const(tam), o="+")
            self.emitir(op="etiq", etiqueta=l)
            self.emitir(op="guardar", a=p, b=Const(0), tam=4)
            self.emitir(op="bin", dst=p, a=p, b=Const(4), o="+")
            c = self.temp()
            self.emitir(op="bin", dst=c, a=p, b=fin, o="!=")
            self.emitir(op="si_cierto", a=c, etiqueta=l)
        for en in d.entradas_init:
            if usar_ciclo and es_cero(en):
                continue
            v = self.expr(en.expr) if en.expr is not None else Const(0)
            if en.tam == 1:
                v = self.un("achar", v)
            dir_elem = self.bin("+", base, Const(en.offset))
            self.emitir(op="guardar", a=dir_elem, b=v, tam=en.tam)

    # ----- valores-l (cosas asignables) -----
    def valor_l(self, e):
        """Devuelve ('var', Var) o ('mem', direccion, tam)."""
        if isinstance(e, Ident):
            return ("var", self.var(e.simbolo))
        if isinstance(e, Unario) and e.op == "*":
            return ("mem", self.expr(e.expr), tamano(e.tipo))
        if isinstance(e, Indice):
            return ("mem", self.dir_indice(e), tamano(e.tipo))
        raise AssertionError("valor-l inválido")

    def leer(self, lv):
        if lv[0] == "var":
            return lv[1]
        t = self.temp()
        self.emitir(op="cargar", dst=t, a=lv[1], tam=lv[2])
        return t

    def escribir(self, lv, v):
        if lv[0] == "var":
            self.emitir(op="mov", dst=lv[1], a=v)
        else:
            self.emitir(op="guardar", a=lv[1], b=v, tam=lv[2])

    def dir_indice(self, e: Indice):
        base = self.expr(e.base)              # puntero (un arreglo decae a su dirección)
        idx = self.expr(e.indice)
        return self.bin("+", base, self.escalar(idx, tamano(e.tipo)))

    # ----- expresiones -----
    def expr(self, e, valor=True):
        """Genera el código de la expresión y devuelve el operando con su resultado."""
        if isinstance(e, Num):
            return Const(e.valor)

        if isinstance(e, Cadena):
            return self.direccion_de(self.cadenas[e.etiqueta])

        if isinstance(e, Ident):
            if e.tipo.clase == "array":
                return self.direccion_de(e.simbolo)
            return self.var(e.simbolo)

        if isinstance(e, Coma):
            self.expr(e.izq, valor=False)
            return self.expr(e.der, valor)

        if isinstance(e, Binario):
            if e.op in ("&&", "||"):
                return self.logico(e)
            a, b = self.expr(e.izq), self.expr(e.der)
            lt, rt = decaer(e.izq.tipo), decaer(e.der.tipo)
            if e.op in ("+", "-") and lt.clase == "ptr" and rt.clase != "ptr":
                b = self.escalar(b, tamano(lt.base))          # p + i  ->  p + i*sizeof(*p)
            elif e.op == "+" and rt.clase == "ptr" and lt.clase != "ptr":
                a = self.escalar(a, tamano(rt.base))          # i + p
            elif e.op == "-" and lt.clase == "ptr" and rt.clase == "ptr":
                dif = self.bin("-", a, b)                     # p - q  ->  (p-q)/sizeof(*p)
                return self.bin("/", dif, Const(tamano(lt.base))) if tamano(lt.base) != 1 else dif
            return self.bin(e.op, a, b)

        if isinstance(e, Unario):
            if e.op == "&":
                x = e.expr
                if isinstance(x, Ident):
                    return self.direccion_de(x.simbolo)
                if isinstance(x, Indice):
                    return self.dir_indice(x)
                return self.expr(x.expr)                      # &*p == p
            if e.op == "*":
                p = self.expr(e.expr)
                if e.tipo.clase == "array":                   # *m con m[3][4] -> dirección de la fila
                    return p
                t = self.temp()
                self.emitir(op="cargar", dst=t, a=p, tam=tamano(e.tipo))
                return t
            v = self.expr(e.expr)
            if e.op == "+":
                return v
            return self.un({"-": "neg", "!": "not", "~": "bnot"}[e.op], v)

        if isinstance(e, Indice):
            d = self.dir_indice(e)
            if e.tipo.clase == "array":                       # m[i] con m[3][4]: fila, no se carga
                return d
            t = self.temp()
            self.emitir(op="cargar", dst=t, a=d, tam=tamano(e.tipo))
            return t

        if isinstance(e, Asignacion):
            lv = self.valor_l(e.destino)
            v = self.expr(e.valor)
            if e.op != "=":
                o = e.op[:-1]
                actual = self.leer(lv)
                if o in ("+", "-") and e.destino.tipo.clase == "ptr":
                    v = self.escalar(v, tamano(e.destino.tipo.base))
                v = self.bin(o, actual, v)
            if e.destino.tipo.clase == "char":
                v = self.un("achar", v)
            self.escribir(lv, v)
            return v

        if isinstance(e, IncDec):
            lv = self.valor_l(e.destino)
            actual = self.leer(lv)
            paso = tamano(e.destino.tipo.base) if e.destino.tipo.clase == "ptr" else 1
            viejo = actual
            if not e.prefijo and valor:
                viejo = self.temp()                           # x++ devuelve el valor anterior
                self.emitir(op="mov", dst=viejo, a=actual)
            nuevo = self.bin("+" if e.op == "++" else "-", actual, Const(paso))
            if e.destino.tipo.clase == "char":
                nuevo = self.un("achar", nuevo)
            self.escribir(lv, nuevo)
            return nuevo if e.prefijo else viejo

        if isinstance(e, Llamada):
            args = [self.expr(a) for a in e.args]
            # Un argumento que es variable se copia a un temporal: así otra llamada
            # anidada no puede cambiarlo antes de que se use.
            args = [self.copiar(a) if isinstance(a, Var) and len(e.args) > 1 else a for a in args]
            for k, (a, p) in enumerate(zip(args, e.funcion.params)):
                if p.tipo.clase == "char":
                    args[k] = self.un("achar", a)
            dst = self.temp() if e.tipo.clase != "void" else None
            self.emitir(op="llamar", dst=dst, nombre=e.nombre, args=args)
            return dst

        if isinstance(e, Ternario):
            t = self.temp()
            l_b, l_fin = self.nueva_etiqueta(), self.nueva_etiqueta()
            self.salto_si_falso(e.cond, l_b)
            self.emitir(op="mov", dst=t, a=self.expr(e.a))
            self.emitir(op="salto", etiqueta=l_fin)
            self.emitir(op="etiq", etiqueta=l_b)
            self.emitir(op="mov", dst=t, a=self.expr(e.b))
            self.emitir(op="etiq", etiqueta=l_fin)
            return t

        if isinstance(e, Conversion):
            v = self.expr(e.expr)
            return self.un("achar", v) if e.tipo_destino.clase == "char" else v

        raise AssertionError(f"expresión no soportada {type(e).__name__}")

    def copiar(self, a):
        t = self.temp()
        self.emitir(op="mov", dst=t, a=a)
        return t

    def logico(self, e):
        """&& y || con cortocircuito."""
        t = self.temp()
        l_fin = self.nueva_etiqueta()
        es_and = e.op == "&&"
        salto = "si_falso" if es_and else "si_cierto"
        self.emitir(op="mov", dst=t, a=Const(0 if es_and else 1))
        a = self.expr(e.izq)
        self.emitir(op=salto, a=a, etiqueta=l_fin)
        b = self.expr(e.der)
        self.emitir(op=salto, a=b, etiqueta=l_fin)
        self.emitir(op="mov", dst=t, a=Const(1 if es_and else 0))
        self.emitir(op="etiq", etiqueta=l_fin)
        return t

    def generar(self) -> ProgramaTAC:
        funciones = [self.funcion(f) for f in self.prog.funciones]
        return ProgramaTAC(funciones, self.prog.globales, list(self.cadenas.values()))


def generar_tac(prog) -> ProgramaTAC:
    return GeneradorTAC(prog).generar()
