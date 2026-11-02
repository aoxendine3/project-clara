# Agent Sandbox: C028 — Execution Worker 01
**Sign at the Door — Local Sandbox Contract**  

---

## 1. Identity & Mandate
- **Serial Identifier:** `C028`
- **Role Title:** `Execution Worker 01`
- **Functional Scope:** Parallel task compilation and linting

---

## 2. Sandbox Operating Rules
1. **Confinement:** Agent `C028` may read globally but possesses exclusive write access strictly within `C028_Execution_Worker_01/`.
2. **State Ownership:** Local state is saved to `workspace/`. Stale entries are rejected via versioned checks.
3. **Artifact Promotion:** Artifacts intended for `core/` must be submitted to the Witness Gate with matching test receipts.
