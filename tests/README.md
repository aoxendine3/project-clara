# Independent Verification Gauntlets (`/tests`)
**Sign at the Door — Entry Operating Procedure**  
**Classification:** Enterprise Directory Gate  

---

## 1. Directory Purpose & Scope
Hosts automated unit tests, negative test harnesses, and boundary verification scripts.

---

## 2. Authorized Agent Clearance
**Permitted Agents:** `C005, C023, C024, C029, C031, C040`  
*Notice:* Un-authorized agent writes targeting this directory will be trapped and quarantined by the filesystem sentry.

---

## 3. Mandatory Rules of Engagement
- Tests must execute in decoupled subprocesses.
- Must include explicit negative tests (confirming bad cases fail).
- Zero false-positive tolerance.
