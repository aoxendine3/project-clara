#!/usr/bin/env python3
"""core/memory_compactor.py — Semantic Memory Compaction & Knowledge Ledger
Distills raw telemetry and tool logs into tangible project knowledge:
- Extracts concrete agent configurations, mandates, and active work states.
- Retains distinct system decisions, retrieval contexts, and benchmark results.
- Discards high-frequency repetitive cycle noise (pure timestamp heartbeats).
- Preserves full cryptographic archives while maintaining a searchable knowledge base.
"""

import os
import sys
import json
import time
import hashlib
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(PROJECT_ROOT))

from tcs_harness import tcs_record

DEFAULT_LOG = PROJECT_ROOT / "tcs_harness.log"
ARCHIVE_DIR = PROJECT_ROOT / "core" / "archives"
KNOWLEDGE_LEDGER = PROJECT_ROOT / "core" / "knowledge_ledger.json"
DEFAULT_WINDOW_SIZE = 100

def extract_tangible_record(raw_entry: dict) -> dict:
    """Filters out noise and extracts meaningful, project-pertinent context."""
    tool = raw_entry.get("tool_name", "")
    args_str = raw_entry.get("args", "")
    
    # Meaningful categories: Configuration, State Writes, Reasoning, Retrieval
    if tool in ["config_copy_write", "agent_state_write"]:
        return {
            "type": "AGENT_STATE",
            "timestamp": raw_entry.get("timestamp"),
            "tool": tool,
            "content": args_str
        }
    elif tool in ["llm_mock", "retrieval"]:
        return {
            "type": "KNOWLEDGE_QUERY",
            "timestamp": raw_entry.get("timestamp"),
            "tool": tool,
            "content": args_str
        }
    elif tool == "reasons_eval_gate":
        return {
            "type": "GATE_VERIFICATION",
            "timestamp": raw_entry.get("timestamp"),
            "tool": tool,
            "content": args_str
        }
    return None

@tcs_record(tool_name="compact_working_memory", cls="A")
def compact_memory(log_path: Path = DEFAULT_LOG, window_size: int = DEFAULT_WINDOW_SIZE) -> dict:
    if not log_path.is_file():
        return {"status": "SKIPPED", "reason": "Log file not found"}

    with log_path.open("r") as f:
        lines = [line.strip() for line in f if line.strip()]

    total_records = len(lines)
    parsed_entries = []
    for l in lines:
        try:
            parsed_entries.append(json.loads(l))
        except Exception:
            pass

    # Extract tangible persistent knowledge across all records
    tangible_entries = []
    for entry in parsed_entries:
        tangible = extract_tangible_record(entry)
        if tangible:
            tangible_entries.append(tangible)

    # Update persistent Knowledge Ledger
    existing_ledger = []
    if KNOWLEDGE_LEDGER.is_file():
        try:
            with KNOWLEDGE_LEDGER.open("r") as f:
                existing_ledger = json.load(f)
        except Exception:
            existing_ledger = []

    # Deduplicate tangible knowledge by signature
    seen_signatures = {
        hashlib.sha256(json.dumps(item.get("content")).encode()).hexdigest()
        for item in existing_ledger
    }

    new_tangibles_added = 0
    for item in tangible_entries:
        sig = hashlib.sha256(json.dumps(item.get("content")).encode()).hexdigest()
        if sig not in seen_signatures:
            seen_signatures.add(sig)
            existing_ledger.append(item)
            new_tangibles_added += 1

    KNOWLEDGE_LEDGER.parent.mkdir(parents=True, exist_ok=True)
    with KNOWLEDGE_LEDGER.open("w") as f:
        json.dump(existing_ledger, f, indent=2)

    # Perform bounded window rotation on the raw active log
    if total_records <= window_size:
        return {
            "status": "NOMINAL",
            "total_records": total_records,
            "tangible_ledger_total": len(existing_ledger),
            "new_tangibles_added": new_tangibles_added
        }

    archive_count = total_records - window_size
    records_to_archive = lines[:archive_count]
    retained_records = lines[archive_count:]

    ARCHIVE_DIR.mkdir(parents=True, exist_ok=True)
    archive_timestamp = int(time.time() * 1000)
    archive_file = ARCHIVE_DIR / f"ledger_archive_{archive_timestamp}.jsonl"

    archive_content = "\n".join(records_to_archive) + "\n"
    archive_sha256 = hashlib.sha256(archive_content.encode("utf-8")).hexdigest()

    with archive_file.open("w") as f:
        f.write(archive_content)

    tmp_active = log_path.with_suffix(".tmp")
    with tmp_active.open("w") as f:
        f.write("\n".join(retained_records) + "\n")
    tmp_active.replace(log_path)

    summary_file = ARCHIVE_DIR / "compaction_index.json"
    history = []
    if summary_file.is_file():
        try:
            with summary_file.open("r") as f:
                history = json.load(f)
        except Exception:
            history = []

    history.append({
        "timestamp": archive_timestamp,
        "archive_file": archive_file.name,
        "records_archived": archive_count,
        "sha256": archive_sha256,
        "retained_records": len(retained_records),
        "tangible_ledger_count": len(existing_ledger)
    })

    with summary_file.open("w") as f:
        json.dump(history, f, indent=2)

    return {
        "status": "COMPACTED",
        "archived_records": archive_count,
        "retained_records": len(retained_records),
        "archive_file": str(archive_file),
        "sha256": archive_sha256,
        "tangible_ledger_total": len(existing_ledger),
        "new_tangibles_added": new_tangibles_added
    }

def main():
    res = compact_memory()
    print(json.dumps(res, indent=2))

if __name__ == "__main__":
    main()
