from pathlib import Path
import argparse
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.asymmetric import padding, rsa
parser = argparse.ArgumentParser()
parser.add_argument("--out", type=Path, required=True)
args = parser.parse_args()
args.out.mkdir(parents=True, exist_ok=True)
key = rsa.generate_private_key(public_exponent=65537, key_size=3072)
numbers = key.public_key().public_numbers()
blob = (bytes((0x06, 0x02, 0, 0)) + (0x2400).to_bytes(4, "little") +
        (0x31415352).to_bytes(4, "little") + (3072).to_bytes(4, "little") +
        numbers.e.to_bytes(4, "little") + numbers.n.to_bytes(384, "big")[::-1])
payload = b"TICKSCALPER-CRYPTOAPI-INTEROP-TEST\npublic-key-signature-must-verify\n"
signature = key.sign(payload, padding.PKCS1v15(), hashes.SHA256())[::-1]
(args.out / "publickey.blob").write_bytes(blob)
(args.out / "payload.bin").write_bytes(payload)
(args.out / "signature.bin").write_bytes(signature)
print("fixture-ready")
