#!/usr/bin/env python3
"""Punto de corte de una sesión: a partir de cuántos turnos de trabajo PENDIENTE sale a cuenta
cortar y abrir chat nuevo. Lo llama hooks/userpromptsubmit-contexto.sh; también se puede correr a mano.

    python scripts/punto-corte.py --sesion <id>

POR QUÉ EXISTE (5-oct-2026, Oscar, con razón): el aviso del hook decía «es buen momento para
cortar» al pasar de ~200k tokens, sin cuentas, y las sesiones lo repetían. Resultado: 16 chats en
un mismo repo, cada uno pagando su arranque y su relectura. Comparar UN turno contra el arranque
tampoco sirve (casi siempre gana seguir), y hablar del ahorro acumulado sin saber cuánto trabajo
queda tampoco. La cuenta correcta compara el TRAMO QUE QUEDA:

    seguir:  N turnos × contexto_actual × lectura_caché
    cortar:  arranque × escritura_caché_1h  +  N turnos × arranque × lectura_caché

(el crecimiento del contexto turno a turno es el mismo en los dos lados y se cancela). Igualando:

    N* = arranque × escritura_1h / (contexto_actual × lectura − arranque × lectura)

Si quedan más de N* turnos, cortar ahorra; si quedan menos, seguir es más barato.

ARRANQUE MEDIDO, CON TOPE: es el contexto de esta misma sesión en su respuesta número 15, cuando
ya leyó CLAUDE.md, la bitácora y los documentos (el primer turno solo lo infravalora), pero sin
pasar de 1,5 veces el de su primera respuesta. El tope es del 30-nov-2026: una sesión que ya
estaba implementando en la respuesta 15 empezó en 98k y marcaba 283k, y el corte salía a 58
turnos en vez de 25. Medido ese día en 236 sesiones del PC viejo: la respuesta 15 es 1,45 veces
la primera en la mediana, así que el tope deja como estaban a las normales.

Con otro modelo al cortar, el arranque se paga a la tarifa del modelo nuevo y el seguir a la del
actual: el corte es el único momento en que cambiar de modelo no añade peaje.

Precios: las tablas de coste-sesiones.py (única fuente). Sin tarifa conocida -> no imprime
nada y sale con 1 (un número inventado es peor que ninguno).
"""
import argparse
import importlib.util
import json
import os
import sys

AQUI = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("coste_sesiones", os.path.join(AQUI, "coste-sesiones.py"))
cs = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(cs)

RESPUESTA_ARRANQUE = 15
TOPE_ARRANQUE = 1.5  # veces el contexto de la primera respuesta
OTROS = ("claude-sonnet-5-6", "claude-opus-5-6", "claude-haiku-5-5")


def contextos(transcript):
    """[(modelo, contexto, en modo rápido)] por respuesta con uso registrado, sin repetir id de mensaje."""
    vistos, filas = set(), []
    with open(transcript, encoding="utf-8") as f:
        for linea in f:
            try:
                obj = json.loads(linea)
            except json.JSONDecodeError:
                continue
            msg = obj.get("message") or {}
            u = msg.get("usage")
            if not u or msg.get("id") in vistos:
                continue
            vistos.add(msg.get("id"))
            ctx = u.get("input_tokens", 0) + u.get("cache_creation_input_tokens", 0) + u.get("cache_read_input_tokens", 0)
            # los mensajes sintéticos de Claude Code no son peticiones a la API y vienen a cero
            if ctx and msg.get("model") != "<synthetic>":
                filas.append((msg.get("model") or "", ctx, u.get("speed") == "fast"))
    return filas


def euros(x):
    return f"{x:.2f}".replace(".", ",") + " $"


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--sesion", required=True)
    ap.add_argument("--carpeta-proyectos", default=os.path.expanduser("~/.claude/projects"))
    a = ap.parse_args()

    ruta = None
    for d in os.listdir(a.carpeta_proyectos):
        p = os.path.join(a.carpeta_proyectos, d, a.sesion + ".jsonl")
        if os.path.isfile(p):
            ruta = p
            break
    if not ruta:
        return 1
    filas = contextos(ruta)
    if len(filas) < RESPUESTA_ARRANQUE + 1:
        return 1
    modelo, actual, veloz = filas[-1]
    medido = filas[RESPUESTA_ARRANQUE - 1][1]
    arranque = min(medido, int(filas[0][1] * TOPE_ARRANQUE))
    aqui = cs.tarifa_de(modelo, veloz, actual)
    nuevo = cs.tarifa_de(modelo, veloz, arranque)
    if not aqui or not nuevo or actual <= arranque:
        return 1

    turno_aqui = actual * aqui[3] / 1e6
    ahorro = turno_aqui - arranque * nuevo[3] / 1e6
    if ahorro <= 0:
        return 1
    origen = f"arranque medido en esta sesión: {arranque // 1000}k"
    if arranque < medido:
        origen = (f"arranque estimado: {arranque // 1000}k, con tope de {str(TOPE_ARRANQUE).replace('.', ',')} veces "
                  f"la primera respuesta; en la {RESPUESTA_ARRANQUE} ya iban {medido // 1000}k de trabajo")
    partes = [
        f"contexto {actual // 1000}k con {modelo}: cada turno más aquí ≈ {euros(turno_aqui)}",
        f"abrir chat nuevo con el mismo modelo ≈ {euros(arranque * nuevo[2] / 1e6)} de arranque "
        f"({origen}) y luego ≈ {euros(arranque * nuevo[3] / 1e6)} por turno",
        f"CORTAR SOLO COMPENSA SI QUEDAN MÁS DE {round(arranque * nuevo[2] / 1e6 / ahorro)} TURNOS "
        "de trabajo en este repo",
    ]
    for otro in OTROS:
        if cs.sin_fecha(modelo) == otro:
            continue
        to = cs.tarifa_de(otro, False, arranque)
        ahorro_otro = turno_aqui - arranque * to[3] / 1e6
        if ahorro_otro > 0:
            partes.append(f"cortando y pasando a {otro}: compensa a partir de "
                          f"{round(arranque * to[2] / 1e6 / ahorro_otro)} turnos")
    print("; ".join(partes) + ".")
    return 0


if __name__ == "__main__":
    sys.exit(main())
