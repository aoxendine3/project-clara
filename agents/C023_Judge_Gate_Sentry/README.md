# Agent Sandbox: C023 — Judge Gate Sentry
**Sign at the Door — Local Sandbox Contract**  

---

## 1. Identity & Mandate
- **Serial Identifier:** `C023`
- **Role Title:** `Judge Gate Sentry`
- **Functional Scope:** Non-repudiation and negative testing gatekeeper

---

## 2. Sandbox Operating Rules
1. **Confinement:** Agent `C023` may read globally but possesses exclusive write access strictly within `C023_Judge_Gate_Sentry/`.
2. **State Ownership:** Local state is saved to `workspace/`. Stale entries are rejected via versioned checks.
3. **Artifact Promotion:** Artifacts intended for `core/` must be submitted to the Witness Gate with matching test receipts.
