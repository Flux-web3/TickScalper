# Audit records

This directory contains project-owner validation and review outputs. Keep raw tester evidence in `evidence/`; do not overwrite or edit original submissions during analysis.

Use separate records for:
- static/source and package validation;
- CSV schema, run-integrity and counter validation;
- CopyTicksRange reconciliation;
- findings, dispositions and release decisions.

Every audit report should identify the exact package ZIP hash, source-tree hash, package-tree hash, build ID, schema version, tester ID and run ID it covers. Distinguish PASS, INCOMPLETE and FAIL. A missing file or unreviewed claim must never be marked PASS.
