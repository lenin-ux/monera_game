"""Pruebas de la lógica de cuentas (tablas jugadores y sesiones).

Ejecutar dentro de ranking_server/: python3 -m unittest -v test_accounts
"""

import sqlite3
import unittest
from datetime import datetime, timedelta, timezone

import accounts
from accounts import AccountError

T0 = datetime(2026, 11, 24, 12, 0, 0, tzinfo=timezone.utc)
CORREO = "Correo no válido"
USUARIO = "El usuario debe tener de 3 a 16 letras, números o _"


class AccountsTest(unittest.TestCase):
    def setUp(self):
        self.conn = sqlite3.connect(":memory:")
        accounts.init_accounts_schema(self.conn)
        self.cuenta = accounts.register(self.conn, "  Ana@Mail.com ", "Ana_1", "secreta123", now=T0)

    def tearDown(self):
        self.conn.close()

    def assertAccountError(self, status, message, fn, *args, **kwargs):
        with self.assertRaises(AccountError) as ctx:
            fn(self.conn, *args, **kwargs)
        self.assertEqual((ctx.exception.status, ctx.exception.message), (status, message))

    def test_registro_devuelve_token_y_alias(self):
        self.assertEqual(self.cuenta["username"], "Ana_1")
        self.assertGreaterEqual(len(self.cuenta["token"]), 40)
        (correo,) = self.conn.execute("SELECT correo FROM jugadores").fetchone()
        self.assertEqual(correo, "ana@mail.com")

    def test_contrasena_no_se_guarda_en_texto_plano(self):
        (guardado,) = self.conn.execute("SELECT contrasena_hash FROM jugadores").fetchone()
        self.assertTrue(guardado.startswith("pbkdf2_sha256$200000$"))
        self.assertNotIn("secreta123", guardado)

    def test_correo_duplicado_409(self):
        self.assertAccountError(409, "Ese correo ya está registrado",
                                accounts.register, "ANA@mail.com", "Otro", "secreta123")

    def test_alias_duplicado_409_sin_distinguir_mayusculas(self):
        self.assertAccountError(409, "Ese nombre de usuario ya existe",
                                accounts.register, "otro@mail.com", "ana_1", "secreta123")

    def test_validaciones_400(self):
        casos = [
            ("sin-arroba.com", "Pepe", "secreta123", CORREO),
            ("a@b", "Pepe", "secreta123", CORREO),
            ("a b@c.com", "Pepe", "secreta123", CORREO),
            ("a@@c.com", "Pepe", "secreta123", CORREO),
            ("a" * 250 + "@c.com", "Pepe", "secreta123", CORREO),
            ("p@c.com", "ab", "secreta123", USUARIO),
            ("p@c.com", "x" * 17, "secreta123", USUARIO),
            ("p@c.com", "con espacio", "secreta123", USUARIO),
            ("p@c.com", "ñandú", "secreta123", USUARIO),
            ("p@c.com", "Pepe", "1234567", "La contraseña debe tener al menos 8 caracteres"),
            ("p@c.com", "Pepe", "x" * 129, "La contraseña no puede tener más de 128 caracteres"),
        ]
        for correo, alias, clave, mensaje in casos:
            with self.subTest(correo=correo[:20], alias=alias):
                self.assertAccountError(400, mensaje, accounts.register, correo, alias, clave)

    def test_tipos_incorrectos_400(self):
        self.assertAccountError(400, "Formato inválido", accounts.register, None, "Pepe", "secreta123")
        self.assertAccountError(400, "Formato inválido", accounts.register, "p@c.com", 5, "secreta123")
        self.assertAccountError(400, "Formato inválido", accounts.login, 123, "secreta123")

    def test_login_ignora_mayusculas_y_espacios_del_correo(self):
        self.assertEqual(accounts.login(self.conn, " ANA@MAIL.COM", "secreta123")["username"], "Ana_1")

    def test_login_incorrecto_mismo_mensaje(self):
        msg = "Correo o contraseña incorrectos"
        self.assertAccountError(401, msg, accounts.login, "ana@mail.com", "otra-clave")
        self.assertAccountError(401, msg, accounts.login, "nadie@mail.com", "secreta123")

    def test_contrasena_con_espacios_y_tildes(self):
        accounts.register(self.conn, "luz@mail.com", "Luz", "  contraseña ñ  ")
        self.assertEqual(accounts.login(self.conn, "luz@mail.com", "  contraseña ñ  ")["username"], "Luz")
        self.assertAccountError(401, "Correo o contraseña incorrectos",
                                accounts.login, "luz@mail.com", "contraseña ñ")

    def test_check_session_valida(self):
        self.assertEqual(accounts.check_session(self.conn, self.cuenta["token"], now=T0)["username"], "Ana_1")

    def test_check_session_vencida(self):
        despues = T0 + timedelta(hours=24, seconds=1)
        self.assertAccountError(401, "Sesión no válida",
                                accounts.check_session, self.cuenta["token"], now=despues)

    def test_check_session_inventada_o_tipo_incorrecto(self):
        for token in ("abc", "", None, 42):
            with self.subTest(token=token):
                self.assertAccountError(401, "Sesión no válida", accounts.check_session, token)

    def test_login_borra_sesiones_vencidas(self):
        despues = T0 + timedelta(hours=25)
        accounts.login(self.conn, "ana@mail.com", "secreta123", now=despues)
        limite = despues.strftime("%Y-%m-%dT%H:%M:%SZ")
        (vencidas,) = self.conn.execute(
            "SELECT COUNT(*) FROM sesiones WHERE fecha_vence <= ?", (limite,)).fetchone()
        self.assertEqual(vencidas, 0)


if __name__ == "__main__":
    unittest.main()
