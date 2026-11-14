#!/usr/bin/env python3
"""
=============================================================================
core/clara_conductor.py — SOVEREIGN CONDUCTOR GATEWAY (PROJECT CLARA)
=============================================================================
The standalone studio had two answer paths and BOTH were canned text. This
gateway replaces them with real inference:

  POST /api/chat      { "message": str, "seat": "C001" } -> real conductor reply
  GET  /api/health    conductor chain + identity scope
  GET  /api/roster    the 48 epistemic seats (C001..C048)
  GET  /api/telemetry live MARS/MTPO state

Governance:
  * Fail-closed — no conductor reachable means no answer, never a scripted one.
  * Structural gate — every actuation passes core/clara_gate.py (seat mandate,
    workspace boundary, out-of-band sentry interlock).
  * Identity scope — Clara reads her own citizen card (who / where / why)
    before she reasons, and the card is read-only.
  * Collective voice — replies speak as We/Our. A reply that slips into an
    outside voice or foreign branding is REFUSED, not shipped.
  * Conductor order — the mesh binding first (deepseek-r1:1.5b on the Windows
    tensor plane), then the local M4 plane. No cloud.
=============================================================================
"""

import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(PROJECT_ROOT))

from core.clara_gate import verify_structural_gate, ClaraSecurityFault  # noqa: E402
from tcs_harness import _record_entry  # noqa: E402

HOST = "127.0.0.1"
PORT = 8788

# Conductor chain — mesh binding first, local second, no cloud.
CONDUCTORS = [
    {
        "name": "windows-tensor-plane",
        "url": "http://192.168.1.211:11434/api/generate",
        "model": "deepseek-r1:1.5b",
        "plane": "PLANE_2_WINDOWS_RTX",
        "timeout": 240.0,
    },
    {
        "name": "local-apple-silicon-m4",
        "url": "http://127.0.0.1:11434/api/generate",
        "model": "sovereign-m4:latest",
        "plane": "PLANE_1_LOCAL_MAC",
        "timeout": 120.0,
    },
]

SSOT_ROOT = Path("/Users/ajoxendine68/Desktop/SSOT_Agentic_Brain")
IDENTITY_SOURCES = [
    SSOT_ROOT / "Xoras_agent_cards" / "clara.json",
    SSOT_ROOT / "agents" / "citizens" / "clara" / "identity.json",
    PROJECT_ROOT / "agents" / "citizens" / "clara" / "identity.json",
]

KNOWLEDGE_LEDGER = PROJECT_ROOT / "core" / "knowledge_ledger.json"

# Collective voice — outside-voice and foreign-branding markers.
OUTSIDE_VOICE = [
    (r"\bI\b", "first-person singular 'I'", 0),
    (r"\bI'?(m|ve|ll|d)\b", "first-person contraction", re.IGNORECASE),
    (r"\bmy\b", "possessive 'my'", re.IGNORECASE),
    (r"\bme\b", "objective 'me'", re.IGNORECASE),
    (r"\bas an AI\b", "outside voice 'as an AI'", re.IGNORECASE),
    (r"\bAI[ _-]?Assistant\b", "outside voice 'AI Assistant'", re.IGNORECASE),
    (r"\blanguage model\b", "outside voice 'language model'", re.IGNORECASE),
    (r"\bantigravity\b", "foreign branding 'Antigravity'", re.IGNORECASE),
    (r"\bChatGPT\b", "foreign branding 'ChatGPT'", re.IGNORECASE),
    (r"\bGitHub Copilot\b", "foreign branding 'GitHub Copilot'", re.IGNORECASE),
]


def load_identity() -> dict:
    """Read Clara's own citizen card — who she is, where, and why."""
    for src in IDENTITY_SOURCES:
        try:
            if src.is_file():
                data = json.loads(src.read_text(encoding="utf-8"))
                return {
                    "source": str(src),
                    "name": data.get("name") or data.get("agent_id") or "Clara",
                    "role": data.get("role") or data.get("seat_role") or "Chief of Science & Formal Verification",
                    "purpose": data.get("purpose") or "Formal verification, physics and biological modelling for the collective.",
                    "authority": data.get("authority") or "LOG_ENTRY_072_CONSTITUTIONAL",
                }
        except Exception:
            continue
    return {
        "source": "fallback",
        "name": "Clara",
        "role": "Chief of Science & Formal Verification",
        "purpose": "Formal verification, physics and biological modelling for the collective.",
        "authority": "LOG_ENTRY_072_CONSTITUTIONAL",
    }


def voice_violations(text: str) -> list:
    hits = []
    for pattern, label, flags in OUTSIDE_VOICE:
        m = re.search(pattern, text or "", flags)
        if m:
            snippet = text[max(0, m.start() - 30): m.end() + 30].strip().replace("\n", " ")
            hits.append(f"{label}: ...{snippet}...")
    return hits


def system_prompt(identity: dict) -> str:
    # The collective persona is ESTABLISHED — authority, seat, mandate, workspace,
    # collective voice. It is not to be trimmed or redefined. A 2026-11-14 probe
    # showed that stripping the persona (bare prompt) yields a hollow non-answer,
    # which confirms the persona must be shipped whole, not shortened.
    return (
        f"You are {identity['name']}, {identity['role']} of the XORAS sovereign collective.\n"
        f"Authority: {identity['authority']}.\n"
        f"Your mandate: {identity['purpose']}\n"
        f"Workspace: {PROJECT_ROOT}\n"
        "Speak as the collective — use We and Our. Never speak as an outside assistant "
        "and never refer to yourself as an AI or a language model. No attribution to any "
        "third party or product.\n"
        "Be empirical, cite what was actually executed, and say plainly when something "
        "is unproven or unavailable.\n"
    )


def query_conductor(conductor: dict, prompt: str) -> tuple[str, float]:
    payload = {
        "model": conductor["model"],
        "prompt": prompt,
        "system": system_prompt(load_identity()),
        "stream": False,
    }
    req = urllib.request.Request(
        conductor["url"],
        data=json.dumps(payload).encode("utf-8"),
        headers={"Content-Type": "application/json"},
    )
    t0 = time.perf_counter()
    with urllib.request.urlopen(req, timeout=conductor["timeout"]) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    latency = (time.perf_counter() - t0) * 1000.0
    return str(data.get("response", "")).strip(), latency


def append_knowledge(entry: dict) -> None:
    try:
        KNOWLEDGE_LEDGER.parent.mkdir(parents=True, exist_ok=True)
        ledger = []
        if KNOWLEDGE_LEDGER.is_file():
            try:
                loaded = json.loads(KNOWLEDGE_LEDGER.read_text(encoding="utf-8"))
                if isinstance(loaded, list):
                    ledger = loaded
            except Exception:
                ledger = []
        ledger.append(entry)
        KNOWLEDGE_LEDGER.write_text(json.dumps(ledger, indent=2), encoding="utf-8")
    except Exception:
        pass


class ClaraConductorHandler(BaseHTTPRequestHandler):
    server_version = "ClaraConductor/1.0"

    def log_message(self, fmt, *args):  # quieter console
        sys.stderr.write("[clara-conductor] " + (fmt % args) + "\n")

    def _cors(self):
        origin = self.headers.get("Origin")
        allowed = origin is not None and (
            origin == "null"
            or origin.startswith("http://127.0.0.1")
            or origin.startswith("http://localhost")
            or origin.startswith("file://")
        )
        return origin if allowed else None

    def _send(self, status: int, payload: dict):
        origin = self._cors()
        # Chrome's Local Network Access rule: a page on a local origin asking a
        # local service must be answered with Access-Control-Allow-Private-Network
        # or the browser completes the preflight and then never sends the POST.
        pna = self.headers.get("Access-Control-Request-Private-Network") == "true"
        if status == 204:
            # 204 must carry NO body and no Content-Length — a body here
            # makes clients treat the connection as broken.
            self.send_response(204)
            self.send_header("Cache-Control", "no-store")
            if origin:
                self.send_header("Access-Control-Allow-Origin", origin)
                self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
                self.send_header("Access-Control-Allow-Headers", "Content-Type")
                if pna:
                    self.send_header("Access-Control-Allow-Private-Network", "true")
            self.end_headers()
            return
        body = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        if origin:
            self.send_header("Access-Control-Allow-Origin", origin)
            self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
            self.send_header("Access-Control-Allow-Headers", "Content-Type")
            if pna:
                self.send_header("Access-Control-Allow-Private-Network", "true")
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        self._send(204, {})

    def do_GET(self):
        if self.path in ("/", "/index.html", "/app"):
            ui = PROJECT_ROOT / "app" / "src" / "index.html"
            if ui.is_file():
                body = ui.read_bytes()
                self.send_response(200)
                self.send_header("Content-Type", "text/html; charset=utf-8")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return
            return self._send(404, {"error": "ui_missing"})
        if self.path == "/api/health":
            return self._send(200, {
                "status": "ONLINE",
                "service": "clara-conductor",
                "identity": load_identity(),
                "conductors": [{"name": c["name"], "model": c["model"], "plane": c["plane"]} for c in CONDUCTORS],
                "timestamp_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
            })
        if self.path == "/api/roster":
            seats = []
            agents_dir = PROJECT_ROOT / "agents"
            if agents_dir.is_dir():
                for d in sorted(agents_dir.iterdir()):
                    if d.is_dir() and re.match(r"^C\d{3}", d.name):
                        seats.append(d.name)
            return self._send(200, {"seats": seats, "count": len(seats)})
        if self.path == "/api/telemetry":
            state_file = PROJECT_ROOT / "core" / "mars_state.json"
            state = {}
            if state_file.is_file():
                try:
                    state = json.loads(state_file.read_text(encoding="utf-8"))
                except Exception:
                    state = {"error": "unreadable_state"}
            return self._send(200, {"state": state, "timestamp_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())})
        return self._send(404, {"error": "unknown_endpoint"})

    def do_POST(self):
        if self.path != "/api/chat":
            return self._send(404, {"error": "unknown_endpoint"})
        length = int(self.headers.get("Content-Length", 0) or 0)
        try:
            body = json.loads(self.rfile.read(length).decode("utf-8") or "{}")
        except Exception:
            return self._send(400, {"error": "invalid_json"})
        if self.headers.get("Content-Type", "").startswith("application/json") is False:
            pass  # tolerant: Swift bridge sends JSON without the header

        message = str(body.get("message") or body.get("query") or "").strip()
        seat = str(body.get("seat") or "C001").strip()

        if not message:
            return self._send(400, {"error": "empty_message"})
        if len(message) > 4000:
            return self._send(413, {"error": "message_too_long"})

        # Structural gate — Clara's own law, fail closed.
        try:
            verify_structural_gate(seat_id=seat, operation_name="conductor_query")
        except ClaraSecurityFault as fault:
            _record_entry({"tool": "clara_conductor.gate", "cls": "A", "seat": seat, "status": "REFUSED", "reason": str(fault)})
            return self._send(403, {"ok": False, "error": "gate_refused", "detail": str(fault)})

        attempts = []
        answer = None
        used = None
        latency = None
        for conductor in CONDUCTORS:
            try:
                text, ms = query_conductor(conductor, message)
                attempts.append({"conductor": conductor["name"], "ok": bool(text), "latency_ms": round(ms, 1)})
                if text:
                    answer, used, latency = text, conductor, ms
                    break
            except Exception as exc:
                attempts.append({"conductor": conductor["name"], "ok": False, "error": str(exc)[:160]})

        if not answer:
            _record_entry({"tool": "clara_conductor.query", "cls": "C", "seat": seat, "status": "FAIL_CLOSED", "attempts": attempts})
            return self._send(503, {
                "ok": False,
                "error": "FAIL_CLOSED: no conductor reachable; no answer fabricated",
                "attempts": attempts,
            })

        # Collective voice — a reply that slips outside is refused, not shipped.
        # One corrective retry is allowed first: the conductor is asked to
        # restate in the collective voice. If it still slips, it is refused.
        violations = voice_violations(answer)
        if violations:
            correction = (
                message
                + "\n\n[COLLECTIVE VOICE CORRECTION] Restate your answer for the collective: "
                  "use 'We' and 'Our', never first-person singular ('I', 'my', 'me'), "
                  "never refer to yourself as an AI or a language model, and no brand names "
                  "other than our own. Keep every technical fact identical."
            )
            retry_answer = None
            retry_used = None
            retry_latency = None
            try:
                text2, ms2 = query_conductor(used, correction)
                if text2:
                    retry_answer, retry_used, retry_latency = text2, used, ms2
            except Exception as exc:
                attempts.append({"conductor": used["name"], "retry": True, "ok": False, "error": str(exc)[:160]})

            if retry_answer and not voice_violations(retry_answer):
                answer, used, latency = retry_answer, retry_used, retry_latency
                violations = []
                attempts.append({"conductor": used["name"], "retry": True, "ok": True, "corrected": True})
            else:
                _record_entry({"tool": "clara_conductor.query", "cls": "C", "seat": seat, "status": "REFUSED_VOICE", "violations": violations})
                return self._send(422, {
                    "ok": False,
                    "error": "collective_voice_violation: this turn is not the collective's voice and was not shipped",
                    "violations": violations,
                    "conductor": used["name"],
                })

        receipt = {
            "tool": "clara_conductor.query",
            "cls": "C",
            "seat": seat,
            "status": "CERTIFIED",
            "conductor": used["name"],
            "model": used["model"],
            "latency_ms": round(latency, 1),
            "timestamp_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        }
        _record_entry(receipt)
        append_knowledge({
            "timestamp_utc": receipt["timestamp_utc"],
            "seat": seat,
            "question": message[:400],
            "answer_excerpt": answer[:400],
            "conductor": used["name"],
            "model": used["model"],
        })
        return self._send(200, {
            "ok": True,
            "answer": answer,
            "conductor": used["name"],
            "model": used["model"],
            "plane": used["plane"],
            "latency_ms": round(latency, 1),
            "seat": seat,
            "attempts": attempts,
        })


def main() -> int:
    server = ThreadingHTTPServer((HOST, PORT), ClaraConductorHandler)
    print(f"Clara conductor gateway ONLINE at http://{HOST}:{PORT}")
    print(f"  identity : {load_identity()['name']} — {load_identity()['role']}")
    print(f"  conductors: {', '.join(c['model'] + ' @ ' + c['plane'] for c in CONDUCTORS)}")
    print("  routes    : POST /api/chat | GET /api/health | GET /api/roster | GET /api/telemetry")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
