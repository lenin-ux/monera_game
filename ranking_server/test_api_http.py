"""Pruebas HTTP de la API: rutas de cuentas y rutas existentes.

Ejecutar dentro de ranking_server/: python3 -m unittest -v test_api_http
"""

import gc
import json
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from http.server import ThreadingHTTPServer
from pathlib import Path

import monera_rank_api as api


class ApiHttpTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        api.DB_PATH = Path(cls.tmp.name) / "test.db"
        api.initialize_db()
        api.RankHandler.log_message = lambda *args: None
        cls.server = ThreadingHTTPServer(("127.0.0.1", 0), api.RankHandler)
        cls.base = "http://127.0.0.1:%d" % cls.server.server_address[1]
        threading.Thread(target=cls.server.serve_forever, daemon=True).start()

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.server.server_close()
        # Las rutas existentes no cierran su conexión SQLite; en Windows el
        # archivo queda bloqueado hasta que el recolector la libera.
        gc.collect()
        cls.tmp.cleanup()

    def post(self, path, body):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        req = urllib.request.Request(self.base + path, data=data, method="POST",
                                     headers={"Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req) as r:
                return r.status, json.loads(r.read())
        except urllib.error.HTTPError as e:
            return e.code, json.loads(e.read())

    def test_flujo_registro_login_session(self):
        s, d = self.post("/register", {"email": "flujo@mail.com", "username": "Flujo", "password": "secreta123"})
        self.assertEqual((s, d["username"]), (201, "Flujo"))
        s, d = self.post("/login", {"email": "flujo@mail.com", "password": "secreta123"})
        self.assertEqual((s, d["username"]), (200, "Flujo"))
        s, d = self.post("/session", {"token": d["token"]})
        self.assertEqual((s, d), (200, {"username": "Flujo"}))

    def test_http_duplicado_409(self):
        self.post("/register", {"email": "dup@mail.com", "username": "Dup", "password": "secreta123"})
        s, d = self.post("/register", {"email": "otro@mail.com", "username": "DUP", "password": "secreta123"})
        self.assertEqual((s, d), (409, {"error": "Ese nombre de usuario ya existe"}))

    def test_http_login_incorrecto_401(self):
        s, d = self.post("/login", {"email": "nadie@mail.com", "password": "secreta123"})
        self.assertEqual((s, d), (401, {"error": "Correo o contraseña incorrectos"}))

    def test_http_session_invalida_401(self):
        self.assertEqual(self.post("/session", {"token": "inventado"}), (401, {"error": "Sesión no válida"}))

    def test_http_cuerpo_no_json_400(self):
        self.assertEqual(self.post("/login", b"no es json"), (400, {"error": "JSON inválido"}))

    def test_http_tipos_incorrectos_400(self):
        s, d = self.post("/register", {"email": 5, "username": "Pepe", "password": "secreta123"})
        self.assertEqual((s, d), (400, {"error": "Formato inválido"}))
        s, d = self.post("/login", ["lista"])
        self.assertEqual((s, d), (400, {"error": "Formato inválido"}))

    def test_result_y_leaderboard_siguen_funcionando(self):
        self.assertEqual(self.post("/result", {"player_name": "Flujo", "score": 100}), (201, {"saved": True}))
        with urllib.request.urlopen(self.base + "/leaderboard") as r:
            self.assertEqual(r.status, 200)
            self.assertIn("entries", json.loads(r.read()))


if __name__ == "__main__":
    unittest.main()
