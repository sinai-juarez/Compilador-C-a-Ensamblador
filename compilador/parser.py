"""
FASE 2: ANÁLISIS SINTÁCTICO
Entrada: la lista de tokens
Salida:  el AST (árbol de sintaxis abstracta)

Parser descendente recursivo: un método por cada regla de la gramática.

Gramática (EBNF simplificada):
    programa     -> ( funcion | decl_global )* EOF
    funcion      -> tipo '*'* ID '(' params ')' ( bloque | ';' )
    params       -> 'void' | ε | param ( ',' param )*
    param        -> tipo '*'* ID ( '[' NUM? ']' )*
    declaracion  -> tipo declarador ( ',' declarador )* ';'
    declarador   -> '*'* ID ( '[' expr? ']' )* ( '=' inicializador )?
    inicializador-> expr_asig | '{' inicializador ( ',' inicializador )* ','? '}'
    bloque       -> '{' ( declaracion | sentencia )* '}'
    sentencia    -> bloque | if | while | do_while | for | return | switch
                  | 'case' expr ':' | 'default' ':'
                  | 'break' ';' | 'continue' ';' | expr ';' | ';'
    switch       -> 'switch' '(' expr ')' sentencia
    tipo         -> calificador* ( 'int' | 'char' | 'void' )?
    calificador  -> const | unsigned | signed | long | short | volatile | static

    Expresiones, de menor a mayor precedencia:
    expr         -> expr_asig ( ',' expr_asig )*
    expr_asig    -> condicional ( op_asig expr_asig )?        (asociativa a la derecha)
    condicional  -> binaria ( '?' expr ':' condicional )?
    binaria      -> ||  &&  |  ^  &  == !=  < <= > >=  << >>  + -  * / %
    unaria       -> ( - + ! ~ * & ++ -- ) unaria | '(' tipo ')' unaria
                  | 'sizeof' unaria | 'sizeof' '(' tipo ')' | postfija
    postfija     -> primaria ( '[' expr ']' | '(' args ')' | '++' | '--' )*
    primaria     -> NUM | STR | ID | '(' expr ')'
"""
from compilador.arbol import (
    Asignacion, Binario, Bloque, Break, Cadena, Case, Coma, Continue, Conversion, DeclVar,
    DoWhile, For, Funcion, Ident, If, IncDec, Indice, ListaInit, Llamada, Num, Parametro,
    Programa, Return, SentExpr, SizeofExpr, SizeofTipo, Switch, Ternario, Unario, Vacia, While,
)
from compilador.errores import ErrorCompilacion
from compilador.lexer import Token
from compilador.tipos import CHAR, INT, VOID, puntero

TIPOS_BASE = {"int": INT, "char": CHAR, "void": VOID}
CALIFICADORES = {"const", "unsigned", "signed", "long", "short", "volatile", "static"}
FUNCIONES_SALIDA = {"printf", "putchar", "puts"}

# Precedencia de los operadores binarios (mayor número = se agrupa primero)
PRECEDENCIA = {
    "||": 1, "&&": 2, "|": 3, "^": 4, "&": 5,
    "==": 6, "!=": 6, "<": 7, "<=": 7, ">": 7, ">=": 7,
    "<<": 8, ">>": 8, "+": 9, "-": 9, "*": 10, "/": 10, "%": 10,
}
OPS_ASIGNACION = {"=", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>="}


def _texto(t: Token) -> str:
    if t.tipo == "EOF":
        return "fin de archivo"
    if t.tipo == "STR":
        return '"' + "".join(map(chr, t.valor)) + '"'
    return str(t.valor)


class Parser:
    def __init__(self, tokens: list[Token]):
        self.tokens = tokens
        self.pos = 0
        self.avisos = []
        self.usa_salida = False
        self.avisado = set()

    # ---------- utilidades ----------
    def actual(self, k=0) -> Token:
        return self.tokens[min(self.pos + k, len(self.tokens) - 1)]

    def avanzar(self) -> Token:
        t = self.actual()
        self.pos += 1
        return t

    def error(self, msg, tok=None):
        tok = tok or self.actual()
        raise ErrorCompilacion("Sintáctico", msg, tok.linea, tok.columna)

    def es(self, valor, k=0) -> bool:
        t = self.actual(k)
        return t.tipo in ("OP", "KW") and t.valor == valor

    def aceptar(self, valor) -> bool:
        if self.es(valor):
            self.pos += 1
            return True
        return False

    def esperar(self, valor) -> Token:
        if not self.es(valor):
            self.error(f"se esperaba '{valor}' pero se encontró '{_texto(self.actual())}'")
        return self.avanzar()

    def esperar_id(self) -> Token:
        t = self.actual()
        if t.tipo != "ID":
            self.error(f"se esperaba un identificador pero se encontró '{_texto(t)}'")
        return self.avanzar()

    def es_tipo(self, k=0) -> bool:
        t = self.actual(k)
        return t.tipo == "KW" and (t.valor in TIPOS_BASE or t.valor in CALIFICADORES)

    def aviso_una_vez(self, clave, tok, msg):
        if clave not in self.avisado:
            self.avisado.add(clave)
            self.avisos.append((tok.linea, msg))

    def pos_de(self, tok):
        return {"linea": tok.linea, "columna": tok.columna}

    # ---------- tipos ----------
    def tipo_base(self):
        """int, char, void con calificadores opcionales: unsigned long, const char, short..."""
        inicio = self.actual()
        calif = []
        while self.actual().tipo == "KW" and self.actual().valor in CALIFICADORES:
            calif.append(self.avanzar())
        t = self.actual()
        if t.tipo == "KW" and t.valor in TIPOS_BASE:
            self.avanzar()
            base = TIPOS_BASE[t.valor]
        elif calif and any(c.valor in ("unsigned", "signed", "long", "short") for c in calif):
            base = INT          # 'unsigned x', 'long x' equivalen a int
        else:
            self.error("se esperaba un tipo (int, char, void)", t if calif else inicio)
        for c in calif:
            if c.valor == "unsigned":
                self.aviso_una_vez("unsigned", c, "'unsigned' se trata como entero con signo de 32 bits")
            elif c.valor in ("long", "short"):
                self.aviso_una_vez("long", c, f"'{c.valor}' se trata como int de 32 bits")
        return base

    def punteros(self, t):
        while self.aceptar("*"):
            t = puntero(t)
        return t

    def dimensiones(self):
        """Lee '[' n ']' ...  La primera dimensión puede ir vacía: int a[] = {...}"""
        dims = []
        while self.es("["):
            tok = self.avanzar()
            if self.es("]"):
                if dims:
                    self.error("solo la primera dimensión del arreglo puede omitirse", tok)
                dims.append(None)
            else:
                dims.append(self.condicional())
            self.esperar("]")
        return dims

    # ---------- nivel superior ----------
    def programa(self) -> Programa:
        decls = []
        while self.actual().tipo != "EOF":
            if not self.es_tipo():
                self.error(f"se esperaba una declaración o función, se encontró '{_texto(self.actual())}'")
            base = self.tipo_base()
            tipo = self.punteros(base)
            nombre = self.esperar_id()
            if self.es("("):
                decls.append(self.funcion(tipo, nombre))
            else:
                decls.extend(self.resto_declaracion(base, tipo, nombre, es_global=True))
        return Programa(decls)

    def funcion(self, tipo_ret, nombre_tok) -> Funcion:
        self.esperar("(")
        params = []
        if self.es("void") and self.es(")", 1):
            self.avanzar()
        elif not self.es(")"):
            while True:
                t = self.punteros(self.tipo_base())
                nom = self.esperar_id()
                dims = self.dimensiones()
                params.append(Parametro(nom.valor, t, dims, **self.pos_de(nom)))
                if not self.aceptar(","):
                    break
        self.esperar(")")
        cuerpo = None
        if self.es("{"):
            cuerpo = self.bloque()
        else:
            self.esperar(";")
        return Funcion(nombre_tok.valor, tipo_ret, params, cuerpo, **self.pos_de(nombre_tok))

    def resto_declaracion(self, base, tipo, nombre_tok, es_global):
        decls = []
        while True:
            dims = self.dimensiones()
            init = self.inicializador() if self.aceptar("=") else None
            decls.append(DeclVar(nombre_tok.valor, tipo, dims, init, es_global, **self.pos_de(nombre_tok)))
            if not self.aceptar(","):
                break
            tipo = self.punteros(base)
            nombre_tok = self.esperar_id()
        self.esperar(";")
        return decls

    def inicializador(self):
        if self.es("{"):
            tok = self.avanzar()
            elementos = []
            while not self.es("}"):
                elementos.append(self.inicializador())
                if not self.aceptar(","):
                    break
            self.esperar("}")
            return ListaInit(elementos, **self.pos_de(tok))
        return self.expr_asig()

    # ---------- sentencias ----------
    def bloque(self) -> Bloque:
        tok = self.esperar("{")
        sentencias = []
        while not self.es("}"):
            if self.actual().tipo == "EOF":
                self.error("falta '}' para cerrar el bloque", tok)
            sentencias.extend(self.sentencia_o_declaracion())
        self.esperar("}")
        return Bloque(sentencias, **self.pos_de(tok))

    def declaracion_local(self):
        base = self.tipo_base()
        tipo = self.punteros(base)
        nombre = self.esperar_id()
        return self.resto_declaracion(base, tipo, nombre, es_global=False)

    def sentencia_o_declaracion(self) -> list:
        if self.es_tipo():
            return self.declaracion_local()
        return [self.sentencia()]

    def sentencia(self):
        tok = self.actual()
        p = self.pos_de(tok)
        if self.es("{"):
            return self.bloque()
        if self.aceptar(";"):
            return Vacia(**p)
        if self.aceptar("if"):
            self.esperar("(")
            cond = self.expr()
            self.esperar(")")
            entonces = self.sentencia()
            sino = self.sentencia() if self.aceptar("else") else None
            return If(cond, entonces, sino, **p)
        if self.aceptar("while"):
            self.esperar("(")
            cond = self.expr()
            self.esperar(")")
            return While(cond, self.sentencia(), **p)
        if self.aceptar("do"):
            cuerpo = self.sentencia()
            self.esperar("while")
            self.esperar("(")
            cond = self.expr()
            self.esperar(")")
            self.esperar(";")
            return DoWhile(cuerpo, cond, **p)
        if self.aceptar("for"):
            self.esperar("(")
            if self.es_tipo():
                init = Bloque(self.declaracion_local(), **p)
            elif self.aceptar(";"):
                init = None
            else:
                init = SentExpr(self.expr(), **p)
                self.esperar(";")
            cond = None if self.es(";") else self.expr()
            self.esperar(";")
            paso = None if self.es(")") else self.expr()
            self.esperar(")")
            return For(init, cond, paso, self.sentencia(), **p)
        if self.aceptar("switch"):
            self.esperar("(")
            e = self.expr()
            self.esperar(")")
            return Switch(e, self.sentencia(), **p)
        if self.aceptar("case"):
            v = self.condicional()
            self.esperar(":")
            return Case(v, **p)
        if self.aceptar("default"):
            self.esperar(":")
            return Case(None, **p)
        if self.aceptar("return"):
            e = None if self.es(";") else self.expr()
            self.esperar(";")
            return Return(e, **p)
        if self.aceptar("break"):
            self.esperar(";")
            return Break(**p)
        if self.aceptar("continue"):
            self.esperar(";")
            return Continue(**p)
        if self.es("else"):
            self.error("'else' sin un 'if' correspondiente")
        e = self.expr()
        self.esperar(";")
        return SentExpr(e, **p)

    # ---------- expresiones ----------
    def expr(self):
        e = self.expr_asig()
        while self.es(","):
            tok = self.avanzar()
            e = Coma(e, self.expr_asig(), **self.pos_de(tok))
        return e

    def expr_asig(self):
        izq = self.condicional()
        t = self.actual()
        if t.tipo == "OP" and t.valor in OPS_ASIGNACION:
            self.avanzar()
            return Asignacion(t.valor, izq, self.expr_asig(), **self.pos_de(t))
        return izq

    def condicional(self):
        cond = self.binaria(1)
        if self.es("?"):
            tok = self.avanzar()
            a = self.expr()
            self.esperar(":")
            b = self.condicional()
            return Ternario(cond, a, b, **self.pos_de(tok))
        return cond

    def binaria(self, prec_min):
        """Precedence climbing: agrupa según la tabla PRECEDENCIA (asociativos a la izquierda)."""
        izq = self.unaria()
        while True:
            t = self.actual()
            prec = PRECEDENCIA.get(t.valor) if t.tipo == "OP" else None
            if prec is None or prec < prec_min:
                return izq
            self.avanzar()
            der = self.binaria(prec + 1)
            izq = Binario(t.valor, izq, der, **self.pos_de(t))

    def unaria(self):
        t = self.actual()
        p = self.pos_de(t)
        if t.tipo == "OP":
            if t.valor in ("++", "--"):
                self.avanzar()
                return IncDec(t.valor, True, self.unaria(), **p)
            if t.valor in ("-", "+", "!", "~", "*", "&"):
                self.avanzar()
                return Unario(t.valor, self.unaria(), **p)
            if t.valor == "(" and self.es_tipo(1):  # conversión (int) x
                self.avanzar()
                tipo = self.punteros(self.tipo_base())
                self.esperar(")")
                return Conversion(tipo, self.unaria(), **p)
        if self.aceptar("sizeof"):
            if self.es("(") and self.es_tipo(1):
                self.avanzar()
                tipo = self.punteros(self.tipo_base())
                dims = self.dimensiones()
                self.esperar(")")
                return SizeofTipo(tipo, dims, **p)
            return SizeofExpr(self.unaria(), **p)
        return self.postfija()

    def postfija(self):
        e = self.primaria()
        while True:
            t = self.actual()
            if self.es("["):
                self.avanzar()
                idx = self.expr()
                self.esperar("]")
                e = Indice(e, idx, **self.pos_de(t))
            elif self.es("("):
                if not isinstance(e, Ident):
                    self.error("solo se pueden llamar funciones por su nombre", t)
                self.avanzar()
                args = []
                if not self.es(")"):
                    args.append(self.expr_asig())
                    while self.aceptar(","):
                        args.append(self.expr_asig())
                self.esperar(")")
                if e.nombre in FUNCIONES_SALIDA:
                    self.usa_salida = True
                e = Llamada(e.nombre, args, linea=e.linea, columna=e.columna)
            elif self.es("++") or self.es("--"):
                self.avanzar()
                e = IncDec(t.valor, False, e, **self.pos_de(t))
            else:
                return e

    def primaria(self):
        t = self.avanzar()
        p = self.pos_de(t)
        if t.tipo == "NUM":
            return Num(t.valor, **p)
        if t.tipo == "STR":
            return Cadena(list(t.valor), **p)
        if t.tipo == "ID":
            return Ident(t.valor, **p)
        if t.tipo == "OP" and t.valor == "(":
            e = self.expr()
            self.esperar(")")
            return e
        self.error(f"expresión inesperada: '{_texto(t)}'", t)


def parse(tokens: list[Token]) -> Programa:
    p = Parser(tokens)
    prog = p.programa()
    prog.avisos = p.avisos
    prog.usa_salida = p.usa_salida
    return prog
