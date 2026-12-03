# TickScalper offline licence issuer

TickScalper uses a signed local licence. The EA does not call a database, website or remote allowlist service.

## Issue a licence

1. Install Python 3.10 or later.
2. Run: python -m pip install -r requirements.txt
3. Keep the owner private key outside Git and every tester package.
4. Run one command per MT5 account:

    python issue_license.py issue --private-key C:\TickScalper-Owner\TickScalper-License-Private-Key.pem --account-login 25397846 --products STR01,STR02 --valid-from 2026-12-03T00:00:00Z --expires-at 2027-01-03T23:59:59Z --output-dir C:\TickScalper-Licenses\25397846

The tool prompts for the private-key passphrase. It writes two files: license.lic and license.sig. Give only those two files to the matching tester. Each licence is bound to one MT5 login, Tickmill-Demo, DEMO mode, selected products and a UTC validity window.

## Install in MT5

The tester copies both files to:

    <MT5 Data Folder>\MQL5\Files\TickScalper\

Create the TickScalper folder if required. In EA Inputs, enter the same login as the connected MT5 account.

The EA verifies the RSA signature once in OnInit, caches permission in memory, and checks expiry on a lightweight timer. Order submission performs no network request, file read, public-key operation or database lookup. It reads only the cached active flag. Risk-reducing position management is not disabled when a licence expires.

## Why DLL imports are required

MQL5 provides hashing and symmetric crypto but no built-in public-key signature verifier. V1 uses the standard Windows advapi32.dll CryptoAPI to verify the RSA signature once during initialization. Enable Allow DLL imports in the EA properties. No third-party DLL is shipped.

## Important limits

- Adding an account does not require recompiling the EA. Issue and deliver a new signed file pair for that account.
- Extending or changing expiry requires issuing and delivering a replacement pair.
- An offline licence cannot be remotely revoked immediately. A tester can continue using the current file until it expires unless they receive a replacement licence.
- Expiry relies on the PC's UTC clock plus a local clock-rollback check. This discourages casual changes but is not a tamper-proof trusted clock. Use shorter licence windows when stronger expiry control is needed.
- Signing-key rotation requires one public-key update and EA rebuild. Normal account additions do not.
- Never share the owner private key or passphrase with testers. Never commit the key; keep an encrypted backup.

## Key rotation

    python issue_license.py keygen --private-key <new-private.pem> --public-blob <new-public.blob>

This generates a replacement RSA-3072 pair. Replacing the embedded public key requires a one-time EA rebuild.
