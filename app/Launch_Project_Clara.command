#!/usr/bin/env bash
# Launch_Project_Clara.command — Unified Startup Sequence
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$DIR/.." && pwd)"

echo "=================================================="
echo "      PROJECT CLARA — ENTERPRISE SYSTEM BOOT      "
echo "=================================================="
echo "[*] Working Tree: $PROJECT_ROOT"

# 1. Start MARS & MTPO Autonomous Engine in Background
PID_FILE="$PROJECT_ROOT/core/mars_daemon.pid"
if [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
    echo "[✓] MARS/MTPO Daemon is already active (PID: $(cat "$PID_FILE"))"
else
    echo "[*] Booting MARS / MTPO autonomous daemon..."
    python3 "$PROJECT_ROOT/core/orchestrator.py" --daemon > /dev/null 2>&1 &
    DAEMON_PID=$!
    echo $DAEMON_PID > "$PID_FILE"
    echo "[✓] MARS/MTPO Daemon online with PID: $DAEMON_PID"
fi

# 2. Launch Enterprise Studio Interface
echo "[*] Opening Project Clara Enterprise Studio..."
open "$DIR/src/index.html"

echo "[+] Project Clara System activated and autonomous."
