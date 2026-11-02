#!/usr/bin/env bash
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
echo "[*] Launching Project Clara Enterprise Studio..."
open "$DIR/src/index.html"
