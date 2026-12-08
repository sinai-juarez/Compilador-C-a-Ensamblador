"""
Tipos del subconjunto de C soportado:
  int    4 bytes con signo
  char   1 byte con signo
  void
  T*     puntero (4 bytes)
  T[n]   arreglo (puede tener varias dimensiones: int m[3][4])
"""
from dataclasses import dataclass


@dataclass(frozen=True)
class Tipo:
    clase: str                 # 'int', 'char', 'void', 'ptr', 'array'
    base: "Tipo | None" = None  # a qué apunta (ptr) o tipo de elemento (array)
    tam: int = 0               # número de elementos (array)

    def __str__(self):
        if self.clase == "ptr":
            return f"{self.base}*"
        if self.clase == "array":
            return f"{self.base}[{self.tam}]"
        return self.clase


INT = Tipo("int")
CHAR = Tipo("char")
VOID = Tipo("void")


def puntero(t: Tipo) -> Tipo:
    return Tipo("ptr", t)


def arreglo(t: Tipo, n: int) -> Tipo:
    return Tipo("array", t, n)


def tamano(t: Tipo) -> int:
    """sizeof del tipo en bytes."""
    if t.clase in ("int", "ptr"):
        return 4
    if t.clase == "char":
        return 1
    if t.clase == "array":
        return tamano(t.base) * t.tam
    return 0


def alineacion(t: Tipo) -> int:
    if t.clase == "array":
        return alineacion(t.base)
    return 1 if t.clase == "char" else 4


def es_entero(t: Tipo) -> bool:
    return t.clase in ("int", "char")


def es_puntero(t: Tipo) -> bool:
    """Puntero o arreglo (un arreglo se usa como puntero a su primer elemento)."""
    return t.clase in ("ptr", "array")


def es_escalar(t: Tipo) -> bool:
    return t.clase in ("int", "char", "ptr")


def decaer(t: Tipo) -> Tipo:
    """Un arreglo usado como valor se convierte en puntero a su primer elemento."""
    return puntero(t.base) if t.clase == "array" else t
