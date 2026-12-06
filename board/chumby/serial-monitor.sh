#!/bin/bash
#
# Serial access helper for the Chumby One (see HARDWARE.md).
#
# Usage:
#   ./board/chumby/serial-monitor.sh watch                 # interactive screen session
#   ./board/chumby/serial-monitor.sh send '<cmd>' [secs]   # one command, print reply
#
# Env overrides: CHUMBY_SERIAL (default /dev/ttyUSB0), CHUMBY_BAUD (default 115200).

PORT="${CHUMBY_SERIAL:-/dev/ttyUSB0}"
BAUD="${CHUMBY_BAUD:-115200}"

case "${1:-watch}" in
    watch)
        exec screen "$PORT" "$BAUD"
        ;;
    send)
        shift
        cmd="${1:?usage: serial-monitor.sh send '<cmd>' [wait-seconds]}"
        wait_s="${2:-5}"
        python3 - "$PORT" "$BAUD" "$cmd" "$wait_s" <<'PYEOF'
import sys, time
import serial

port, baud, cmd, wait_s = sys.argv[1], int(sys.argv[2]), sys.argv[3], float(sys.argv[4])
s = serial.Serial(port, baud, timeout=0.5)
s.reset_input_buffer()
s.write(cmd.encode() + b"\n")
deadline = time.time() + wait_s
out = []
while time.time() < deadline:
    chunk = s.read(4096)
    if chunk:
        out.append(chunk.decode(errors="replace"))
    else:
        time.sleep(0.1)
print("".join(out))
s.close()
PYEOF
        ;;
    *)
        echo "usage: serial-monitor.sh watch | send '<cmd>' [wait-seconds]" >&2
        exit 2
        ;;
esac
