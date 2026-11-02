# Agent Sandbox: C036 — Execution Worker 09
**Sign at the Door — Local Sandbox Contract**  

---

## 1. Identity & Mandate
- **Serial Identifier:** `C036`
- **Role Title:** `Execution Worker 09`
- **Functional Scope:** Telemetry collector and log aggregator

---

## 2. Sandbox Operating Rules
1. **Confinement:** Agent `C036` may read globally but possesses exclusive write access strictly within `C036_Execution_Worker_09/`.
2. **State Ownership:** Local state is saved to `workspace/`. Stale entries are rejected via versioned checks.
3. **Artifact Promotion:** Artifacts intended for `core/` must be submitted to the Witness Gate with matching test receipts.
