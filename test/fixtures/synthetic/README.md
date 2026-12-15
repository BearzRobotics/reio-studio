# Synthetic fixtures

**SYNTHETIC test data. Invented for tests. Not RE_iO data, not linguistically meaningful, not derived from upstream rows.**
They reuse only the upstream CSV *column names* to exercise the importer.
Codepoints are in Supplementary PUA-A (`U+F0000`+) so they cannot be mistaken for the script's `U+E000` range.

| File | Purpose | Expected |
|---|---|---|
| `valid.csv` | 4 rows, 2 attested | imports |
| `duplicate-codepoint.csv` | row 3 repeats row 2's codepoint | reject, report row 3 |
| `bad-codepoint.csv` | non-hex codepoint | reject, report row/field |
| `short-row.csv` | too few fields | reject, report row |
| `bad-utf8.csv` | invalid UTF-8 byte | reject |
| `quoted.csv` | quoted field containing comma and quote | imports; label preserved exactly |
