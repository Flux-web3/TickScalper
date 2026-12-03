from pathlib import Path
import sys
import tempfile
import unittest
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from issue_license import KEY_ID, PRODUCTS, canonical_payload, cryptoapi_public_blob, issue

class LicenseIssuerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.key = rsa.generate_private_key(public_exponent=65537, key_size=3072)
        cls.password = "test-only-passphrase"
        cls.temp = tempfile.TemporaryDirectory()
        cls.root = Path(cls.temp.name)
        cls.key_path = cls.root / "private.pem"
        cls.key_path.write_bytes(cls.key.private_bytes(
            serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
            serialization.BestAvailableEncryption(cls.password.encode())))
    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()
    def test_cryptoapi_public_blob_layout(self):
        blob = cryptoapi_public_blob(self.key.public_key())
        self.assertEqual(len(blob), 404)
        self.assertEqual(blob[:8], bytes((6, 2, 0, 0, 0, 0x24, 0, 0)))
        self.assertEqual(int.from_bytes(blob[8:12], "little"), 0x31415352)
        self.assertEqual(int.from_bytes(blob[12:16], "little"), 3072)
        self.assertEqual(int.from_bytes(blob[16:20], "little"), 65537)
    def test_payload_is_canonical_and_contains_one_login_only(self):
        payload = canonical_payload(25397846, ["STR01", "STR02"], 1796256000, 1798934399)
        text = payload.decode("ascii")
        self.assertFalse(text.endswith("\n"))
        self.assertEqual(len(text.split("\n")), 10)
        self.assertIn("key_id=" + KEY_ID, text)
        self.assertIn("account_login=25397846", text)
        self.assertIn("products=STR01,STR02", text)
        for other in (25397488, 25397487, 25397446, 25398651, 25399329, 25399270):
            self.assertNotIn(str(other), text)
    def test_signature_is_reversed_for_cryptoapi_and_validates(self):
        out = self.root / "issued"
        lic, sig = issue(self.key_path, 25397846, ["STR01", "STR02"],
                         1796256000, 1798934399, out, self.password)
        self.assertEqual(len(sig.read_bytes()), 384)
        self.key.public_key().verify(sig.read_bytes()[::-1], lic.read_bytes(),
                                     padding.PKCS1v15(), hashes.SHA256())
    def test_invalid_products_and_expiry_are_rejected(self):
        with self.assertRaises(ValueError): canonical_payload(123, ["STR03"], 100, 200)
        with self.assertRaises(ValueError): canonical_payload(123, ["STR01"], 200, 100)
        with self.assertRaises(ValueError): canonical_payload(123, ["STR01", "STR01"], 100, 200)
    def test_key_parameters_and_product_catalog(self):
        self.assertEqual(self.key.key_size, 3072)
        self.assertEqual(self.key.public_key().public_numbers().e, 65537)
        self.assertEqual(PRODUCTS, {"STR01", "STR02", "E0_TEST", "E3_OBSERVER"})

if __name__ == "__main__":
    unittest.main(verbosity=2)
