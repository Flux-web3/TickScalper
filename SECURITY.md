# Security and data-handling policy

This repository contains source code and test evidence for an MT5 observer. It must remain **private**.

## Never commit

- Exness Personal Area passwords or MT5 trading/investor passwords.
- Account login numbers, account holder names, email addresses or phone numbers.
- Identity documents, payment details, API keys, tokens, SSH keys or recovery codes.
- Screenshots that expose account numbers, balances tied to an identifiable account, or personal profile details.
- Any live-account credentials or real-money account exports.

## Allowed test metadata

Use a pseudonymous Tester ID (for example, `TESTER-001`), the broker profile, exact server label, exact chart symbol, session times, PC time-zone label, clock-sync confirmation, terminal/compiler build numbers and the EA-generated run ID.

The exact Exness server name is required for environment identification. Do not include the MT5 login number.

## Before every upload

1. Confirm the repository is still private.
2. Inspect filenames and file contents for credentials and personal information.
3. Redact account numbers in screenshots without modifying original CSV evidence.
4. Never edit the original CSV files. If a redacted view is needed, store it separately and clearly label it as a redacted derivative.
5. Do not upload private files into public Issues, Discussions, gists or public repositories.

## If a secret is uploaded accidentally

Treat it as compromised. Remove the exposure, rotate/revoke the credential immediately, then notify the project owner. Deleting a commit or file alone does not invalidate a leaked credential.
