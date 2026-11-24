"""
Puente entre la página (Pyodide) y el compilador.
compilar_json() siempre devuelve un JSON, aunque el compilador falle de forma inesperada.
"""
import json
import time

from compilador import compilar


def compilar_json(codigo: str, destino: str) -> str:
    inicio = time.perf_counter()
    try:
        r = compilar(codigo, destino, vhdl=True)
    except Exception as e:  # errores no previstos (los de C ya los atrapa compilar)
        mensaje = f"Error interno del compilador: {type(e).__name__}: {e}"
        r = {"ok": False, "destino": destino, "avisos": [],
             "error": {"fase": "interno", "linea": 0, "columna": 0,
                       "mensaje": mensaje, "texto": mensaje}}
    r["ms"] = round((time.perf_counter() - inicio) * 1000)
    return json.dumps(r, ensure_ascii=False)
