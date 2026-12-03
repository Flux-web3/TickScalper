#!/usr/bin/env python3
"""Issue per-account offline TickScalper licence files signed with the owner RSA key."""
from __future__ import annotations
import argparse
from datetime import datetime, timezone
from getpass import getpass
from pathlib import Path
import sys
import uuid
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa

KEY_ID = "TS-RSA-01"
COMPANY = "Tickmill"
SERVER = "Tickmill-Demo"
PRODUCTS = {"STR01", "STR02", "E0_TEST", "E3_OBSERVER"}
FORMAT = "TICKSCALPER_LICENSE_V1"

def parse_utc(value: str) -> int:
    text = value.strip()
    if text.endswith("Z"):
        text = text[:-1] + "+00:00"
    dt = datetime.fromisoformat(text)
    if dt.tzinfo is None or dt.utcoffset() is None:
        raise ValueError("Times must include a UTC timezone, e.g. 2026-12-31T23:59:59Z")
    return int(dt.astimezone(timezone.utc).timestamp())

def cryptoapi_public_blob(public_key: rsa.RSAPublicKey) -> bytes:
    numbers = public_key.public_numbers()
    if public_key.key_size != 3072 or numbers.e != 65537:
        raise ValueError("TickScalper v1 requires RSA-3072 with exponent 65537")
    modulus_be = numbers.n.to_bytes(384, "big")
    return (bytes((0x06, 0x02, 0x00, 0x00))
            + (0x00002400).to_bytes(4, "little")
            + (0x31415352).to_bytes(4, "little")
            + (3072).to_bytes(4, "little")
            + numbers.e.to_bytes(4, "little")
            + modulus_be[::-1])

def load_private_key(path: Path, password: str):
    key = serialization.load_pem_private_key(path.read_bytes(), password=password.encode("utf-8"))
    if not isinstance(key, rsa.RSAPrivateKey):
        raise ValueError("The supplied key is not an RSA private key")
    cryptoapi_public_blob(key.public_key())
    return key

def canonical_payload(account_login: int, products: list[str], valid_from: int, expires: int) -> bytes:
    if account_login <= 0:
        raise ValueError("Account login must be a positive MT5 login number")
    if not products or len(set(products)) != len(products) or any(p not in PRODUCTS for p in products):
        raise ValueError("Products must be unique values from: " + ", ".join(sorted(PRODUCTS)))
    if valid_from <= 0 or expires <= valid_from:
        raise ValueError("Expiry must be later than the validity start")
    fields = [
        ("format", FORMAT), ("key_id", KEY_ID), ("license_id", str(uuid.uuid4())),
        ("account_login", str(account_login)), ("company", COMPANY), ("server", SERVER),
        ("account_mode", "DEMO"), ("products", ",".join(products)),
        ("valid_from_epoch", str(valid_from)), ("expires_at_epoch", str(expires)),
    ]
    return "\n".join(f"{k}={v}" for k, v in fields).encode("ascii")

def issue(private_key_path: Path, account_login: int, products: list[str],
          valid_from: int, expires: int, out_dir: Path, password: str) -> tuple[Path, Path]:
    key = load_private_key(private_key_path, password)
    payload = canonical_payload(account_login, products, valid_from, expires)
    signature_be = key.sign(payload, padding.PKCS1v15(), hashes.SHA256())
    if len(signature_be) != 384:
        raise ValueError("Unexpected RSA signature size")
    out_dir.mkdir(parents=True, exist_ok=True)
    lic_path, sig_path = out_dir / "license.lic", out_dir / "license.sig"
    lic_path.write_bytes(payload)
    sig_path.write_bytes(signature_be[::-1])
    return lic_path, sig_path

def generate_keypair(private_key_path: Path, public_blob_path: Path) -> None:
    key = rsa.generate_private_key(public_exponent=65537, key_size=3072)
    password = getpass("New private-key passphrase: ")
    confirm = getpass("Repeat passphrase: ")
    if not password or password != confirm:
        raise ValueError("Passphrases were empty or did not match")
    private_key_path.parent.mkdir(parents=True, exist_ok=True)
    private_key_path.write_bytes(key.private_bytes(
        serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
        serialization.BestAvailableEncryption(password.encode("utf-8"))))
    public_blob_path.parent.mkdir(parents=True, exist_ok=True)
    public_blob_path.write_text(cryptoapi_public_blob(key.public_key()).hex().upper() + "\n", encoding="ascii")
    print("New key created. Embed the public blob in STR1_LocalLicense.mqh and rebuild once.")
    print("Never put the private key in Git, the EA package, or a tester's files.")

def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    init = sub.add_parser("keygen", help="Generate a replacement key pair (requires one EA rebuild)")
    init.add_argument("--private-key", type=Path, required=True)
    init.add_argument("--public-blob", type=Path, required=True)
    cmd = sub.add_parser("issue", help="Issue one per-account licence without rebuilding the EA")
    cmd.add_argument("--private-key", type=Path, required=True)
    cmd.add_argument("--account-login", type=int, required=True)
    cmd.add_argument("--products", default="STR01,STR02")
    cmd.add_argument("--valid-from", default=datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z"))
    cmd.add_argument("--expires-at", required=True, help="UTC ISO-8601, e.g. 2027-01-31T23:59:59Z")
    cmd.add_argument("--output-dir", type=Path, required=True)
    args = parser.parse_args()
    try:
        if args.command == "keygen":
            generate_keypair(args.private_key, args.public_blob)
            return 0
        products = [p.strip().upper() for p in args.products.split(",") if p.strip()]
        password = getpass("Owner private-key passphrase: ")
        lic, sig = issue(args.private_key, args.account_login, products,
                         parse_utc(args.valid_from), parse_utc(args.expires_at),
                         args.output_dir, password)
        print(f"Issued files for MT5 login {args.account_login}:")
        print(f"  {lic}\n  {sig}")
        print("Install both files in MQL5/Files/TickScalper.")
        return 0
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 2

if __name__ == "__main__":
    raise SystemExit(main())
