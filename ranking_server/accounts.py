"""Cuentas de jugadores de Monera.run: registro, inicio de sesión y sesiones.

Las cuentas viven en la tabla `jugadores` (modelo de datos del equipo, con
los campos de login agregados) y los códigos de sesión en `sesiones`.
Solo usa la biblioteca estándar de Python.
"""

from __future__ import annotations

import hashlib
import hmac
import re
import secrets
import sqlite3
from datetime import datetime, timedelta, timezone
from functools import lru_cache

SESSION_HOURS = 24
PBKDF2_ITERATIONS = 200_000
SALT_BYTES = 16
TIME_FORMAT = "%Y-%m-%dT%H:%M:%SZ"

EMAIL_RE = re.compile(r"[^@\s]+@[^@\s]+\.[^@\s]+")
USERNAME_RE = re.compile(r"[A-Za-z0-9_]{3,16}")
PASSWORD_MIN = 8
PASSWORD_MAX = 128

MSG_FORMAT = "Formato inválido"
MSG_EMAIL = "Correo no válido"
MSG_EMAIL_TAKEN = "Ese correo ya está registrado"
MSG_USERNAME = "El usuario debe tener de 3 a 16 letras, números o _"
MSG_USERNAME_TAKEN = "Ese nombre de usuario ya existe"
MSG_PASSWORD_SHORT = "La contraseña debe tener al menos 8 caracteres"
MSG_PASSWORD_LONG = "La contraseña no puede tener más de 128 caracteres"
MSG_BAD_LOGIN = "Correo o contraseña incorrectos"
MSG_BAD_SESSION = "Sesión no válida"


class AccountError(Exception):
    """Error con código HTTP y mensaje para mostrar al jugador."""

    def __init__(self, status: int, message: str):
        super().__init__(message)
        self.status = status
        self.message = message


def init_accounts_schema(conn: sqlite3.Connection) -> None:
    conn.execute("""
        CREATE TABLE IF NOT EXISTS jugadores (
            id_jugador      INTEGER PRIMARY KEY AUTOINCREMENT,
            alias           TEXT NOT NULL UNIQUE COLLATE NOCASE,
            correo          TEXT NOT NULL UNIQUE COLLATE NOCASE,
            contrasena_hash TEXT NOT NULL,
            fecha_registro  TEXT NOT NULL
        )
    """)
    conn.execute("""
        CREATE TABLE IF NOT EXISTS sesiones (
            token          TEXT PRIMARY KEY,
            id_jugador     INTEGER NOT NULL REFERENCES jugadores(id_jugador),
            fecha_creacion TEXT NOT NULL,
            fecha_vence    TEXT NOT NULL
        )
    """)
    conn.commit()


# CONTRASEÑAS

def hash_password(password: str) -> str:
    salt = secrets.token_bytes(SALT_BYTES)
    digest = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, PBKDF2_ITERATIONS)
    return "pbkdf2_sha256$%d$%s$%s" % (PBKDF2_ITERATIONS, salt.hex(), digest.hex())


def verify_password(password: str, stored: str) -> bool:
    try:
        algorithm, iterations, salt_hex, hash_hex = stored.split("$")
        if algorithm != "pbkdf2_sha256":
            return False
        digest = hashlib.pbkdf2_hmac(
            "sha256", password.encode("utf-8"), bytes.fromhex(salt_hex), int(iterations)
        )
    except (ValueError, TypeError):
        return False
    return hmac.compare_digest(digest.hex(), hash_hex)


@lru_cache(maxsize=1)
def _dummy_hash() -> str:
    # Se compara contra este hash cuando el correo no existe, para que
    # la respuesta no revele qué correos están registrados.
    return hash_password(secrets.token_urlsafe(16))


# AUXILIARES

def _now(now: datetime | None) -> datetime:
    return now if now is not None else datetime.now(timezone.utc)


def _fmt(moment: datetime) -> str:
    return moment.astimezone(timezone.utc).strftime(TIME_FORMAT)


def _normalize_email(email: str) -> str:
    return email.strip().lower()


def _validate_registration(email: str, username: str, password: str) -> None:
    if not 3 <= len(email) <= 254 or not EMAIL_RE.fullmatch(email):
        raise AccountError(400, MSG_EMAIL)
    if not USERNAME_RE.fullmatch(username):
        raise AccountError(400, MSG_USERNAME)
    if len(password) < PASSWORD_MIN:
        raise AccountError(400, MSG_PASSWORD_SHORT)
    if len(password) > PASSWORD_MAX:
        raise AccountError(400, MSG_PASSWORD_LONG)


def _create_session(conn: sqlite3.Connection, id_jugador: int, now: datetime) -> str:
    token = secrets.token_urlsafe(32)
    conn.execute(
        "INSERT INTO sesiones (token, id_jugador, fecha_creacion, fecha_vence) VALUES (?, ?, ?, ?)",
        (token, id_jugador, _fmt(now), _fmt(now + timedelta(hours=SESSION_HOURS))),
    )
    return token


# OPERACIONES PÚBLICAS

def register(conn: sqlite3.Connection, email: object, username: object, password: object,
             now: datetime | None = None) -> dict:
    if not all(isinstance(value, str) for value in (email, username, password)):
        raise AccountError(400, MSG_FORMAT)

    email = _normalize_email(email)
    _validate_registration(email, username, password)
    now = _now(now)

    if conn.execute("SELECT 1 FROM jugadores WHERE correo = ?", (email,)).fetchone():
        raise AccountError(409, MSG_EMAIL_TAKEN)
    if conn.execute("SELECT 1 FROM jugadores WHERE alias = ?", (username,)).fetchone():
        raise AccountError(409, MSG_USERNAME_TAKEN)

    try:
        with conn:
            cursor = conn.execute(
                "INSERT INTO jugadores (alias, correo, contrasena_hash, fecha_registro) VALUES (?, ?, ?, ?)",
                (username, email, hash_password(password), _fmt(now)),
            )
            token = _create_session(conn, cursor.lastrowid, now)
    except sqlite3.IntegrityError as error:
        # Dos registros simultáneos con el mismo correo o alias.
        message = MSG_EMAIL_TAKEN if "correo" in str(error) else MSG_USERNAME_TAKEN
        raise AccountError(409, message) from None

    return {"token": token, "username": username}


def login(conn: sqlite3.Connection, email: object, password: object,
          now: datetime | None = None) -> dict:
    if not isinstance(email, str) or not isinstance(password, str):
        raise AccountError(400, MSG_FORMAT)

    now = _now(now)
    row = conn.execute(
        "SELECT id_jugador, alias, contrasena_hash FROM jugadores WHERE correo = ?",
        (_normalize_email(email),),
    ).fetchone()

    password_ok = verify_password(password, row[2] if row else _dummy_hash())
    if row is None or not password_ok:
        raise AccountError(401, MSG_BAD_LOGIN)

    with conn:
        conn.execute("DELETE FROM sesiones WHERE fecha_vence <= ?", (_fmt(now),))
        token = _create_session(conn, row[0], now)

    return {"token": token, "username": row[1]}


def check_session(conn: sqlite3.Connection, token: object,
                  now: datetime | None = None) -> dict:
    if not isinstance(token, str) or not token:
        raise AccountError(401, MSG_BAD_SESSION)

    row = conn.execute(
        """
        SELECT j.alias
        FROM sesiones s
        JOIN jugadores j ON j.id_jugador = s.id_jugador
        WHERE s.token = ? AND s.fecha_vence > ?
        """,
        (token, _fmt(_now(now))),
    ).fetchone()

    if row is None:
        raise AccountError(401, MSG_BAD_SESSION)

    return {"username": row[0]}
