#!/usr/bin/env python3
"""Comprueba que toda clave usada con L("...") existe en Localizable.xcstrings.

La clave es el texto en español. Se ignoran los comentarios del código para no
confundir los ejemplos de la documentación con claves reales.
"""
import json
import re
import sys
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
CATALOGO = RAIZ / "AppStore/Localizable.xcstrings"
IDIOMAS = ("es", "en")


def sin_comentarios(texto: str) -> str:
    salida = []
    i = 0
    en_cadena = False
    while i < len(texto):
        c = texto[i]
        if en_cadena:
            salida.append(c)
            if c == "\\" and i + 1 < len(texto):
                salida.append(texto[i + 1])
                i += 2
                continue
            if c == '"':
                en_cadena = False
            i += 1
            continue
        if c == '"':
            en_cadena = True
            salida.append(c)
            i += 1
            continue
        if texto.startswith("//", i):
            fin = texto.find("\n", i)
            if fin == -1:
                break
            salida.append("\n")
            i = fin + 1
            continue
        if texto.startswith("/*", i):
            fin = texto.find("*/", i + 2)
            if fin == -1:
                break
            i = fin + 2
            continue
        salida.append(c)
        i += 1
    return "".join(salida)


def unescape_swift(s: str) -> str:
    out = []
    i = 0
    while i < len(s):
        if s[i] == "\\" and i + 1 < len(s):
            nxt = s[i + 1]
            if nxt == "n":
                out.append("\n")
            elif nxt == "r":
                out.append("\r")
            elif nxt == "t":
                out.append("\t")
            elif nxt == '"':
                out.append('"')
            elif nxt == "\\":
                out.append("\\")
            else:
                out.append(nxt)
            i += 2
        else:
            out.append(s[i])
            i += 1
    return "".join(out)


def claves_usadas() -> set[str]:
    claves = set()
    for archivo in sorted(RAIZ.glob("*.swift")):
        texto = sin_comentarios(archivo.read_text(encoding="utf-8"))
        for raw in re.findall(r'(?<![A-Za-z0-9_])L\(\s*"((?:[^"\\]|\\.)*)"', texto):
            claves.add(unescape_swift(raw))
    return claves


_FMT_RE = re.compile(r"%(?:\d+\$)?[+\-# 0]*(?:\d+)?(?:\.\d+)?(?:hh|h|ll|l|q|L|z|t|j)?[@dDuUxXoOfeEgGcCsSpaAF%]")


def cargar_catalogo() -> dict[str, dict[str, str]]:
    datos = json.loads(CATALOGO.read_text(encoding="utf-8"))
    entradas = datos.get("strings", {})
    tablas: dict[str, dict[str, str]] = {idioma: {} for idioma in IDIOMAS}
    for clave, info in entradas.items():
        locs = info.get("localizations", {})
        for idioma in IDIOMAS:
            unit = locs.get(idioma, {}).get("stringUnit", {})
            if unit.get("state") == "translated" and isinstance(unit.get("value"), str):
                tablas[idioma][clave] = unit["value"]
    return tablas


def especificadores(texto: str) -> list[str]:
    return [m for m in _FMT_RE.findall(texto) if m != "%%"]


def main() -> int:
    usadas = claves_usadas()
    if not usadas:
        print("No se ha encontrado ninguna clave L(...).")
        return 1

    if not CATALOGO.exists():
        print(f"Falta el catálogo: {CATALOGO}")
        return 1

    problemas = 0
    print(f"{len(usadas)} claves usadas en el código (Localizable.xcstrings).")
    tablas = cargar_catalogo()
    for idioma in IDIOMAS:
        pares = tablas[idioma]
        definidas = set(pares)
        faltan = sorted(usadas - definidas)
        sobran = sorted(definidas - usadas)
        errores_idioma = len(faltan) + len(sobran)
        problemas += errores_idioma
        if faltan:
            print(f"  FALTAN en {idioma}: {len(faltan)}")
            for clave in faltan:
                print(f"    {clave}")
        if sobran:
            print(f"  SIN USAR en {idioma}: {len(sobran)}")
            for clave in sobran:
                print(f"    {clave}")
        if not errores_idioma:
            print(f"  ok    {idioma}: todas traducidas y sin huérfanas")

    # Comprobar paridad de especificadores de formato entre es y en.
    desajustes = []
    for clave in sorted(set(tablas["es"]) & set(tablas["en"])):
        f_es = especificadores(tablas["es"][clave])
        f_en = especificadores(tablas["en"][clave])
        if f_es != f_en:
            desajustes.append((clave, f_es, f_en))
    if desajustes:
        problemas += len(desajustes)
        print(f"  DESAJUSTES de formato es/en: {len(desajustes)}")
        for clave, f_es, f_en in desajustes:
            print(f"    {clave}: es={f_es} en={f_en}")
    else:
        print("  ok    formatos es/en: coherentes")
    return 1 if problemas else 0


if __name__ == "__main__":
    sys.exit(main())
