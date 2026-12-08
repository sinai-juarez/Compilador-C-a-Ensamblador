"""
Nodos del AST (árbol de sintaxis abstracta).

Todos los nodos guardan linea/columna para los mensajes de error.
El análisis semántico anota las expresiones con `tipo` (y los
identificadores con `simbolo`).
"""
from dataclasses import dataclass, field
from typing import Any

from compilador.tipos import Tipo


@dataclass
class Nodo:
    linea: int = field(default=0, kw_only=True)
    columna: int = field(default=0, kw_only=True)


# ---------------- Nivel superior ----------------
@dataclass
class Parametro(Nodo):
    nombre: str
    tipo: Tipo
    dims: list            # dimensiones si se declaró como arreglo: int a[] -> [None]


@dataclass
class Funcion(Nodo):
    nombre: str
    tipo_retorno: Tipo
    params: list          # list[Parametro]
    cuerpo: "Bloque | None"   # None si solo es un prototipo
    info: Any = None      # lo llena el semántico (símbolos locales)


@dataclass
class DeclVar(Nodo):
    nombre: str
    tipo: Tipo            # tipo base (+ punteros); las dimensiones van en dims
    dims: list            # list[Expr | None]
    init: Any             # Expr, ListaInit o None
    es_global: bool = False
    simbolo: Any = None
    entradas_init: Any = None  # inicializador aplanado (lo llena el semántico)


@dataclass
class Programa(Nodo):
    decls: list
    avisos: list = field(default_factory=list)   # avisos del parser (linea, mensaje)
    usa_salida: bool = False   # hay llamadas a printf/putchar


# ---------------- Sentencias ----------------
@dataclass
class Bloque(Nodo):
    sentencias: list
    es_cuerpo_funcion: bool = False


@dataclass
class If(Nodo):
    cond: Any
    entonces: Any
    sino: Any = None


@dataclass
class While(Nodo):
    cond: Any
    cuerpo: Any


@dataclass
class DoWhile(Nodo):
    cuerpo: Any
    cond: Any


@dataclass
class For(Nodo):
    init: Any       # Bloque de declaraciones, SentExpr o None
    cond: Any
    paso: Any
    cuerpo: Any


@dataclass
class Return(Nodo):
    expr: Any = None


@dataclass
class Break(Nodo):
    pass


@dataclass
class Continue(Nodo):
    pass


@dataclass
class Switch(Nodo):
    expr: Any
    cuerpo: Any
    casos: list = field(default_factory=list)   # list[Case] (lo llena el semántico)


@dataclass
class Case(Nodo):         # 'case 3:' o 'default:' (valor None)
    valor: Any = None
    etiqueta: str = ""


@dataclass
class SentExpr(Nodo):
    expr: Any


@dataclass
class Vacia(Nodo):
    pass


# ---------------- Expresiones ----------------
@dataclass
class Expr(Nodo):
    tipo: Any = field(default=None, kw_only=True)


@dataclass
class Num(Expr):
    valor: int


@dataclass
class Cadena(Expr):
    datos: list            # bytes
    etiqueta: str = ""


@dataclass
class Ident(Expr):
    nombre: str
    simbolo: Any = None


@dataclass
class Binario(Expr):
    op: str
    izq: Any
    der: Any


@dataclass
class Unario(Expr):
    op: str                # - + ! ~ * &
    expr: Any


@dataclass
class Asignacion(Expr):
    op: str                # = += -= ...
    destino: Any
    valor: Any


@dataclass
class IncDec(Expr):
    op: str                # ++ o --
    prefijo: bool
    destino: Any


@dataclass
class Llamada(Expr):
    nombre: str
    args: list
    funcion: Any = None


@dataclass
class Indice(Expr):
    base: Any
    indice: Any


@dataclass
class Ternario(Expr):
    cond: Any
    a: Any
    b: Any


@dataclass
class Conversion(Expr):   # (int) x
    tipo_destino: Tipo
    expr: Any


@dataclass
class SizeofTipo(Expr):
    tipo_medido: Tipo
    dims: list


@dataclass
class SizeofExpr(Expr):
    expr: Any


@dataclass
class Coma(Expr):
    izq: Any
    der: Any


@dataclass
class ListaInit(Nodo):    # { 1, 2, 3 }
    elementos: list


# ---------------- Impresión del árbol ----------------
_OCULTOS = {"linea", "columna", "simbolo", "funcion", "info", "entradas_init", "etiqueta"}


def imprimir_arbol(nodo, nivel=0) -> str:
    """Devuelve el AST como texto con sangría (para depurar y para la página web)."""
    pad = "  " * nivel
    if isinstance(nodo, list):
        return "".join(imprimir_arbol(x, nivel) for x in nodo)
    if not isinstance(nodo, Nodo):
        return f"{pad}{nodo!r}\n"
    simples, hijos = [], []
    for nombre, valor in vars(nodo).items():
        if nombre in _OCULTOS or valor is None or valor is False:
            continue
        if nombre == "tipo" and isinstance(nodo, Expr):
            continue
        if isinstance(valor, (Nodo, list)) and not (isinstance(valor, list) and all(isinstance(v, int) for v in valor) and valor):
            if isinstance(valor, list) and not valor:
                continue
            hijos.append((nombre, valor))
        else:
            if isinstance(valor, list):
                valor = '"' + "".join(chr(b) for b in valor).encode("unicode_escape").decode() + '"'
            simples.append(f"{nombre}={valor}")
    tipo = getattr(nodo, "tipo", None) if isinstance(nodo, Expr) else None
    extra = f"  : {tipo}" if tipo is not None else ""
    out = f"{pad}{type(nodo).__name__}({', '.join(simples)}){extra}\n"
    for nombre, valor in hijos:
        out += f"{pad}  .{nombre}:\n" + imprimir_arbol(valor, nivel + 2)
    return out
