"""
FASE 3: ANÁLISIS SEMÁNTICO
Entrada: el AST
Salida:  el AST anotado (cada expresión con su .tipo, cada identificador con su .simbolo)
         y la información del programa (funciones, globales, cadenas)

Verifica:
  - que cada variable/función esté declarada antes de usarse
  - que no haya dos declaraciones con el mismo nombre en el mismo ámbito
  - que las funciones se llamen con el número correcto de argumentos
  - que 'return' sea coherente con el tipo de la función
  - que 'break'/'continue' estén dentro de un ciclo
  - que solo se asigne a valores asignables (variables, a[i], *p)
  - tipos en operaciones con punteros y arreglos
"""
from dataclasses import dataclass, field

from compilador.arbol import (
    Asignacion, Binario, Bloque, Break, Cadena, Coma, Continue, Conversion, DeclVar,
    DoWhile, For, Ident, If, IncDec, Indice, ListaInit, Llamada, Num, Return, SentExpr,
    SizeofExpr, SizeofTipo, Ternario, Unario, Vacia, While, Switch, Case,
)
from compilador.errores import ErrorCompilacion
from compilador.tipos import (
    CHAR, INT, alineacion, arreglo, decaer, es_entero, es_escalar, es_puntero, puntero, tamano,
)


@dataclass(eq=False)
class Simbolo:
    nombre: str
    tipo: object
    clase: str          # 'global', 'local', 'param'
    linea: int = 0
    id: int = 0
    init: list | None = None   # globales: lista de (offset, tam, valor|etiqueta)


@dataclass(eq=False)
class InfoFuncion:
    nombre: str
    tipo_retorno: object
    params: list = field(default_factory=list)   # list[Simbolo]
    locales: list = field(default_factory=list)  # list[Simbolo]
    definida: bool = False
    llamada: bool = False
    linea: int = 0


@dataclass
class EntradaInit:
    """Un elemento escalar de un inicializador ya aplanado."""
    offset: int
    tam: int
    expr: object        # expresión, o None = cero


@dataclass
class ProgramaAnalizado:
    ast: object
    funciones: list           # nodos Funcion con cuerpo (y .info)
    globales: list            # list[Simbolo]
    cadenas: list             # list[(etiqueta, bytes)]
    firmas: dict              # nombre -> InfoFuncion
    avisos: list


def plegar_binario(op, a, b):
    """Evalúa a <op> b con aritmética de 32 bits como en C (None si divide entre 0)."""
    def w(x):
        x &= 0xFFFFFFFF
        return x - 0x100000000 if x >= 0x80000000 else x

    if op in ("/", "%"):
        if b == 0:
            return None
        q = abs(a) // abs(b)
        q = q if (a >= 0) == (b >= 0) else -q   # C trunca hacia cero
        return w(q) if op == "/" else w(a - q * b)
    return {
        "+": lambda: w(a + b), "-": lambda: w(a - b), "*": lambda: w(a * b),
        "&": lambda: w(a & b), "|": lambda: w(a | b), "^": lambda: w(a ^ b),
        "<<": lambda: w(a << (b & 31)), ">>": lambda: w(a >> (b & 31)),
        "==": lambda: int(a == b), "!=": lambda: int(a != b),
        "<": lambda: int(a < b), "<=": lambda: int(a <= b),
        ">": lambda: int(a > b), ">=": lambda: int(a >= b),
        "&&": lambda: int(bool(a) and bool(b)), "||": lambda: int(bool(a) or bool(b)),
    }[op]()


def a_char(v):
    """Trunca a 8 bits con signo."""
    v &= 0xFF
    return v - 256 if v >= 128 else v


class Analizador:
    def __init__(self):
        self.avisos = []
        self.globales = []
        self.cadenas = []
        self.firmas: dict[str, InfoFuncion] = {}
        self.ambitos = [{}]
        self.func_actual: InfoFuncion | None = None
        self.prof_ciclos = 0
        self.pila_switch = []
        self.sig_id = 0
        self.avisos_clave = []

    # ---------- utilidades ----------
    def error(self, msg, nodo=None):
        raise ErrorCompilacion("Semántico", msg, getattr(nodo, "linea", 0), getattr(nodo, "columna", 0))

    def aviso(self, msg, nodo=None):
        self.avisos.append((getattr(nodo, "linea", 0), msg))

    def nuevo_simbolo(self, nombre, tipo, clase, nodo):
        s = Simbolo(nombre, tipo, clase, getattr(nodo, "linea", 0), self.sig_id)
        self.sig_id += 1
        return s

    def buscar(self, nombre):
        for amb in reversed(self.ambitos):
            if nombre in amb:
                return amb[nombre]
        return None

    def declarar(self, sim, nodo):
        amb = self.ambitos[-1]
        if sim.nombre in amb:
            self.error(f"'{sim.nombre}' ya fue declarado en este ámbito", nodo)
        amb[sim.nombre] = sim

    # ---------- expresiones constantes ----------
    def constante(self, e):
        if isinstance(e, Num):
            return e.valor
        if isinstance(e, SizeofTipo):
            return tamano(self.tipo_con_dims(e.tipo_medido, e.dims, e, None))
        if isinstance(e, SizeofExpr):
            self.expr(e.expr)
            return tamano(e.expr.tipo)
        if isinstance(e, Conversion):
            v = self.constante(e.expr)
            return a_char(v) if e.tipo_destino.clase == "char" else v
        if isinstance(e, Unario) and e.op in "-+~!":
            v = self.constante(e.expr)
            return {"-": plegar_binario("-", 0, v), "+": v, "~": ~v, "!": int(v == 0)}[e.op]
        if isinstance(e, Binario):
            r = plegar_binario(e.op, self.constante(e.izq), self.constante(e.der))
            if r is None:
                self.error("división entre cero en expresión constante", e)
            return r
        if isinstance(e, Ternario):
            return self.constante(e.a) if self.constante(e.cond) else self.constante(e.b)
        self.error("se requiere una expresión constante", e)

    # ---------- arreglos e inicializadores ----------
    def tipo_con_dims(self, base, dims, nodo, init):
        """int m[2][3]  ->  array(array(int,3),2).  Una primera dimensión vacía se deduce del init."""
        t = base
        for k in range(len(dims) - 1, -1, -1):
            if dims[k] is None:
                if init is None:
                    self.error(f"el arreglo '{getattr(nodo, 'nombre', '')}' necesita tamaño o inicializador", nodo)
                n = self.deducir_tamano(t, init, nodo)
            else:
                n = self.constante(dims[k])
                if n <= 0:
                    self.error(f"tamaño de arreglo inválido ({n})", dims[k])
            t = arreglo(t, n)
        return t

    def num_escalares(self, t):
        return t.tam * self.num_escalares(t.base) if t.clase == "array" else 1

    def deducir_tamano(self, t_elem, init, nodo):
        if isinstance(init, Cadena) and t_elem.clase == "char":
            return len(init.datos) + 1
        if not isinstance(init, ListaInit):
            self.error(f"inicializador inválido para el arreglo '{nodo.nombre}'", nodo)
        elems = init.elementos
        if t_elem.clase != "array" or all(isinstance(x, (ListaInit, Cadena)) for x in elems):
            return max(len(elems), 1)
        return max(-(-len(elems) // self.num_escalares(t_elem)), 1)

    def aplanar_init(self, tipo, init, base, salida):
        """Convierte un inicializador en una lista de EntradaInit que cubre todo el objeto."""
        if tipo.clase == "array":
            if isinstance(init, Cadena):
                if tipo.base.clase != "char":
                    self.error("solo los arreglos de char se inicializan con una cadena", init)
                if len(init.datos) > tipo.tam:
                    self.error("la cadena es más larga que el arreglo", init)
                for k in range(tipo.tam):
                    b = init.datos[k] if k < len(init.datos) else 0
                    salida.append(EntradaInit(base + k, 1, Num(a_char(b), linea=init.linea) if b else None))
                return
            if not isinstance(init, ListaInit):
                self.error("se esperaba una lista { ... } para inicializar el arreglo", init)
            usados = self.llenar_arreglo(tipo, init.elementos, 0, base, salida)
            if usados < len(init.elementos):
                self.error("demasiados elementos en el inicializador", init.elementos[usados])
            return
        if isinstance(init, ListaInit):  # int x = {5};
            if not init.elementos:
                init = None
            else:
                init = init.elementos[0]
                if isinstance(init, ListaInit):
                    self.error("llaves anidadas en inicializador escalar", init)
        salida.append(EntradaInit(base, tamano(tipo), init))

    def llenar_arreglo(self, tipo, elems, inicio, base, salida):
        idx = inicio
        te = tamano(tipo.base)
        for k in range(tipo.tam):
            off = base + k * te
            if idx >= len(elems):
                self.llenar_ceros(tipo.base, off, salida)
                continue
            item = elems[idx]
            if tipo.base.clase == "array" and not (
                isinstance(item, ListaInit) or (isinstance(item, Cadena) and tipo.base.base.clase == "char")
            ):
                idx = self.llenar_arreglo(tipo.base, elems, idx, off, salida)  # llaves omitidas
            else:
                self.aplanar_init(tipo.base, item, off, salida)
                idx += 1
        return idx

    def llenar_ceros(self, tipo, off, salida):
        if tipo.clase == "array":
            for k in range(tipo.tam):
                self.llenar_ceros(tipo.base, off + k * tamano(tipo.base), salida)
        else:
            salida.append(EntradaInit(off, tamano(tipo), None))

    # ---------- expresiones ----------
    @staticmethod
    def es_asignable(e):
        if e.tipo is None or e.tipo.clase == "array":
            return False
        return isinstance(e, (Ident, Indice)) or (isinstance(e, Unario) and e.op == "*")

    def requiere_valor(self, e):
        if e.tipo.clase == "void":
            self.error("una expresión de tipo void no tiene valor", e)

    def compatible(self, destino, valor, nodo, ctx="asignación"):
        vt = decaer(valor.tipo)
        if destino.clase == "array":
            self.error(f"{ctx}: no se puede asignar a un arreglo", nodo)
        if destino.clase == "ptr" and es_entero(vt) and not (isinstance(valor, Num) and valor.valor == 0):
            self.aviso(f"{ctx}: se asigna un entero a un puntero", nodo)
        elif es_entero(destino) and vt.clase == "ptr":
            self.aviso(f"{ctx}: se asigna un puntero a un entero", nodo)

    def expr(self, e):
        m = getattr(self, "e_" + type(e).__name__, None)
        if m is None:
            self.error(f"expresión no soportada: {type(e).__name__}", e)
        m(e)
        return e

    def e_Num(self, e):
        e.tipo = INT

    def e_Cadena(self, e):
        e.etiqueta = f"cadena_{len(self.cadenas)}"
        self.cadenas.append((e.etiqueta, e.datos + [0]))
        e.tipo = puntero(CHAR)

    def e_Ident(self, e):
        s = self.buscar(e.nombre)
        if s is None:
            if e.nombre in self.firmas:
                self.error(f"'{e.nombre}' es una función; falta llamarla con ( )", e)
            self.error(f"'{e.nombre}' no ha sido declarado", e)
        e.simbolo = s
        e.tipo = s.tipo

    def e_Coma(self, e):
        self.expr(e.izq)
        self.expr(e.der)
        e.tipo = decaer(e.der.tipo)

    def e_Asignacion(self, e):
        self.expr(e.destino)
        self.expr(e.valor)
        if not self.es_asignable(e.destino):
            self.error("el lado izquierdo de la asignación no es asignable", e)
        self.requiere_valor(e.valor)
        if e.op not in ("=", "+=", "-=") and not es_entero(e.destino.tipo):
            self.error(f"el operador '{e.op}' requiere operandos enteros", e)
        if e.op == "=":
            self.compatible(e.destino.tipo, e.valor, e)
        e.tipo = e.destino.tipo

    def e_IncDec(self, e):
        self.expr(e.destino)
        if not self.es_asignable(e.destino):
            self.error(f"el operando de '{e.op}' no es asignable", e)
        if not es_escalar(e.destino.tipo):
            self.error(f"'{e.op}' requiere un entero o un puntero", e)
        e.tipo = e.destino.tipo

    def e_Ternario(self, e):
        self.expr(e.cond)
        self.expr(e.a)
        self.expr(e.b)
        self.requiere_valor(e.cond)
        e.tipo = decaer(e.a.tipo)

    def e_Conversion(self, e):
        self.expr(e.expr)
        if e.tipo_destino.clase != "void":
            self.requiere_valor(e.expr)
        e.tipo = e.tipo_destino

    def e_SizeofTipo(self, e):
        self.reemplazar_por_num(e, self.constante(e))

    def e_SizeofExpr(self, e):
        self.reemplazar_por_num(e, self.constante(e))

    @staticmethod
    def reemplazar_por_num(e, valor):
        # sizeof se resuelve en compilación: el nodo pasa a comportarse como Num
        e.__class__ = Num
        e.__dict__.clear()
        e.valor = valor
        e.tipo = INT
        e.linea = e.columna = 0

    def e_Unario(self, e):
        self.expr(e.expr)
        t = e.expr.tipo
        if e.op == "*":
            if not es_puntero(t):
                self.error(f"no se puede desreferenciar un valor de tipo {t}", e)
            if decaer(t).base.clase == "void":
                self.error("no se puede desreferenciar void*", e)
            e.tipo = decaer(t).base
        elif e.op == "&":
            if not (self.es_asignable(e.expr) or t.clase == "array"):
                self.error("'&' requiere una variable o un elemento de arreglo", e)
            e.tipo = puntero(t)
        elif e.op == "!":
            self.requiere_valor(e.expr)
            e.tipo = INT
        else:  # - + ~
            if not es_entero(t):
                self.error(f"el operador '{e.op}' requiere un entero", e)
            e.tipo = INT

    def e_Binario(self, e):
        self.expr(e.izq)
        self.expr(e.der)
        self.requiere_valor(e.izq)
        self.requiere_valor(e.der)
        lt, rt = decaer(e.izq.tipo), decaer(e.der.tipo)
        lp, rp = lt.clase == "ptr", rt.clase == "ptr"
        if e.op == "+":
            if lp and rp:
                self.error("no se pueden sumar dos punteros", e)
            e.tipo = lt if lp else rt if rp else INT
        elif e.op == "-":
            if rp and not lp:
                self.error("no se puede restar un puntero a un entero", e)
            e.tipo = lt if lp and not rp else INT
        elif e.op in ("==", "!=", "<", "<=", ">", ">=", "&&", "||"):
            e.tipo = INT
        else:
            if lp or rp:
                self.error(f"el operador '{e.op}' no es válido con punteros", e)
            e.tipo = INT

    def e_Indice(self, e):
        self.expr(e.base)
        self.expr(e.indice)
        if not es_puntero(e.base.tipo) and es_puntero(e.indice.tipo):  # i[a] == a[i]
            e.base, e.indice = e.indice, e.base
        if not es_puntero(e.base.tipo):
            self.error("el valor indexado no es un arreglo ni un puntero", e)
        if not es_entero(decaer(e.indice.tipo)):
            self.error("el índice del arreglo debe ser un entero", e.indice)
        e.tipo = decaer(e.base.tipo).base
        if e.tipo.clase == "void":
            self.error("no se puede indexar void*", e)

    # ---------- printf / putchar ----------
    # El procesador no tiene pantalla: cada valor "impreso" se guarda en el arreglo
    # global __salida (al inicio de la RAM) y __n_salida cuenta cuántos se imprimieron.
    #   printf("%d %d\n", a, b)   ->   __salida[__n_salida++ & 255] = a, __salida[...] = b
    TAM_SALIDA = 256

    def traducir_salida(self, e):
        p = {"linea": e.linea, "columna": e.columna}
        if e.nombre == "printf":
            if not e.args or not isinstance(e.args[0], Cadena):
                self.error("el primer argumento de printf debe ser una cadena \"...\"", e)
            valores = e.args[1:]
        elif e.nombre == "putchar":
            if len(e.args) != 1:
                self.error("putchar espera 1 argumento", e)
            valores = e.args
        else:   # puts
            valores = []
        if not any(m == "salida" for _, m in self.avisos_clave):
            self.avisos_clave.append((e.linea, "salida"))
            self.aviso(f"{e.nombre}: el procesador no tiene pantalla; los valores impresos se guardan "
                       f"en el arreglo __salida (inicio de la memoria de datos) y __n_salida dice cuántos son", e)
        if not valores:
            if e.nombre != "putchar":
                self.aviso(f"{e.nombre} sin valores numéricos: el texto no se guarda en el procesador", e)
            nuevo = Num(0, **p)
        else:
            nuevo = None
            for v in valores:
                pos = Binario("&", IncDec("++", False, Ident("__n_salida", **p), **p),
                              Num(self.TAM_SALIDA - 1, **p), **p)
                asig = Asignacion("=", Indice(Ident("__salida", **p), pos, **p), v, **p)
                nuevo = asig if nuevo is None else Coma(nuevo, asig, **p)
        self.expr(nuevo)
        e.__class__ = nuevo.__class__     # el nodo de la llamada se convierte en las asignaciones
        e.__dict__.clear()
        e.__dict__.update(nuevo.__dict__)

    def e_Llamada(self, e):
        if e.nombre in ("printf", "putchar", "puts") and e.nombre not in self.firmas:
            return self.traducir_salida(e)
        f = self.firmas.get(e.nombre)
        if f is None:
            if self.buscar(e.nombre):
                self.error(f"'{e.nombre}' no es una función", e)
            self.error(f"la función '{e.nombre}' no ha sido declarada", e)
        if len(e.args) != len(f.params):
            self.error(f"'{e.nombre}' espera {len(f.params)} argumento(s) pero recibió {len(e.args)}", e)
        for k, (a, p) in enumerate(zip(e.args, f.params)):
            self.expr(a)
            self.requiere_valor(a)
            self.compatible(p.tipo, a, a, f"argumento {k + 1} de '{e.nombre}'")
        f.llamada = True
        e.funcion = f
        e.tipo = f.tipo_retorno

    # ---------- sentencias ----------
    def sent(self, s):
        if isinstance(s, Bloque):
            if not s.es_cuerpo_funcion:
                self.ambitos.append({})
            for x in s.sentencias:
                self.sent(x)
            if not s.es_cuerpo_funcion:
                self.ambitos.pop()
        elif isinstance(s, DeclVar):
            self.declarar_local(s)
        elif isinstance(s, SentExpr):
            self.expr(s.expr)
        elif isinstance(s, Vacia):
            pass
        elif isinstance(s, If):
            self.expr(s.cond)
            self.requiere_valor(s.cond)
            self.sent(s.entonces)
            if s.sino:
                self.sent(s.sino)
        elif isinstance(s, (While, DoWhile)):
            self.expr(s.cond)
            self.requiere_valor(s.cond)
            self.prof_ciclos += 1
            self.sent(s.cuerpo)
            self.prof_ciclos -= 1
        elif isinstance(s, For):
            self.ambitos.append({})   # las variables del for viven solo en el for
            if isinstance(s.init, Bloque):
                for d in s.init.sentencias:
                    self.sent(d)
            elif s.init:
                self.sent(s.init)
            if s.cond:
                self.expr(s.cond)
                self.requiere_valor(s.cond)
            if s.paso:
                self.expr(s.paso)
            self.prof_ciclos += 1
            self.sent(s.cuerpo)
            self.prof_ciclos -= 1
            self.ambitos.pop()
        elif isinstance(s, Return):
            f = self.func_actual
            if s.expr is not None:
                self.expr(s.expr)
                if f.tipo_retorno.clase == "void":
                    self.error(f"la función void '{f.nombre}' no puede devolver un valor", s)
                self.requiere_valor(s.expr)
            elif f.tipo_retorno.clase != "void":
                self.aviso(f"'return' sin valor en la función '{f.nombre}'", s)
        elif isinstance(s, Switch):
            self.expr(s.expr)
            self.requiere_valor(s.expr)
            if s.expr.tipo.clase not in ("int", "char"):
                self.error("la expresión del switch debe ser entera", s.expr)
            self.pila_switch.append(s)
            self.sent(s.cuerpo)
            self.pila_switch.pop()
        elif isinstance(s, Case):
            nombre = "case" if s.valor is not None else "default"
            if not self.pila_switch:
                self.error(f"'{nombre}' fuera de un switch", s)
            sw = self.pila_switch[-1]
            if s.valor is not None:
                s.valor = self.constante(s.valor)
                if any(c.valor == s.valor for c in sw.casos):
                    self.error(f"el valor {s.valor} ya aparece en otro 'case' de este switch", s)
            elif any(c.valor is None for c in sw.casos):
                self.error("el switch ya tiene un 'default'", s)
            sw.casos.append(s)
        elif isinstance(s, Break):
            if self.prof_ciclos == 0 and not self.pila_switch:
                self.error("'break' fuera de un ciclo o switch", s)
        elif isinstance(s, Continue):
            if self.prof_ciclos == 0:
                self.error("'continue' fuera de un ciclo", s)
        else:
            self.error(f"sentencia no soportada: {type(s).__name__}", s)

    def declarar_local(self, d: DeclVar):
        if d.tipo.clase == "void" and not d.dims:
            self.error(f"la variable '{d.nombre}' no puede ser de tipo void", d)
        tipo = self.tipo_con_dims(d.tipo, d.dims, d, d.init)
        sim = self.nuevo_simbolo(d.nombre, tipo, "local", d)
        if d.init is not None:
            entradas = []
            self.aplanar_init(tipo, d.init, 0, entradas)
            for en in entradas:     # el init se revisa antes de declarar la variable
                if en.expr is not None:
                    self.expr(en.expr)
                    self.requiere_valor(en.expr)
            if tipo.clase != "array" and entradas[0].expr is not None:
                self.compatible(tipo, entradas[0].expr, d)
            d.entradas_init = entradas
        self.declarar(sim, d)
        self.func_actual.locales.append(sim)
        d.simbolo = sim

    def declarar_global(self, d: DeclVar):
        if d.tipo.clase == "void" and not d.dims:
            self.error(f"la variable '{d.nombre}' no puede ser de tipo void", d)
        if d.nombre in self.firmas:
            self.error(f"'{d.nombre}' ya está declarado como función", d)
        if d.nombre in self.ambitos[0]:
            self.error(f"la variable global '{d.nombre}' ya fue declarada", d)
        tipo = self.tipo_con_dims(d.tipo, d.dims, d, d.init)
        sim = self.nuevo_simbolo(d.nombre, tipo, "global", d)
        self.ambitos[0][d.nombre] = sim
        if d.init is not None:
            entradas = []
            self.aplanar_init(tipo, d.init, 0, entradas)
            datos = []
            for en in entradas:
                x = en.expr
                if x is None:
                    datos.append((en.offset, en.tam, 0))
                elif isinstance(x, Cadena):           # char *s = "hola";
                    self.expr(x)
                    datos.append((en.offset, en.tam, x.etiqueta))
                elif isinstance(x, Unario) and x.op == "&" and isinstance(x.expr, Ident):  # int *p = &g;
                    g = self.ambitos[0].get(x.expr.nombre)
                    if g is None:
                        self.error("en un inicializador global solo se puede usar & de otra global", x)
                    datos.append((en.offset, en.tam, g.nombre))
                elif isinstance(x, Ident) and x.nombre in self.ambitos[0] and self.ambitos[0][x.nombre].tipo.clase == "array":
                    datos.append((en.offset, en.tam, x.nombre))
                else:
                    v = self.constante(x)
                    datos.append((en.offset, en.tam, a_char(v) if en.tam == 1 else v))
            sim.init = datos
        self.globales.append(sim)
        d.simbolo = sim

    # ---------- recorrido principal ----------
    def analizar(self, ast) -> ProgramaAnalizado:
        from compilador.arbol import Funcion

        self.avisos.extend(getattr(ast, "avisos", []))

        # 0) Si se usa printf/putchar, se crean las globales donde se guarda lo impreso
        if getattr(ast, "usa_salida", False):
            usadas = {getattr(d, "nombre", None) for d in ast.decls}
            if not usadas & {"__salida", "__n_salida"} and not usadas >= {"printf", "putchar", "puts"}:
                ast.decls[:0] = [
                    DeclVar("__salida", INT, [Num(self.TAM_SALIDA)], None, True),
                    DeclVar("__n_salida", INT, [], None, True),
                ]

        # 1) Registrar todas las firmas (así se puede llamar a una función definida más abajo)
        for d in ast.decls:
            if not isinstance(d, Funcion):
                continue
            params = []
            for p in d.params:
                t = p.tipo
                if p.dims:   # int a[] -> int*   ;   int m[][4] -> int (*)[4]
                    t = puntero(self.tipo_con_dims(t, p.dims[1:], p, None))
                if t.clase == "void":
                    self.error(f"el parámetro '{p.nombre}' no puede ser void", p)
                params.append(Simbolo(p.nombre, t, "param", p.linea))
            previa = self.firmas.get(d.nombre)
            if previa:
                if len(previa.params) != len(params):
                    self.error(f"la declaración de '{d.nombre}' no coincide con la anterior", d)
                if d.cuerpo and previa.definida:
                    self.error(f"la función '{d.nombre}' ya fue definida", d)
                if d.cuerpo:
                    previa.definida = True
                    previa.params = params
            else:
                self.firmas[d.nombre] = InfoFuncion(d.nombre, d.tipo_retorno, params, [], bool(d.cuerpo), False, d.linea)

        # 2) Globales y cuerpos de funciones, en el orden del archivo
        funciones = []
        for d in ast.decls:
            if isinstance(d, DeclVar):
                self.declarar_global(d)
                continue
            if d.cuerpo is None:
                continue
            firma = self.firmas[d.nombre]
            info = InfoFuncion(d.nombre, d.tipo_retorno, linea=d.linea)
            self.func_actual = info
            self.ambitos.append({})
            for p, pn in zip(firma.params, d.params):
                sim = self.nuevo_simbolo(p.nombre, p.tipo, "param", pn)
                self.declarar(sim, pn)
                info.params.append(sim)
            d.cuerpo.es_cuerpo_funcion = True
            self.sent(d.cuerpo)
            self.ambitos.pop()
            d.info = info
            funciones.append(d)

        for f in self.firmas.values():
            if f.llamada and not f.definida:
                raise ErrorCompilacion("Semántico", f"la función '{f.nombre}' se usa pero nunca se define", f.linea)
        if not (self.firmas.get("main") and self.firmas["main"].definida):
            self.aviso("no se encontró la función 'main'")

        return ProgramaAnalizado(ast, funciones, self.globales, self.cadenas, self.firmas, self.avisos)


def analizar(ast) -> ProgramaAnalizado:
    return Analizador().analizar(ast)
