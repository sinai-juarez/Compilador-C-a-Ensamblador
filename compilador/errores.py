"""Error de compilación común a todas las fases."""


class ErrorCompilacion(Exception):
    def __init__(self, fase: str, mensaje: str, linea: int = 0, columna: int = 0):
        super().__init__(f"[{fase}] línea {linea}, col {columna}: {mensaje}")
        self.fase = fase
        self.mensaje = mensaje
        self.linea = linea
        self.columna = columna
