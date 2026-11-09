# MTPO Specification — Multi-Temporal Process Orchestration
**Document Identifier:** `CLARA-SPEC-MTPO-001`  
**Classification:** Enterprise System Architecture Specification  
**Authority:** Project Clara Executive Governance Bench (`C001`, `C002`, `C003`, `C004`, `C006`, `C015`, `C023`, `C024`)  
**Standard Compliance:** `CLARA-STD-AGENT-001` / `CLARA-STD-REPORT-001`  
**Effective Date:** November 7, 2026  

---

## 1. Executive Definition & Scope

**MTPO** (Multi-Temporal Process Orchestration / Monotonic Trajectory Pre-Order) is the deterministic event scheduling and causal sequencing engine of Project Clara.

In concurrent multi-agent systems, race conditions, unordered state writes, and speculative hallucinations degrade system truth. MTPO solves this by enforcing:
1. **Monotonic Temporal Sequences:** Every action receives a strictly increasing sequence counter ($T_{seq}$) and nanosecond-resolution monotonic epoch timestamp.
2. **State-Delta Accounting:** Every mutation is paired with a verifiable before-and-after cryptographic fingerprint (SHA-256) logged through the TCS-001 harness.
3. **Decoupled Reasoning Sentry Verification (Reasons Engine):** Actions must pass independent validation by Gate Sentries (`C023 Judge` and `C024 Witness`) before execution advancement.
4. **Autonomous Substrate Execution (MARS):** Monitored Autonomous Reasoning Substrate running continuously on local hardware without reliance on external commercial wrappers or manual developer intervention.

---

## 2. The Three Operational Engines

### 2.1 MTPO (Multi-Temporal Process Orchestration)
- Governs cross-agent state transitions across the full taxonomy (`C001`–`C048`).
- Organizes agent tasks into topological stages:
  - **Stage 0: Governance & Strategy:** `C001`, `C002`, `C003` establish mission invariants.
  - **Stage 1: Core Substrate & Memory:** `C004`, `C015`, `C025`, `C026`, `C027` align ring buffers and memory strides.
  - **Stage 2: Scientific & Hardware Telemetry:** `C006`, `C007`, `C017`, `C042`, `C043` capture silicon bounds and metrics.
  - **Stage 3: Parallel Execution:** `C028` through `C037` execute discrete worker tasks.
  - **Stage 4: Reasons & Audit Verification:** `C005`, `C014`, `C016`, `C023`, `C024`, `C039`, `C040` evaluate outputs against objective contracts.
  - **Stage 5: Synthesis & Delivery:** `C008`, `C009`, `C011`, `C012`, `C018`, `C019`, `C020`, `C021`, `C022`, `C041`, `C044`, `C045`, `C046`, `C047`, `C048` format records, audio dispatches, and user-facing views.

### 2.2 MARS (Monitored Autonomous Reasoning Substrate)
- Local runtime orchestrator executing directly within the workspace.
- Autonomous daemon started on app launch (`app/Launch_Project_Clara.command`).
- Communicates status and telemetry over a local, un-sandboxed IPC endpoint (`state.json` / WebSocket) to the Enterprise Studio frontend.
- Zero reliance on external vendor assistants or mock generation routines.

### 2.3 Reasons Engine (Autonomous Grounded Verification)
- Operates under the four system invariants of `ROOT.md`.
- Requires every inference step to cite an existing grounded file path, source hash, or mechanical metric.
- Blocks unsupported claims: statements without mechanical backing fail closed with error status `REASON_FALSIFIED`.

---

## 3. TCS-001 Class Taxonomy Alignment

All MTPO transitions log discrete operations into `tcs_harness.log`:
- **Class A:** State mutations and artifact disk writes.
- **Class B:** Safe inspection reads (configuration, workspace scans, telemetry queries).
- **Class C:** Model and analytical reasoning validations.
- **Class D:** System IPC, process fork/join, ring buffer dispatch.
- **Class E:** Exceptions, gate rejections, and corrective remediations.

---

## 4. Autonomous Life-Cycle Contract
When `app/Launch_Project_Clara.command` is invoked:
1. `core/orchestrator.py` initializes in daemon mode.
2. The 48-agent mesh is checked for sign-at-the-door compliance.
3. MTPO event loop begins continuous background health checks, logging telemetry and state deltas to `tcs_harness.log`.
4. `app/src/index.html` connects to the local state file and displays active agent telemetry in real time.
