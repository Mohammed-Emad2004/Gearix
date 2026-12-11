"""Regression checks for boundaries that must fail before SQL or SDK execution."""

import unittest
from unittest.mock import patch

import gearix


class SafetyTests(unittest.TestCase):
    def test_local_encrypted_windows_auth_connection(self):
        self.assertEqual(gearix.sql_server(
            f"Server=.;Database={gearix.DATABASE};Integrated Security=True;Encrypt=True;TrustServerCertificate=True"
        ), ".")

    def test_unsafe_database_connections_never_launch_sqlcmd(self):
        safe = f"Server=.;Database={gearix.DATABASE};Integrated Security=True;Encrypt=True;TrustServerCertificate=True"
        connections = [
            safe.replace(gearix.DATABASE, "Shopify"),
            safe.replace("Server=.", "Server=remote.invalid"),
            safe.replace("Encrypt=True", "Encrypt=False"),
            safe.replace("Encrypt=True", "Encrypt=SSPI"),
            safe.replace("Integrated Security=True", "User ID=sa;Password=secret"),
            safe + ";AttachDbFilename=C:\\data\\test.mdf",
            safe + ";Failover Partner=remote.invalid",
            safe + ";Database=Shopify",
            safe + ";ApplicationIntent=ReadOnly",
            safe.replace("Server=.", 'Server=.;!! calc.exe'),
        ]
        with patch.object(gearix, "run") as execute:
            for connection in connections:
                with self.subTest(connection=connection), self.assertRaises(ValueError):
                    gearix.assert_database(connection)
            execute.assert_not_called()

    def test_wrong_runtime_database_identity_never_permits_writes(self):
        safe = f"Server=.;Database={gearix.DATABASE};Integrated Security=True;Encrypt=True;TrustServerCertificate=True"
        with patch.object(gearix, "command", return_value="sqlcmd.exe"), patch.object(gearix, "run", return_value="Shopify"):
            with self.assertRaises(RuntimeError):
                gearix.assert_database(safe)

    def test_rejects_database_and_sqlcmd_migration_operations(self):
        for sql in ("USE Shopify", "DROP DATABASE x", "CREATE DATABASE x", "ALTER DATABASE x", "RESTORE DATABASE x", ":r other.sql", "!! calc.exe"):
            with self.subTest(sql=sql), self.assertRaises(ValueError):
                gearix.guarded_migration(sql)

    def test_guards_every_migration_batch(self):
        sql = gearix.guarded_migration("CREATE TABLE [Example] ([Id] int);\nGO\nSELECT 1;\nGO")
        for batch in sql.split("\nGO\n"):
            self.assertTrue(batch.startswith("IF DB_NAME()"))
            self.assertIn(gearix.DATABASE, batch)

    def test_api_urls_reject_credentials_remote_http_and_shell_syntax(self):
        for value in ("http://remote.invalid", "https://user:secret@example.com", "https://example.com/path", "https://example.com?key=secret", "file:///data", 'https://example.com&calc.exe', 'https://example.com/%PATH%'):
            with self.subTest(value=value), self.assertRaises(ValueError):
                gearix.origin(value)
        self.assertEqual(gearix.origin("http://10.0.2.2:5221/"), "http://10.0.2.2:5221")


if __name__ == "__main__":
    unittest.main()
