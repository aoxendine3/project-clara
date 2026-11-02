# Agent Sandbox: C035 — Execution Worker 08
**Sign at the Door — Local Sandbox Contract**  

---

## 1. Identity & Mandate
- **Serial Identifier:** `C035`
- **Role Title:** `Execution Worker 08`
- **Functional Scope:** Build artifact packager and minifier

---

## 2. Sandbox Operating Rules
1. **Confinement:** Agent `C035` may read globally but possesses exclusive write access strictly within `C035_Execution_Worker_08/`.
2. **State Ownership:** Local state is saved to `workspace/`. Stale entries are rejected via versioned checks.
3. **Artifact Promotion:** Artifacts intended for `core/` must be submitted to the Witness Gate with matching test receipts.
