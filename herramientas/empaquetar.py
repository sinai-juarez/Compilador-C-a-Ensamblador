"""
Copia el compilador (archivos .py y plantillas .vhd) y los ejemplos .c a data/*.json,
para que la página los cargue en Pyodide.

Uso (desde WEB/):
    python3 herramientas/empaquetar.py            # origen por defecto: ..
    python3 herramientas/empaquetar.py --origen /ruta/a/Proyecto_Arq
"""
import argparse
import glob
import json
import os

WEB = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))


def _leer(ruta):
    with open(ruta, encoding="utf-8") as f:
        return f.read()


def empaquetar_compilador(raiz: str) -> dict:
    paquete = {}
    base = os.path.join(raiz, "compilador")
    for dirpath, dirnames, filenames in os.walk(base):
        dirnames[:] = sorted(d for d in dirnames if d != "__pycache__")
        for nombre in sorted(filenames):
            if nombre.endswith((".py", ".vhd")):
                ruta = os.path.join(dirpath, nombre)
                clave = os.path.relpath(ruta, raiz).replace(os.sep, "/")
                paquete[clave] = _leer(ruta)
    return paquete


def empaquetar_ejemplos(raiz: str) -> dict:
    ejemplos = {}
    for carpeta in ("ejemplos", os.path.join("pruebas", "programas")):
        for ruta in sorted(glob.glob(os.path.join(raiz, carpeta, "*.c"))):
            ejemplos[os.path.basename(ruta)] = _leer(ruta)
    return ejemplos


def _escribir(nombre, datos):
    os.makedirs(os.path.join(WEB, "data"), exist_ok=True)
    ruta = os.path.join(WEB, "data", nombre)
    with open(ruta, "w", encoding="utf-8") as f:
        json.dump(datos, f, ensure_ascii=False)
    print(f"generado data/{nombre} ({len(datos)} archivos)")


def main():
    ap = argparse.ArgumentParser(description=__doc__.strip().splitlines()[0])
    ap.add_argument("--origen", default=os.path.join(WEB, ".."),
                    help="carpeta que contiene compilador/, ejemplos/ y pruebas/programas/")
    args = ap.parse_args()
    raiz = os.path.abspath(args.origen)
    _escribir("compilador.json", empaquetar_compilador(raiz))
    _escribir("ejemplos.json", empaquetar_ejemplos(raiz))


if __name__ == "__main__":
    main()
