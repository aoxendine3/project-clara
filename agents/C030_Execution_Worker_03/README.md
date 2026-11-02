# Agent Sandbox: C030 — Execution Worker 03
**Sign at the Door — Local Sandbox Contract**  

---

## 1. Identity & Mandate
- **Serial Identifier:** `C030`
- **Role Title:** `Execution Worker 03`
- **Functional Scope:** Dependency auditing and vulnerability scanning

---

## 2. Sandbox Operating Rules
1. **Confinement:** Agent `C030` may read globally but possesses exclusive write access strictly within `C030_Execution_Worker_03/`.
2. **State Ownership:** Local state is saved to `workspace/`. Stale entries are rejected via versioned checks.
3. **Artifact Promotion:** Artifacts intended for `core/` must be submitted to the Witness Gate with matching test receipts.
