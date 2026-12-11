"""Native Windows workflow. Never invokes PowerShell or changes execution policy."""

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[2]
BACKEND = ROOT / "Shopify-Backend-API"
API = BACKEND / "Shopify.Api/Shopify.Api.csproj"
INFRA = BACKEND / "Shopify.Infrastructure/Shopify.Infrastructure.csproj"
SOLUTION = BACKEND / "Shopify.sln"
RECOMMENDATIONS = BACKEND / "recommendation-service"
DATABASE = "GearixCheckoutIntegrationTest"
VENV = Path.home() / "DevTools/Environments/GearixRecommendations"


def command(name):
    """Resolve installed tools, including persistent PATH after an editor restart."""
    candidates = [shutil.which(name)]
    if os.name == "nt":
        import winreg

        for hive, key_name in (
            (winreg.HKEY_CURRENT_USER, "Environment"),
            (winreg.HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment"),
        ):
            try:
                with winreg.OpenKey(hive, key_name) as key:
                    paths = winreg.QueryValueEx(key, "Path")[0]
                for folder in os.path.expandvars(paths).split(";"):
                    for extension in (".exe", ".bat", ".cmd"):
                        candidates.append(str(Path(folder) / (name + extension)))
            except OSError:
                pass
        if name == "dotnet-ef":
            candidates.append(str(Path.home() / ".dotnet/tools/dotnet-ef.exe"))
    for value in candidates:
        if value and Path(value).is_file():
            resolved = Path(value).resolve()
            if resolved.is_relative_to(ROOT) or "temp" in [p.lower() for p in resolved.parts]:
                raise RuntimeError(f"{name} must resolve to a global installation outside projects and Temp.")
            return str(resolved)
    raise RuntimeError(f"Global {name} is unavailable. Install it normally and reopen the terminal.")


def run(args, *, cwd=ROOT, env=None, capture=False):
    result = subprocess.run([str(a) for a in args], cwd=cwd, env=env, text=True,
                            stdout=subprocess.PIPE if capture else None,
                            stderr=subprocess.PIPE if capture else None)
    if result.returncode:
        # Configuration and database connection strings are never echoed.
        raise RuntimeError(f"{Path(str(args[0])).name} failed (exit {result.returncode}).")
    return result.stdout.strip() if capture else None


def flatten(value, prefix=""):
    result = {}
    if isinstance(value, dict):
        for key, item in value.items():
            result.update(flatten(item, f"{prefix}:{key}" if prefix else key))
    elif isinstance(value, list):
        for index, item in enumerate(value):
            result.update(flatten(item, f"{prefix}:{index}"))
    else:
        result[prefix.lower()] = value
    return result


def configuration():
    import xml.etree.ElementTree as ET

    paths = [API.parent / "appsettings.json", API.parent / "appsettings.Development.json"]
    secret_id = ET.parse(API).findtext(".//UserSecretsId")
    if secret_id and os.getenv("APPDATA"):
        paths.append(Path(os.environ["APPDATA"]) / "Microsoft/UserSecrets" / secret_id / "secrets.json")
    values = {}
    for path in paths:
        if path.is_file():
            try:
                values.update(flatten(json.loads(path.read_text(encoding="utf-8-sig"))))
            except (ValueError, OSError):
                raise RuntimeError(f"Invalid JSON configuration in {path.name}; values withheld.") from None
    for key, value in os.environ.items():
        if "__" in key:
            values[key.replace("__", ":").lower()] = value
    return values


def sql_server(connection):
    """Accept a deliberately narrow Windows-auth local test connection grammar."""
    aliases = {"data source": "server", "initial catalog": "database",
               "trusted_connection": "integrated security", "trusted connection": "integrated security"}
    values = {}
    for part in str(connection or "").split(";"):
        if not part.strip():
            continue
        key, separator, value = part.partition("=")
        key = aliases.get(key.strip().lower(), key.strip().lower())
        if not separator or key in values or key not in {
            "server", "database", "integrated security", "encrypt", "trustservercertificate", "connect timeout"
        }:
            raise ValueError("Unsafe or unsupported isolated SQL configuration; values withheld.")
        values[key] = value.strip()
    if (values.get("database") != DATABASE
            or values.get("integrated security", "").lower() not in {"true", "yes", "sspi"}
            or any(values.get(k, "").lower() not in {"true", "yes"}
                   for k in ("encrypt", "trustservercertificate"))):
        raise ValueError("SQL requires the exact isolated database, Windows authentication, and encryption.")
    server = values.get("server", "")
    if not re.fullmatch(r"[.\w()-]+(?:\\[\w-]+)?(?:,\d{1,5})?", server):
        raise ValueError("Unsupported SQL server syntax.")
    host = re.split(r"[\\,]", server)[0].lower()
    if host not in {".", "(local)", "localhost", "127.0.0.1", os.getenv("COMPUTERNAME", "").lower()}:
        raise ValueError("SQL server must be local; no connection attempted.")
    return server


def assert_database(connection):
    server = sql_server(connection)
    args = [command("sqlcmd"), "-S", server, "-d", DATABASE, "-E", "-N", "-C", "-b", "-l", "5"]
    identity = run([*args, "-h", "-1", "-W", "-Q", "SET NOCOUNT ON; SELECT DB_NAME();"], capture=True)
    if identity != DATABASE:
        raise RuntimeError("SQL database identity was not confirmed; no writes permitted.")
    return args


def origin(value):
    if any(character in value for character in '%&|<>^"!\r\n'):
        raise ValueError("Invalid API origin characters.")
    uri = urlsplit(value)
    if (uri.scheme not in {"http", "https"} or not uri.hostname or uri.username or uri.password
            or uri.path not in {"", "/"} or uri.query or uri.fragment):
        raise ValueError("API URL must be an HTTP(S) origin.")
    if uri.scheme == "http" and uri.hostname not in {"localhost", "127.0.0.1", "::1", "10.0.2.2"}:
        raise ValueError("Cleartext API URLs are allowed only for local development.")
    return value.rstrip("/")


def guarded_migration(sql):
    if re.search(r"(?im)^\s*(USE\b|(?:CREATE|ALTER|DROP)\s+DATABASE\b|BACKUP\b|RESTORE\b|:|!!)", sql):
        raise ValueError("Generated migration contains forbidden database or SQLCMD operations.")
    guard = f"IF DB_NAME() <> N'{DATABASE}' THROW 51099, 'Unexpected database identity.', 1;\n"
    return "\nGO\n".join(guard + batch for batch in re.split(r"(?im)^\s*GO\s*$", sql) if batch.strip())


def recommendation_python():
    path = VENV / ("Scripts/python.exe" if os.name == "nt" else "bin/python")
    if not path.is_file():
        raise RuntimeError("Recommendation dependencies missing. Run setup --include-recommendations.")
    return str(path)


def setup(include_recommendations):
    run([command("dotnet"), "restore", SOLUTION])
    run([command("flutter"), "pub", "get", "--enforce-lockfile"])
    if include_recommendations:
        if not VENV.exists():
            run([sys.executable, "-m", "venv", VENV])
        run([recommendation_python(), "-m", "pip", "install", "--upgrade", "pip>=26.3.1"])
        run([recommendation_python(), "-m", "pip", "install", "-r", "requirements.txt", "-r", "requirements-dev.txt"], cwd=RECOMMENDATIONS)


def verify(args):
    output = ROOT / ".artifacts/windows-verification" / datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%f")
    output.mkdir(parents=True)
    results = []
    env = os.environ.copy()
    env.pop("GEARIX_CHECKOUT_TEST_CONNECTION", None)
    env["Payments__Enabled"] = "false"
    if args.run_sql_integration_tests:
        if args.confirm_database_name != DATABASE:
            raise ValueError("SQL integration requires the exact database confirmation.")
        connection = os.getenv("GEARIX_CHECKOUT_TEST_CONNECTION")
        assert_database(connection)
        env["GEARIX_CHECKOUT_TEST_CONNECTION"] = connection
    checks = [
        ("Native workflow tests", [sys.executable, "-m", "unittest", "discover", "-s", "scripts/windows", "-p", "test_native.py"], ROOT),
        ("Backend restore", [command("dotnet"), "restore", SOLUTION], ROOT),
        ("Backend Release build", [command("dotnet"), "build", SOLUTION, "-c", "Release", "--no-restore"], ROOT),
        ("Backend tests", [command("dotnet"), "test", SOLUTION, "-c", "Release", "--no-build", "--logger", "trx", "--results-directory", output], ROOT),
        ("Flutter locked restore", [command("flutter"), "pub", "get", "--enforce-lockfile"], ROOT),
        ("Dart formatting", [command("dart"), "format", "--output=none", "--set-exit-if-changed", "lib", "test"], ROOT),
        ("Flutter analysis", [command("flutter"), "analyze", "--no-pub"], ROOT),
        ("Flutter tests", [command("flutter"), "test", "--no-pub", "--machine"], ROOT),
        ("Android debug build", [command("flutter"), "build", "apk", "--debug", "--no-pub"], ROOT),
        ("Python dependency check", [recommendation_python(), "-m", "pip", "check"], RECOMMENDATIONS),
        ("Python tests", [recommendation_python(), "-m", "pytest", f"--junitxml={output / 'python.xml'}"], RECOMMENDATIONS),
    ]
    for index, (name, invocation, cwd) in enumerate(checks):
        log = output / f"{index:02d}.log"
        with log.open("w", encoding="utf-8") as stream:
            result = subprocess.run([str(v) for v in invocation], cwd=cwd, env=env, stdout=stream, stderr=subprocess.STDOUT)
        status = "Passed" if result.returncode == 0 else "Failed"
        print(f"{status}: {name} (log: {log.name})", flush=True)
        results.append({"check": name, "result": status, "exit_code": result.returncode, "log": log.name})
    (output / "checks.json").write_text(json.dumps(results, indent=2), encoding="utf-8")
    print(f"Reports: {output}\nWithout --run-sql-integration-tests, SQL tests are SKIPPED, never passed.")
    return int(any(r["result"] != "Passed" for r in results))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["doctor", "setup", "verify", "run-backend", "run-flutter", "run-recommendations", "init-database"])
    parser.add_argument("--include-recommendations", action="store_true")
    parser.add_argument("--run-sql-integration-tests", action="store_true")
    parser.add_argument("--confirm-database-name")
    parser.add_argument("--device-id")
    parser.add_argument("--api-base-url", default="http://127.0.0.1:5221")
    parser.add_argument("--web-port", type=int, default=5300)
    args = parser.parse_args()
    if args.action == "doctor":
        for name, options in [("git", ["--version"]), ("dotnet", ["--list-sdks"]), ("flutter", ["doctor", "-v"]), ("dart", ["--version"]), ("adb", ["version"]), ("java", ["--version"]), ("node", ["--version"])]:
            executable = command(name)
            print(f"{name}: {executable}", flush=True)
            run([executable, *options])
    elif args.action == "setup":
        setup(args.include_recommendations)
    elif args.action == "verify":
        return verify(args)
    elif args.action == "run-backend":
        config = configuration()
        if len(str(config.get("jwt:secretkey", "")).encode()) < 32:
            raise ValueError("Configure JWT User Secrets (minimum 32 UTF-8 bytes) before starting the API.")
        assert_database(config.get("connectionstrings:cs"))
        env = {**os.environ, "ASPNETCORE_ENVIRONMENT": "Development", "DOTNET_ENVIRONMENT": "Development"}
        run([command("dotnet"), "run", "--project", API, "--no-launch-profile", "--", "--urls", origin(args.api_base_url)], env=env)
    elif args.action == "run-flutter":
        if not args.device_id:
            run([command("flutter"), "devices"])
            raise ValueError("Select --device-id. Android emulator API: --api-base-url http://10.0.2.2:5221")
        if not re.fullmatch(r"[A-Za-z0-9_.:-]+", args.device_id):
            raise ValueError("Invalid device identifier.")
        extra = []
        if args.device_id in {"chrome", "edge", "web-server"}:
            if not 1 <= args.web_port <= 65535:
                raise ValueError("Invalid web port.")
            extra = ["--web-hostname=localhost", f"--web-port={args.web_port}"]
        run([command("flutter"), "run", "--debug", "-d", args.device_id, f"--dart-define=API_BASE_URL={origin(args.api_base_url)}", *extra])
    elif args.action == "run-recommendations":
        env = {**os.environ, "BACKEND_API_BASE_URL": origin(args.api_base_url)}
        run([recommendation_python(), "-m", "uvicorn", "app.main:app", "--host", "127.0.0.1", "--port", "8000"], cwd=RECOMMENDATIONS, env=env)
    elif args.action == "init-database":
        if args.confirm_database_name != DATABASE:
            raise ValueError("Migration application requires the exact isolated database confirmation.")
        sql_args = assert_database(configuration().get("connectionstrings:cs"))
        output = ROOT / ".artifacts/migrations"
        output.mkdir(parents=True, exist_ok=True)
        sql_file = output / "up.sql"
        run([command("dotnet-ef"), "migrations", "script", "--idempotent", "--project", INFRA, "--startup-project", API, "--output", sql_file])
        guarded = output / "guarded-up.sql"
        guarded.write_text(guarded_migration(sql_file.read_text(encoding="utf-8-sig")), encoding="utf-8")
        run([*sql_args, "-x", "-i", guarded])
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RuntimeError, ValueError) as error:
        print(f"ERROR: {error}", file=sys.stderr)
        sys.exit(1)
