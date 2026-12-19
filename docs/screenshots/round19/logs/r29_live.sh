#!/bin/bash
# Round 19 (round29) live launch: capture stdout/stderr separately and timed screenshots.
mkdir -p /tmp/r29_logs
rm -f /tmp/r29_logs/live_*.png /tmp/r29_logs/live_out.log /tmp/r29_logs/live_err.log
T0=$(python3 -c 'import time;print(time.time())')
cd "$HOME/AetherSpaceProgram" || exit 1
/Applications/Godot.app/Contents/MacOS/Godot --path "$HOME/AetherSpaceProgram" --resolution 844x390 > /tmp/r29_logs/live_out.log 2> /tmp/r29_logs/live_err.log &
PID=$!
shot() {
  local el="$1"
  python3 - "$T0" "$el" <<'EOF'
import sys,time
t0=float(sys.argv[1]); el=float(sys.argv[2])
d=t0+el-time.time()
if d>0: time.sleep(d)
EOF
  local now=$(python3 -c 'import time;print(round(time.time()-'"$T0"',2))')
  local out=$(printf "/tmp/r29_logs/live_%05.1f.png" "$now")
  screencapture -x "$out"
  echo "SHOT target=${el}s actual=${now}s file=${out}"
}
for el in 1 3 5 7 9 11 14 20 30 40 50 58 64 70 76 82; do shot "$el"; done
echo "PID_ALIVE=$(kill -0 $PID 2>/dev/null && echo yes || echo no)"
kill $PID 2>/dev/null
sleep 1
pkill -f "Godot --path $HOME/AetherSpaceProgram" 2>/dev/null
echo "EXIT=0"
