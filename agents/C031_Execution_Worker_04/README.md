# Agent Sandbox: C031 — Execution Worker 04
**Sign at the Door — Local Sandbox Contract**  

---

## 1. Identity & Mandate
- **Serial Identifier:** `C031`
- **Role Title:** `Execution Worker 04`
- **Functional Scope:** Integration harness test runner

---

## 2. Sandbox Operating Rules
1. **Confinement:** Agent `C031` may read globally but possesses exclusive write access strictly within `C031_Execution_Worker_04/`.
2. **State Ownership:** Local state is saved to `workspace/`. Stale entries are rejected via versioned checks.
3. **Artifact Promotion:** Artifacts intended for `core/` must be submitted to the Witness Gate with matching test receipts.
