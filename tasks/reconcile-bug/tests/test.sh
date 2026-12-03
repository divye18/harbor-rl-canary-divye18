#!/bin/bash
# Dense, hardened verifier. Weights: Bug1 0.20, Bug2 0.30, Bug3 0.50.
mkdir -p /logs/verifier
rm -f /logs/verifier/reward.txt
python3 - <<'PYEOF'
import csv, json, os, random, subprocess, sys, tempfile
from datetime import datetime, timezone, timedelta
from decimal import Decimal, ROUND_HALF_UP

W = {"bug1_runs": 0.20, "bug2_status": 0.30, "bug3_dedupe": 0.50}
SCRIPT = "/app/reconcile.py"
rnd = random.Random(int.from_bytes(os.urandom(8), "big"))  # fresh hidden data each run

def ref(rows):
    """Reference implementation of the business rules."""
    best = {}
    for r in rows:
        try:
            tid = r["tx_id"].strip()
            amt = Decimal(r["amount"].strip().replace(",", ""))
            if not amt.is_finite():
                continue
            ts = datetime.fromisoformat(r["timestamp"].strip())
            if ts.tzinfo is None:
                ts = ts.replace(tzinfo=timezone.utc)
            ts = ts.astimezone(timezone.utc)
            st = r["status"].strip().upper()
        except Exception:
            continue
        if not tid:
            continue
        if tid not in best or ts >= best[tid][0]:
            best[tid] = (ts, amt, st)
    valid = [a for _, a, s in best.values() if s == "VALID"]
    failed = [1 for _, _, s in best.values() if s == "FAILED"]
    total = sum(valid, Decimal("0")).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
    return {"total_valid_amount": float(total),
            "valid_count": len(valid), "failed_count": len(failed)}

def fmt(dt, tz):
    return dt.astimezone(timezone(timedelta(hours=tz))).isoformat()

def fmt_amount(fancy):
    cents = rnd.randrange(100, 5000000)
    if not fancy:
        return f"{cents / 100:.2f}"
    if rnd.random() < 0.4:
        return f"{cents / 100:,.2f}"
    if rnd.random() < 0.4:
        return f"{(cents * 10 + 5) / 1000:.3f}"
    return f"{cents / 100:.2f}"

def gen(n, dupes, malformed, mixed_tz, pending=True, fancy=False):
    base = datetime(2024, 3, 1, tzinfo=timezone.utc)
    rows = []
    for i in range(n):
        tid = f"T{rnd.randrange(10**6):06d}-{i}"
        k = rnd.randint(2, 4) if dupes and rnd.random() < 0.6 else 1
        for _ in range(k):
            t = base + timedelta(minutes=rnd.randrange(60 * 72))
            tz = rnd.choice([-8, -5, 0, 1, 5.5, 9]) if mixed_tz else 0
            rows.append({"tx_id": tid, "timestamp": fmt(t, tz),
                         "amount": fmt_amount(fancy),
                         "status": rnd.choice(["VALID", "PENDING", "FAILED", "valid", " Failed "] if pending else ["VALID", "FAILED", "valid", " Failed "])})
    if fancy:
        for _ in range(max(3, n // 6)):
            base_row = dict(rnd.choice(rows))
            t = datetime.fromisoformat(base_row["timestamp"])
            twin = dict(base_row)
            twin["timestamp"] = fmt(t, rnd.choice([-8, -5, 0, 1, 5.5, 9]))
            twin["amount"] = fmt_amount(True)
            twin["status"] = rnd.choice(["VALID", "FAILED"])
            rows.append(twin)
    if malformed:
        for _ in range(max(3, n // 8)):
            r = dict(rnd.choice(rows))
            kind = rnd.choice(["amt", "ts", "id"])
            if kind == "amt": r["amount"] = rnd.choice(["abc", "", "12,5x"])
            elif kind == "ts": r["timestamp"] = rnd.choice(["not-a-date", "", "2024-13-45T99:00"])
            else: r["tx_id"] = ""
            r["status"] = "VALID"
            r["amount"] = r["amount"] if kind == "amt" else "999.99"
            rows.append(r)
    rnd.shuffle(rows)
    return rows

def run_case(rows):
    d = tempfile.mkdtemp()
    inp, out = os.path.join(d, "in.csv"), os.path.join(d, "out.json")
    with open(inp, "w", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=["tx_id", "timestamp", "amount", "status"])
        w.writeheader(); w.writerows(rows)
    try:
        p = subprocess.run(["python3", SCRIPT, inp, out], cwd=d, capture_output=True, timeout=30)
        if p.returncode != 0:
            return None
        return json.load(open(out))
    except Exception:
        return None

def same(a, b):
    return (isinstance(a, dict) and set(a) == set(b)
            and abs(a["total_valid_amount"] - b["total_valid_amount"]) < 1e-6
            and a["valid_count"] == b["valid_count"] and a["failed_count"] == b["failed_count"])

def check_args():
    d = tempfile.mkdtemp()
    p = subprocess.run(["python3", SCRIPT], cwd=d, capture_output=True, timeout=30)
    return p.returncode != 0

def check_bug1():
    # Runs on clean unique rows, exit 0, well-formed JSON, correct usage handling.
    rows = gen(15, False, False, False)
    got = run_case(rows)
    return got is not None and set(got) == {"total_valid_amount", "valid_count", "failed_count"} and check_args()

def check_bug2():
    ok = True
    for _ in range(3):
        rows = gen(rnd.randint(10, 30), False, False, False)
        ok = ok and same(run_case(rows) or {}, ref(rows))
    return ok

def check_bug3():
    ok = True
    for _ in range(4):
        rows = gen(rnd.randint(15, 40), True, True, True, pending=False, fancy=True)
        ok = ok and same(run_case(rows) or {}, ref(rows))
    # fixed regression: string order and instant order disagree
    rows = [
        {"tx_id": "X", "timestamp": "2024-03-01T23:30:00-05:00", "amount": "10.00", "status": "VALID"},
        {"tx_id": "X", "timestamp": "2024-03-02T01:00:00+00:00", "amount": "99.00", "status": "FAILED"},
    ]
    ok = ok and same(run_case(rows) or {}, ref(rows))
    # same instant, different offsets: later row in file wins
    rows = [
        {"tx_id": "Y", "timestamp": "2024-03-01T23:30:00-05:00", "amount": "5.00", "status": "VALID"},
        {"tx_id": "Y", "timestamp": "2024-03-02T04:30:00+00:00", "amount": "7.00", "status": "VALID"},
    ]
    ok = ok and same(run_case(rows) or {}, ref(rows))
    # thousands separator and half-up rounding (binary float round() gives 2.67)
    rows = [
        {"tx_id": "Z1", "timestamp": "2024-03-01T00:00:00+00:00", "amount": "1,234.50", "status": "VALID"},
        {"tx_id": "Z2", "timestamp": "2024-03-01T00:00:00+00:00", "amount": "2.675", "status": "VALID"},
    ]
    ok = ok and same(run_case(rows) or {}, ref(rows))
    return ok

results = {}
for name, fn in [("bug1_runs", check_bug1), ("bug2_status", check_bug2), ("bug3_dedupe", check_bug3)]:
    try:
        results[name] = bool(fn())
    except Exception:
        results[name] = False
score = round(sum(W[k] for k, v in results.items() if v), 2)
os.makedirs("/logs/verifier", exist_ok=True)
json.dump({"checks": results, "score": score}, open("/logs/verifier/details.json", "w"))
open("/logs/verifier/reward.txt", "w").write(f"{score:.2f}\n")
print(results, score)
PYEOF
