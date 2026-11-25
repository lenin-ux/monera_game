"""API de puntuaciones históricas para Monera.run.

Inicia con: python monera_rank_api.py
GET /leaderboard: consulta pública (solo lectura)
POST /result: registro permitido solo desde localhost (servidor Godot)
POST /register, /login: cuentas de jugadores (devuelven un código de sesión)
POST /session: el servidor Godot verifica a quién pertenece un código
"""

from __future__ import annotations

from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from ipaddress import ip_address
from pathlib import Path
from urllib.parse import urlparse
import json
import sqlite3

from accounts import AccountError, check_session, init_accounts_schema, login, register

HOST = "0.0.0.0"  # Desarrollo local. En producción colocar detrás de un proxy HTTPS.
PORT = 9081
DB_PATH = Path(__file__).resolve().with_name("monera_scores.db")


def connect_db():
    return sqlite3.connect(DB_PATH, timeout=10)


def initialize_db():
    with connect_db() as conn:
        conn.execute("""
            CREATE TABLE IF NOT EXISTS results (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                player_name TEXT NOT NULL,
                score INTEGER NOT NULL CHECK (score >= 0),
                recorded_at TEXT NOT NULL
            )
        """)
        conn.execute("""
            CREATE INDEX IF NOT EXISTS idx_results_score
            ON results (score DESC, recorded_at ASC)
        """)
        init_accounts_schema(conn)


class RankHandler(BaseHTTPRequestHandler):
    def send_json(self, status, payload):
        encoded = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(encoded)))
        # Permite que la futura versión web consulte los resultados.
        # Solo exponemos lectura a través de GET.
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(encoded)

    def do_GET(self):
        if urlparse(self.path).path != "/leaderboard":
            return self.send_json(404, {"error": "Ruta inexistente"})

        with connect_db() as conn:
            conn.row_factory = sqlite3.Row
            records = conn.execute("""
                SELECT player_name, score, recorded_at
                FROM results
                ORDER BY score DESC, recorded_at ASC, id ASC
                LIMIT 10
            """).fetchall()

        self.send_json(200, {
            "entries": [dict(row) for row in records]
        })

    def read_json_object(self) -> dict | None:
        """Lee el cuerpo JSON. Si no es válido, responde 400 y devuelve None."""
        try:
            size = int(self.headers.get("Content-Length", "0"))
        except ValueError:
            self.send_json(400, {"error": "Longitud inválida"})
            return None

        if not 0 < size <= 4096:
            self.send_json(400, {"error": "Cuerpo inválido"})
            return None

        try:
            payload = json.loads(self.rfile.read(size))
        except (ValueError, UnicodeDecodeError):
            self.send_json(400, {"error": "JSON inválido"})
            return None

        if not isinstance(payload, dict):
            self.send_json(400, {"error": "Formato inválido"})
            return None

        return payload

    def do_POST(self):
        path = urlparse(self.path).path

        if path == "/result":
            return self.save_result()
        if path in ("/register", "/login", "/session"):
            return self.handle_account(path)

        return self.send_json(404, {"error": "Ruta inexistente"})

    def handle_account(self, path):
        payload = self.read_json_object()
        if payload is None:
            return

        conn = connect_db()
        try:
            if path == "/register":
                status = 201
                data = register(conn, payload.get("email"), payload.get("username"), payload.get("password"))
            elif path == "/login":
                status = 200
                data = login(conn, payload.get("email"), payload.get("password"))
            else:
                status = 200
                data = check_session(conn, payload.get("token"))
        except AccountError as error:
            status, data = error.status, {"error": error.message}
        finally:
            conn.close()

        self.send_json(status, data)

    def save_result(self):
        # No se aceptan puntuaciones enviadas por clientes remotos.
        if not ip_address(self.client_address[0]).is_loopback:
            return self.send_json(403, {"error": "Solo servidor local"})

        payload = self.read_json_object()
        if payload is None:
            return

        name = payload.get("player_name")
        score = payload.get("score")

        if not isinstance(name, str) or not 1 <= len(name.strip()) <= 16:
            return self.send_json(400, {"error": "Nombre inválido"})
        if type(score) is not int or not 0 < score <= 2_147_483_647:
            return self.send_json(400, {"error": "Puntuación inválida"})

        with connect_db() as conn:
            conn.execute(
                "INSERT INTO results (player_name, score, recorded_at) VALUES (?, ?, ?)",
                (name.strip(), score, datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"))
            )

        self.send_json(201, {"saved": True})


if __name__ == "__main__":
    initialize_db()
    print(f"Monera.run scores API: http://127.0.0.1:{PORT}/leaderboard")
    print(f"SQLite: {DB_PATH}")
    ThreadingHTTPServer((HOST, PORT), RankHandler).serve_forever()