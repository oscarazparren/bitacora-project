#!/usr/bin/env python3
"""Banco de punto-corte.py y de las tarifas de coste-sesiones.py. Transcripts inventados, sin red.

    python scripts/probar-punto-corte.py
"""
import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest

AQUI = os.path.dirname(os.path.abspath(__file__))
SESION = "00000000-0000-0000-0000-000000000002"


def _modulo(nombre, fichero):
    spec = importlib.util.spec_from_file_location(nombre, os.path.join(AQUI, fichero))
    modulo = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(modulo)
    return modulo


cs = _modulo("coste_sesiones", "coste-sesiones.py")


def respuesta(i, contexto, modelo="claude-sonnet-5-5"):
    return {"type": "assistant", "timestamp": f"2026-11-30T07:{i // 60:02d}:{i % 60:02d}Z",
            "message": {"id": f"m{i}", "model": modelo, "usage": {
                "input_tokens": 0, "cache_creation_input_tokens": 0,
                "cache_read_input_tokens": contexto, "output_tokens": 0}}}


def sesion(primera, quince, actual, modelo="claude-sonnet-5-5", total=40):
    """Crece de `primera` a `quince` en las 15 primeras respuestas y acaba en `actual`."""
    ctx = [primera + (quince - primera) * i // 14 for i in range(15)]
    ctx += [quince] * (total - 16) + [actual]
    return [respuesta(i, c, modelo) for i, c in enumerate(ctx)]


def correr(script, lineas, *args):
    with tempfile.TemporaryDirectory() as d:
        os.mkdir(os.path.join(d, "p"))
        with open(os.path.join(d, "p", SESION + ".jsonl"), "w", encoding="utf-8") as f:
            f.writelines(json.dumps(x) + "\n" for x in lineas)
        r = subprocess.run([sys.executable, os.path.join(AQUI, script), "--sesion", SESION,
                            "--carpeta-proyectos", d, *args], capture_output=True, text=True, encoding="utf-8")
    return r.returncode, r.stdout.strip()


class Arranque(unittest.TestCase):
    def test_en_una_sesion_normal_es_el_contexto_de_la_respuesta_15(self):
        codigo, texto = correr("punto-corte.py", sesion(100_000, 130_000, 300_000))
        self.assertEqual(codigo, 0, texto)
        self.assertIn("arranque medido en esta sesión: 130k", texto)

    def test_trabajar_fuerte_antes_de_la_respuesta_15_no_infla_el_arranque(self):
        # el caso real del 30-nov: 98k al empezar y 283k en la 15; el corte salía a 58 turnos
        codigo, texto = correr("punto-corte.py", sesion(98_000, 283_000, 381_000))
        self.assertEqual(codigo, 0, texto)
        self.assertIn("147k", texto)
        # 147000 x 4,00 / ((381000 - 147000) x 0,10) = 25,1
        self.assertIn("MÁS DE 25 TURNOS", texto)
        self.assertIn("tope", texto)

    def test_una_respuesta_sintetica_sin_uso_no_cuenta_ni_al_principio_ni_al_final(self):
        vacia = respuesta(900, 0, "<synthetic>")
        otra = respuesta(901, 0, "<synthetic>")
        codigo, texto = correr("punto-corte.py", [vacia, *sesion(100_000, 130_000, 300_000), otra])
        self.assertEqual(codigo, 0, texto)
        self.assertIn("contexto 300k", texto)
        self.assertIn("arranque medido en esta sesión: 130k", texto)

    def test_con_menos_de_16_respuestas_calla(self):
        codigo, texto = correr("punto-corte.py", sesion(100_000, 130_000, 300_000)[:15])
        self.assertEqual((codigo, texto), (1, ""))

    def test_los_otros_modelos_son_los_actuales_y_no_el_que_ya_se_usa(self):
        _, texto = correr("punto-corte.py", sesion(100_000, 130_000, 400_000, "claude-opus-5-6"))
        self.assertIn("pasando a claude-sonnet-5-6", texto)
        self.assertIn("pasando a claude-haiku-5-5", texto)
        self.assertNotIn("pasando a claude-opus-5-6", texto)

    def test_haiku_5_5_se_valora_por_el_tramo_de_su_arranque(self):
        # arranque 130k > 100k: escritura 1h a 1,00 y lectura a 0,05, igual que seguir con 300k
        codigo, texto = correr("punto-corte.py", sesion(100_000, 130_000, 300_000, "claude-haiku-5-5"))
        self.assertEqual(codigo, 0, texto)
        # 130000 x 1,00 / ((300000 - 130000) x 0,05) = 15,3
        self.assertIn("MÁS DE 15 TURNOS", texto)

    def test_en_modo_rapido_los_euros_son_los_del_modo_rapido(self):
        lineas = sesion(100_000, 130_000, 400_000, "claude-opus-5-5")
        lineas[-1]["message"]["usage"]["speed"] = "fast"
        _, texto = correr("punto-corte.py", lineas)
        self.assertIn("cada turno más aquí ≈ 0,16 $", texto)  # 400k x 0,40

    def test_un_modelo_sin_tarifa_no_da_cifras(self):
        codigo, texto = correr("punto-corte.py", sesion(100_000, 130_000, 300_000, "claude-opus-5-9"))
        self.assertEqual((codigo, texto), (1, ""))


class Tarifas(unittest.TestCase):
    # (entrada, escritura 5m, escritura 1h, lectura, salida): platform.claude.com, 21-dic-2026
    PUBLICADAS = {
        "claude-fable-5-2": (8.00, 10.00, 16.00, 0.20, 40.00),
        "claude-mythos-5-2": (8.00, 10.00, 16.00, 0.20, 40.00),
        "claude-opus-5-6": (4.00, 5.00, 8.00, 0.20, 20.00),
        "claude-sonnet-5-6": (2.00, 2.50, 4.00, 0.10, 10.00),
        "claude-opus-5-5": (4.00, 5.00, 8.00, 0.20, 20.00),
        "claude-sonnet-5-5": (2.00, 2.50, 4.00, 0.10, 10.00),
        "claude-haiku-5-5": (0.10, 0.125, 0.20, 0.01, 0.50),
        "claude-opus-5": (5.00, 6.25, 10.00, 0.50, 25.00),
        "claude-haiku-4-5-20251001": (1.00, 1.25, 2.00, 0.10, 5.00),
    }

    def test_cada_modelo_cobra_lo_suyo_y_no_lo_del_anterior(self):
        for modelo, tarifa in self.PUBLICADAS.items():
            with self.subTest(modelo):
                self.assertEqual(cs.tarifa_de(modelo, False), tarifa)

    def test_un_modelo_nuevo_no_hereda_la_tarifa_de_uno_con_nombre_parecido(self):
        for modelo in ("claude-opus-5-9", "claude-sonnet-5-9", "claude-fable-5-3", "claude-opus-5-5-mini"):
            with self.subTest(modelo):
                self.assertIsNone(cs.tarifa_de(modelo, False))
                self.assertIsNone(cs.tarifa_de(modelo, True))

    def test_modo_rapido(self):
        self.assertEqual(cs.tarifa_de("claude-opus-5-5", True), (8.00, 10.00, 16.00, 0.40, 40.00))
        self.assertEqual(cs.tarifa_de("claude-fable-5-2", True), (16.00, 20.00, 32.00, 0.40, 80.00))
        self.assertEqual(cs.tarifa_de("claude-sonnet-5-5", True), self.PUBLICADAS["claude-sonnet-5-5"])

    def test_haiku_5_5_cambia_de_precio_al_pasar_de_100k_de_prompt(self):
        larga = (0.50, 0.625, 1.00, 0.05, 2.50)
        self.assertEqual(cs.tarifa_de("claude-haiku-5-5", False, 100_000), self.PUBLICADAS["claude-haiku-5-5"])
        self.assertEqual(cs.tarifa_de("claude-haiku-5-5", False, 100_001), larga)

    def test_el_contable_suma_cada_mensaje_a_su_tramo(self):
        lineas = [respuesta(1, 100_000, "claude-haiku-5-5"), respuesta(2, 1_000_000, "claude-haiku-5-5")]
        # 100k x 0,01 + 1M x 0,05 = 0,001 + 0,05
        codigo, texto = correr("coste-sesiones.py", lineas, "--cifra")
        self.assertEqual((codigo, texto), (0, "0.05"))


if __name__ == "__main__":
    unittest.main()
