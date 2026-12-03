# Harbor RL Submission — Divye Bajaj (<@YOUR_GITHUB_USERNAME>)

## 1. Loom Walkthrough Video
- **Video URL:** [Watch 5-Minute Walkthrough](https://www.loom.com/share/YOUR_VIDEO_ID)
  *(Link sharing set to "Anyone with the link can view")*

## 2. Task & Calibration Summary
- **Bug 1 (Easy):** The CLI argument-count check compares against the wrong length, so every valid invocation prints usage and exits 2.
- **Bug 2 (Medium):** `PENDING` rows are counted as valid in `total_valid_amount` and `valid_count`.
- **Bug 3 (Hard):** Duplicate `tx_id`s are resolved by comparing raw timestamp strings instead of actual instants, so rows with different UTC offsets keep the wrong "latest" record (timestamps without an offset must be treated as UTC).
- **Calibration Scores:** `nop` = `0.00` | `oracle` (`solve.sh`) = `1.00` | Partial `oracle` (Bug 1+2 fixed, Bug 3 broken) = `0.50` | `hack.sh` = `0.00`

## 3. Ablation & RL Advantage Table (`terminus-2`, `k=3` Trials)

| Run | Change Tested | Trial 1 (Binary / Dense) | Trial 2 (Binary / Dense) | Trial 3 (Binary / Dense) | Mean Binary | Mean Dense | Binary Advantage (R1, R2, R3 minus mean) | Dense Advantage (R1, R2, R3 minus mean) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Run 1: Baseline** | Original 3-bug task | `TODO` | `TODO` | `TODO` | `TODO` | `TODO` | `TODO` | `TODO` |
| **Run 2: Ablation** | `TODO: the one change` | `TODO` | `TODO` | `TODO` | `TODO` | `TODO` | `TODO` | `TODO` |

## 4. Trajectory Forensics (`trajectory.json`)
- **Where the Agent Failed in Run 1:** `TODO` (name the exact command in the failed trajectory)
- **Ablation Hypothesis & Result:** `TODO`

## 5. Dense Reward & Anti-Cheat Design
- **My Dense Reward Weights (`tests/test.sh`):** Bug 1 (runs, correct JSON keys, usage handling) = 0.20; Bug 2 (status filtering on clean data) = 0.30; Bug 3 (dedup across timezones and malformed rows) = 0.50. Checks use separate generated data so a failure in one does not zero the others.
- **How `solution/hack.sh` Cheated & How I Blocked It:** `hack.sh` replaces `reconcile.py` with a stub that ignores the CSV and prints fixed JSON. The verifier generates fresh random CSVs at verification time (seed from `os.urandom`) and compares against an in-verifier reference implementation, so canned output scores 0.00.
- **Remaining Reward-Hacking Risk:** `TODO` (write your own; e.g. an agent could read `/tests` if it is left readable, or special-case input patterns)

## 6. AI Tool Workflow
- **AI Tool & Model Used:** Claude (Claude Code / claude.ai sessions)
- **How I Avoided Prompt Leakage:** `TODO` (see note in submission email: describe the separate session used for `instruction.md`)
