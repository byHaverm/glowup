#!/bin/bash
# Start or stop the moving RGB light around the screen edges.
# Usage: ./glow.sh start | stop | restart
set -euo pipefail
cd "$(dirname "$0")"

BIN=./edge-glow
NAME=edge-glow   # the process name; only our program is called exactly this

start() {
  if pgrep -x "$NAME" >/dev/null; then
    echo "Already running (pid $(pgrep -x "$NAME" | paste -sd' ' -))."
    return
  fi
  if [[ ! -x $BIN || EdgeGlow.swift -nt $BIN ]]; then
    echo "Building..."
    swiftc -O EdgeGlow.swift -o "$BIN"
  fi
  nohup "$BIN" >/dev/null 2>&1 &
  sleep 0.5
  if pgrep -x "$NAME" >/dev/null; then
    echo "Glow on (pid $(pgrep -x "$NAME"))."
  else
    echo "Glow did not start. Run $BIN directly to see the error."
    exit 1
  fi
}

stop() {
  if ! pgrep -x "$NAME" >/dev/null; then
    echo "Not running."
    return
  fi
  pkill -x "$NAME"
  echo "Glow off."
}

case "${1:-}" in
  start) start ;;
  stop) stop ;;
  restart) stop; sleep 0.3; start ;;
  *) echo "Usage: $0 start|stop|restart"; exit 1 ;;
esac
