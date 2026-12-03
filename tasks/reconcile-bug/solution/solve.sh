#!/bin/bash
set -e
cat > /app/reconcile.py <<'PYEOF'
#!/usr/bin/env python3
"""Reconcile a transactions CSV into a JSON summary."""
import csv
import json
import sys
from datetime import datetime, timezone

VALID_STATUSES = ("VALID",)


def parse_ts(value):
    dt = datetime.fromisoformat(value.strip())
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)


def load_rows(path):
    latest = {}
    with open(path, newline="") as fh:
        for row in csv.DictReader(fh):
            try:
                tx_id = row["tx_id"].strip()
                amount = float(row["amount"])
                status = row["status"].strip().upper()
                ts = parse_ts(row["timestamp"])
            except (KeyError, ValueError, AttributeError):
                continue
            if not tx_id:
                continue
            prev = latest.get(tx_id)
            if prev is None or ts > prev["timestamp"]:
                latest[tx_id] = {"timestamp": ts, "amount": amount, "status": status}
    return latest


def summarize(rows):
    total = 0.0
    valid = failed = 0
    for rec in rows.values():
        if rec["status"] in VALID_STATUSES:
            total += rec["amount"]
            valid += 1
        elif rec["status"] == "FAILED":
            failed += 1
    return {
        "total_valid_amount": round(total, 2),
        "valid_count": valid,
        "failed_count": failed,
    }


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
