"""Export the TLS certificate presented by the backend to a local PEM file.

Development helper (Level 1). Creates the HTTPS pin file used via
``BACKEND_TLS_CA_FILE`` so the Python service can verify the ASP.NET Core
development certificate WITHOUT disabling TLS verification anywhere.

TL;DR:
    Start the ASP.NET backend, then from recommendation-service run:
        .\\.venv\\Scripts\\python.exe .\\scripts\\export_backend_cert.py
    (add --host/--port to override; defaults to localhost:7079)
"""

import argparse
import base64
import socket
import ssl
import sys
from pathlib import Path


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--host", default="localhost")
    parser.add_argument("--port", type=int, default=7079)
    parser.add_argument("--out", default="certs/aspnet-dev-cert.pem", help="Output PEM path.")
    args = parser.parse_args()

    # This context skips verification ONLY to download the certificate that
    # will itself become the trust anchor. It is never used by the application.
    context = ssl._create_unverified_context()  # dev helper only; app never uses this
    try:
        with (
            socket.create_connection((args.host, args.port), timeout=10) as raw,
            context.wrap_socket(raw, server_hostname=args.host) as tls,
        ):
            der = tls.getpeercert(binary_form=True)
    except OSError as exc:
        print(f"Could not connect to {args.host}:{args.port} over TLS: {exc}")
        return 1

    pem = (
        b"-----BEGIN CERTIFICATE-----\n" + base64.encodebytes(der) + b"-----END CERTIFICATE-----\n"
    )
    out_path = Path(args.out)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_bytes(pem)
    print(f"Saved the certificate presented by {args.host}:{args.port} to {out_path}")
    print("Set BACKEND_TLS_CA_FILE to this path in your .env.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
