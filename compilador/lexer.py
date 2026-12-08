"""
FASE 1: ANÁLISIS LÉXICO
Entrada: el código fuente en C (str)
Salida:  la lista de tokens (list[Token])

Ejemplo:  int x = 5;  ->  KW(int) ID(x) OP(=) NUM(5) OP(;) EOF

Tipos de token:
  KW   palabra reservada      int, if, while ...
  ID   identificador          x, suma, main
  NUM  número entero          10, 0x1F, 'a' (los caracteres se vuelven su código ASCII)
  STR  cadena "..."           valor = lista de bytes
  OP   operador o signo       + == ; { ...
  EOF  fin del archivo
"""
from dataclasses import dataclass

from compilador.errores import ErrorCompilacion


@dataclass
class Token:
    tipo: str      # 'KW', 'ID', 'NUM', 'STR', 'OP', 'EOF'
    valor: object  # el texto del token (int si es NUM, list[int] si es STR)
    linea: int
    columna: int


PALABRAS_RESERVADAS = {
    "int", "char", "void",
    "if", "else", "while", "for", "do",
    "return", "break", "continue", "sizeof",
    "switch", "case", "default",
    # calificadores de tipo: el parser los acepta (todos los enteros son de 32 bits)
    "const", "unsigned", "signed", "long", "short", "volatile", "static",
}

# Primero los más largos (máximo munch): así "<=" no se lee como "<" y "=".
OPERADORES = [
    "<<=", ">>=",
    "==", "!=", "<=", ">=", "&&", "||", "++", "--", "<<", ">>",
    "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=",
    "+", "-", "*", "/", "%", "=", "<", ">", "!", "~", "&", "|", "^",
    "(", ")", "{", "}", "[", "]", ";", ",", "?", ":",
]

ESCAPES = {"n": 10, "t": 9, "r": 13, "0": 0, "\\": 92, "'": 39, '"': 34, "a": 7, "b": 8}


def tokenize(codigo: str, avisos: list | None = None) -> list[Token]:
    """Convierte el código en tokens. Las advertencias se agregan a `avisos`."""
    tokens: list[Token] = []
    macros: dict[str, "Macro"] = {}

    def definir_macro(texto, l0):
        m = _leer_macro(texto, l0)
        macros[m.nombre] = m

    i = 0
    linea = 1
    columna = 1
    n = len(codigo)

    def ver(k=0):
        return codigo[i + k] if i + k < n else ""

    def avanzar():
        nonlocal i, linea, columna
        c = codigo[i]
        i += 1
        if c == "\n":
            linea += 1
            columna = 1
        else:
            columna += 1
        return c

    def error(msg, l=None, c=None):
        raise ErrorCompilacion("Léxico", msg, l or linea, c or columna)

    def leer_escape():
        avanzar()  # la barra '\'
        c = avanzar() if i < n else ""
        if c == "x":
            h = ""
            while ver() and ver() in "0123456789abcdefABCDEF":
                h += avanzar()
            if not h:
                error("secuencia de escape \\x inválida")
            return int(h, 16) & 0xFF
        if c in ESCAPES:
            return ESCAPES[c]
        error(f"secuencia de escape desconocida '\\{c}'")

    while i < n:
        c = ver()

        # 1. Espacios y saltos de línea
        if c.isspace():
            avanzar()
            continue

        # 2. Comentarios
        if codigo.startswith("//", i):
            while i < n and ver() != "\n":
                avanzar()
            continue
        if codigo.startswith("/*", i):
            l0, c0 = linea, columna
            avanzar(); avanzar()
            while i < n and not codigo.startswith("*/", i):
                avanzar()
            if i >= n:
                error("comentario /* sin cerrar", l0, c0)
            avanzar(); avanzar()
            continue

        # Directivas del preprocesador: #define se guarda como macro, las demás se ignoran
        if c == "#" and codigo[codigo.rfind("\n", 0, i) + 1:i].strip() == "":
            l0 = linea
            texto = ""
            while i < n and ver() != "\n":
                if ver() == "\\" and ver(1) == "\n":   # línea continuada con '\'
                    avanzar(); avanzar()
                    texto += " "
                    continue
                texto += avanzar()
            directiva = texto[1:].strip()
            if directiva.startswith("define"):
                definir_macro(directiva[6:], l0)
            elif directiva.startswith("include"):
                pass   # stdio.h, stdlib.h...: printf/putchar ya los conoce el compilador
            elif avisos is not None:
                avisos.append((l0, f"directiva ignorada: {texto.strip()}"))
            continue

        l0, c0 = linea, columna

        # 3. Números: decimal, hexadecimal (0x..) y octal (0..)
        if c.isdigit():
            texto = ""
            if c == "0" and ver(1) in ("x", "X"):
                texto = avanzar() + avanzar()
                while ver() and ver() in "0123456789abcdefABCDEF":
                    texto += avanzar()
                if len(texto) == 2:
                    error("número hexadecimal inválido", l0, c0)
                valor = int(texto, 16)
            else:
                while ver().isdigit():
                    texto += avanzar()
                valor = int(texto, 8) if len(texto) > 1 and texto[0] == "0" else int(texto)
            while ver() and ver() in "uUlL":  # sufijos 10u, 10L se ignoran
                avanzar()
            if ver().isalpha() or ver() == "_":
                error(f"número mal formado '{texto}{ver()}'", l0, c0)
            # Ajuste a entero de 32 bits con signo
            valor &= 0xFFFFFFFF
            if valor >= 0x80000000:
                valor -= 0x100000000
            tokens.append(Token("NUM", valor, l0, c0))
            continue

        # 4. Identificadores y palabras reservadas
        if c.isalpha() or c == "_":
            texto = ""
            while ver() and (ver().isalnum() or ver() == "_"):
                texto += avanzar()
            tipo = "KW" if texto in PALABRAS_RESERVADAS else "ID"
            tokens.append(Token(tipo, texto, l0, c0))
            continue

        # Literal de carácter 'a' -> número
        if c == "'":
            avanzar()
            if ver() == "\\":
                v = leer_escape()
            elif ver() in ("", "'", "\n"):
                error("literal de carácter vacío", l0, c0)
            else:
                v = ord(avanzar()) & 0xFF
            if ver() != "'":
                error("literal de carácter sin cerrar", l0, c0)
            avanzar()
            tokens.append(Token("NUM", v, l0, c0))
            continue

        # Literal de cadena "..." -> lista de bytes
        if c == '"':
            avanzar()
            datos = []
            while ver() != '"':
                if ver() in ("", "\n"):
                    error("cadena sin cerrar", l0, c0)
                if ver() == "\\":
                    datos.append(leer_escape())
                else:
                    datos.append(ord(avanzar()) & 0xFF)
            avanzar()
            if tokens and tokens[-1].tipo == "STR":  # "ab" "cd" -> "abcd"
                tokens[-1].valor.extend(datos)
            else:
                tokens.append(Token("STR", datos, l0, c0))
            continue

        # 5. Operadores
        for op in OPERADORES:
            if codigo.startswith(op, i):
                for _ in op:
                    avanzar()
                tokens.append(Token("OP", op, l0, c0))
                break
        else:
            # 6. Nada coincidió
            error(f"carácter inesperado '{c}'")

    tokens.append(Token("EOF", None, linea, columna))
    return expandir_macros(tokens, macros) if macros else tokens


# ---------------- Preprocesador: #define ----------------
@dataclass
class Macro:
    nombre: str
    params: list | None     # None = macro de objeto (#define N 10)
    cuerpo: list            # tokens del cuerpo


def _leer_macro(texto: str, linea: int) -> Macro:
    """'N 10'  o  'MAX(a, b) ((a) > (b) ? (a) : (b))'"""
    texto = texto.strip()
    k = 0
    while k < len(texto) and (texto[k].isalnum() or texto[k] == "_"):
        k += 1
    nombre = texto[:k]
    if not nombre or not (nombre[0].isalpha() or nombre[0] == "_"):
        raise ErrorCompilacion("Léxico", "#define sin nombre válido", linea, 1)
    params = None
    resto = texto[k:]
    if resto.startswith("("):        # macro con parámetros: el '(' va pegado al nombre
        cierre = resto.find(")")
        if cierre < 0:
            raise ErrorCompilacion("Léxico", f"falta ')' en #define {nombre}", linea, 1)
        params = [p.strip() for p in resto[1:cierre].split(",") if p.strip()]
        resto = resto[cierre + 1:]
    cuerpo = tokenize(resto)[:-1]    # sin el EOF
    for t in cuerpo:
        t.linea, t.columna = linea, 1
    return Macro(nombre, params, cuerpo)


def _copiar(t: Token, linea, columna) -> Token:
    return Token(t.tipo, list(t.valor) if t.tipo == "STR" else t.valor, linea, columna)


def expandir_macros(tokens: list[Token], macros: dict, activas=frozenset()) -> list[Token]:
    """Sustituye cada uso de una macro por su cuerpo (y vuelve a expandir el resultado)."""
    salida = []
    i = 0
    while i < len(tokens):
        t = tokens[i]
        m = macros.get(t.valor) if t.tipo == "ID" and t.valor not in activas else None
        if m is None:
            salida.append(t)
            i += 1
            continue
        if m.params is None:
            cuerpo = [_copiar(x, t.linea, t.columna) for x in m.cuerpo]
            i += 1
        else:
            if not (i + 1 < len(tokens) and tokens[i + 1].tipo == "OP" and tokens[i + 1].valor == "("):
                salida.append(t)      # nombre de macro sin '(' : se deja igual
                i += 1
                continue
            # Juntar los argumentos separados por comas de primer nivel
            args, actual, nivel = [], [], 0
            i += 2
            while True:
                if i >= len(tokens) or tokens[i].tipo == "EOF":
                    raise ErrorCompilacion("Léxico", f"falta ')' al usar la macro {m.nombre}", t.linea, t.columna)
                x = tokens[i]
                i += 1
                if x.tipo == "OP" and x.valor in ("(", "[", "{"):
                    nivel += 1
                elif x.tipo == "OP" and x.valor in (")", "]", "}"):
                    if nivel == 0:
                        break
                    nivel -= 1
                elif x.tipo == "OP" and x.valor == "," and nivel == 0:
                    args.append(actual)
                    actual = []
                    continue
                actual.append(x)
            if actual or args:
                args.append(actual)
            if len(args) != len(m.params):
                raise ErrorCompilacion("Léxico", f"la macro {m.nombre} espera {len(m.params)} argumento(s) "
                                       f"pero recibió {len(args)}", t.linea, t.columna)
            sustituto = dict(zip(m.params, args))
            cuerpo = []
            for x in m.cuerpo:
                if x.tipo == "ID" and x.valor in sustituto:
                    cuerpo.extend(_copiar(y, y.linea, y.columna) for y in sustituto[x.valor])
                else:
                    cuerpo.append(_copiar(x, t.linea, t.columna))
        salida.extend(expandir_macros(cuerpo, macros, activas | {m.nombre}))
    return salida


if __name__ == "__main__":
    with open("ejemplos/prueba1.c") as f:
        for tok in tokenize(f.read()):
            print(tok)
