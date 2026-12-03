# Fix the transaction reconciler

`/app/reconcile.py` is a small command-line tool that reconciles a CSV of
transactions into a JSON summary. It does not currently behave as intended.
Make it behave correctly. Edit it in place; keep it a single file at
`/app/reconcile.py`, standard library only.

## Usage

```
python3 /app/reconcile.py INPUT.csv OUTPUT.json
```

The exit code is `0` on success. A wrong number of arguments prints a usage
message to stderr and exits with a non-zero code.

## Input

A CSV file with a header row and the columns `tx_id,timestamp,amount,status`.

- `tx_id`: transaction identifier (string).
- `timestamp`: ISO 8601 datetime, e.g. `2024-03-01T23:30:00-05:00` or
  `2024-03-02T04:30:00+00:00`. Offsets vary between rows. A timestamp without
  an offset is treated as UTC.
- `amount`: decimal number with up to 3 decimal places, e.g. `12.34` or `0.125`.
  Thousands separators (commas) may be present, e.g. `1,234.50` is 1234.50.
- `status`: one of `VALID`, `PENDING`, `FAILED` (case-insensitive,
  surrounding whitespace ignored).

## Business rules

1. **Malformed rows are ignored entirely**: a row with an empty `tx_id`, an
   `amount` that is not a number, or a `timestamp` that cannot be parsed
   counts for nothing and never replaces another row.
2. **Duplicate `tx_id`s**: the same transaction can appear several times.
   Only one record per `tx_id` counts: the one with the latest timestamp,
   where "latest" means the latest actual instant in time (offsets taken into
   account). Rows are not necessarily in chronological order. If two rows for
   the same `tx_id` are at exactly the same instant, the one that appears later
   in the file wins.
3. After deduplication, only the surviving record of each `tx_id` is counted.
4. Only records with status `VALID` contribute to `total_valid_amount` and
   `valid_count`. `PENDING` records are not yet valid and are not counted
   anywhere. Records with status `FAILED` contribute to `failed_count` only.

## Output

`OUTPUT.json` contains a single JSON object:

```
{"total_valid_amount": <exact decimal sum, rounded half-up to 2 decimals>,
 "valid_count": <int>,
 "failed_count": <int>}
```
