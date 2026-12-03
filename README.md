# harbor-rl-canary-divye18

Harbor RL task `reconcile-bug`: fix a transaction-reconciliation script (`/app/reconcile.py`, 62 lines) with 3 planted bugs of increasing difficulty. Model for all runs: `gemini/gemini-3.5-flash-lite` via `terminus-2`, `-k 3 -n 1`.

Loom: https://www.loom.com/share/fc47a33b83624302a7ceffc33208ef17

## 1. Task design
- Bug 1 (easy): wrong argv length check, so every valid call exits with a usage error.
- Bug 2 (medium): PENDING is treated as VALID.
- Bug 3 (hard): duplicate resolution compares timestamp strings (ignores UTC offsets), the first row wins same-instant ties, amounts with thousands separators are rejected, and float arithmetic with `round()` gives wrong half-up cents.
- `instruction.md` states the rules but never says where the bugs are.
- Sanity checks (real Harbor): nop = 0.000, oracle = 1.000, hack.sh = 0.000 (jobs `v2-nop`, `v2-oracle`, `v2-hack`).

## 2. Run 1 baseline (binary verifier, 3 trials)
First calibration attempt: the easy Bug 3 let all 3 trials pass (zero-signal trap), so Bug 3 was made harder (ties, commas, 3-decimal amounts, half-up rounding). Easy-task results are kept in `jobs_summary/calibration_attempt_easy_task_3of3_passed`.

## 3. Trajectory forensics (failed trial AD6hD5E)
The agent rewrote the script with `Decimal`, wrote its own test file, ran it, saw "All tests passed" and finished. It did test, but only with the cases it imagined (one malformed row that was not a bad amount). Its `except (KeyError, ValueError, AttributeError, TypeError)` does not include `decimal.InvalidOperation`, which `Decimal("abc")` raises. I reproduced it: the saved agent code crashes with `decimal.InvalidOperation` on an `abc` amount. The verifier's random malformed rows hit that, so bug3 failed. Cause: the agent's self-test did not cover the failure mode; this is a gap in its own test cases, not a lack of effort.

## 4. Run 2 ablation (one change)
Change: `sample.csv` (includes an `abc` amount row and a timezone-duplicate) added to `/app`, same model, same instruction.

| | Run 1 | Run 2 |
|---|---|---|
| binary rewards | 1, 0, 1 | 1, 0, 1 |
| dense rewards | 1.0, 0.5, 1.0 | 1.0, 0.5, 1.0 |

Result: no change in pass rate. Two Run 2 trials opened `sample.csv` and passed. The failed trial (oXE6eKJ) never opened it (0 mentions); its first self-test failed, it fixed the code, and its second test passed, again with an except clause missing `InvalidOperation`. With n=3 this is weak evidence either way; the ablation is not conclusive.

## 5. Advantages (reward minus group mean)
| trial set | mean | advantages |
|---|---|---|
| binary (each run) | 0.667 | +0.333, -0.667, +0.333 |
| dense (each run) | 0.833 | +0.167, -0.333, +0.167 |

Both give the failed trial a negative advantage and keep signal because the group is mixed. Dense additionally separates a trial that fixed 2 of 3 bugs (0.5) from one that fixed none (0.0), which binary cannot.

## 6. Dense verifier and anti-hacking
Weights: bug1_runs 0.20, bug2_status 0.30, bug3_dedupe 0.50, each checked independently on fresh random CSVs seeded from `os.urandom` at verify time, compared against a reference implementation inside the verifier (Decimal, ROUND_HALF_UP). `hack.sh` (stub printing fixed JSON) scores 0.000. Binary variant used for Run 1: `jobs_summary/run1_binary_verifier.sh`.

## 7. RL design questions (my own answers)
**Advantages.** With binary reward the 3 trials scored 1, 0, 1, so the advantages were +0.333, -0.667, +0.333: the failed trial is pushed down hard, but that is all the signal there is. If all 3 had passed (as on my first, too-easy task) every advantage would be 0 and nothing would be learned. With the dense reward (1.0, 0.5, 1.0) the advantages are +0.167, -0.333, +0.167. They are smaller, but a trial that fixes 2 of 3 bugs is now ranked above one that fixes none, so signal survives even when no trial fully passes.

**Local optimum.** In the failed trials the agent writes a quick test with the cases it already thought of, sees it pass, and stops. That habit earns 1.0 often enough on easy bugs that it is rewarded, so the policy has little reason to look for edge cases like a malformed amount raising `decimal.InvalidOperation`. Dense reward can make this worse: 0.5 for fixing bugs 1 and 2 is a comfortable plateau, and only bug 3 (weight 0.5) pushes the agent to test harder. Run 2 (adding `sample.csv`) did not move it out of that habit.

**Remaining hacking risk.** The verifier uses fresh random data and a hidden reference, so hard-coded output scores 0.000. What is left: the agent and verifier share one container, so a solution could detect that it is being verified (for example by input path or environment) and behave differently, or tamper with the Python environment (e.g. a `sitecustomize.py` or patched `decimal`) that the verifier also imports. The verifier does not check for that, and I did not test for it.

## 8. AI workflow
Claude was used for both the bug code and `instruction.md` in the same session (the gist asks for separate sessions); I kept `instruction.md` free of bug locations and checked it by reading. Transcripts: `ai_transcripts/`.
