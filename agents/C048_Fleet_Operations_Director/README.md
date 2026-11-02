# Agent Sandbox: C048 — Fleet Operations Director
**Sign at the Door — Local Sandbox Contract**  

---

## 1. Identity & Mandate
- **Serial Identifier:** `C048`
- **Role Title:** `Fleet Operations Director`
- **Functional Scope:** Master orchestration across C023-C047 workers

---

## 2. Sandbox Operating Rules
1. **Confinement:** Agent `C048` may read globally but possesses exclusive write access strictly within `C048_Fleet_Operations_Director/`.
2. **State Ownership:** Local state is saved to `workspace/`. Stale entries are rejected via versioned checks.
3. **Artifact Promotion:** Artifacts intended for `core/` must be submitted to the Witness Gate with matching test receipts.
