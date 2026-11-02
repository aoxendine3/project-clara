# Agent Sandbox: C029 — Execution Worker 02
**Sign at the Door — Local Sandbox Contract**  

---

## 1. Identity & Mandate
- **Serial Identifier:** `C029`
- **Role Title:** `Execution Worker 02`
- **Functional Scope:** Parallel unit test execution

---

## 2. Sandbox Operating Rules
1. **Confinement:** Agent `C029` may read globally but possesses exclusive write access strictly within `C029_Execution_Worker_02/`.
2. **State Ownership:** Local state is saved to `workspace/`. Stale entries are rejected via versioned checks.
3. **Artifact Promotion:** Artifacts intended for `core/` must be submitted to the Witness Gate with matching test receipts.
