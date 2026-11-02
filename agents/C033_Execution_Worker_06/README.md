# Agent Sandbox: C033 — Execution Worker 06
**Sign at the Door — Local Sandbox Contract**  

---

## 1. Identity & Mandate
- **Serial Identifier:** `C033`
- **Role Title:** `Execution Worker 06`
- **Functional Scope:** Schema validation and database migration worker

---

## 2. Sandbox Operating Rules
1. **Confinement:** Agent `C033` may read globally but possesses exclusive write access strictly within `C033_Execution_Worker_06/`.
2. **State Ownership:** Local state is saved to `workspace/`. Stale entries are rejected via versioned checks.
3. **Artifact Promotion:** Artifacts intended for `core/` must be submitted to the Witness Gate with matching test receipts.
