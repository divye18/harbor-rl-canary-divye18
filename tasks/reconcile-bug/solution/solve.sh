#!/bin/bash
set -e
cat > /app/reconcile.py <<'PYEOF'
#!/usr/bin/env python3
"""Reconcile a transactions CSV into a JSON summary."""
import csv
import json
import sys
from datetime import datetime, timezone
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP

VALID_STATUSES = ("VALID",)


def parse_ts(value):
    dt = datetime.fromisoformat(value.strip())
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def parse_amount(value):
    amt = Decimal(value.strip().replace(",", ""))
    if not amt.is_finite():
        raise ValueError("non-finite amount")
    return amt


def load_rows(path):
    latest = {}
    with open(path, newline="") as fh:
        for row in csv.DictReader(fh):
            try:
                tx_id = row["tx_id"].strip()
                amount = parse_amount(row["amount"])
                status = row["status"].strip().upper()
                ts = parse_ts(row["timestamp"])
            except (KeyError, ValueError, AttributeError, InvalidOperation):
                continue
            if not tx_id:
                continue
            prev = latest.get(tx_id)
            if prev is None or ts >= prev["timestamp"]:
                latest[tx_id] = {"timestamp": ts, "amount": amount, "status": status}
    return latest


def summarize(rows):
    total = Decimal("0")
    valid = failed = 0
    for rec in rows.values():
        if rec["status"] in VALID_STATUSES:
            total += rec["amount"]
            valid += 1
        elif rec["status"] == "FAILED":
            failed += 1
    total = total.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
    return {"total_valid_amount": float(total), "valid_count": valid, "failed_count": failed}


def main(argv):
    if len(argv) != 3:
        print("usage: reconcile.py INPUT.csv OUTPUT.json", file=sys.stderr)
        return 2
    rows = load_rows(argv[1])
    with open(argv[2], "w") as fh:
        json.dump(summarize(rows), fh)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
PYEOF
