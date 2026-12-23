#!/bin/bash
# Start or stop Edge Glow, or send it an agent status.
# Usage: ./glow.sh start | stop | restart
#        ./glow.sh notify idle | thinking | waiting | done | error
set -euo pipefail
cd "$(dirname "$0")"

BIN=./edge-glow
NAME=edge-glow   # the process name; only our program is called exactly this

start() {
  if pgrep -x "$NAME" >/dev/null; then
    echo "Already running (pid $(pgrep -x "$NAME" | paste -sd' ' -))."
    return
  fi
  if [[ ! -x $BIN || -n $(find Sources -name '*.swift' -newer "$BIN") ]]; then
    echo "Building..."
    swiftc -O Sources/*.swift -o "$BIN"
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

# Uses macOS's own notifyutil, so it is instant and does nothing when Edge Glow is not running.
notify() {
  case "${1:-}" in
    idle|thinking|waiting|done|error) notifyutil -p "com.edgeglow.status.$1" ;;
    *) echo "Usage: $0 notify idle|thinking|waiting|done|error"; exit 1 ;;
  esac
}

case "${1:-}" in
  start) start ;;
  stop) stop ;;
  restart) stop; sleep 0.3; start ;;
  notify) notify "${2:-}" ;;
  *) echo "Usage: $0 start|stop|restart|notify <state>"; exit 1 ;;
esac
