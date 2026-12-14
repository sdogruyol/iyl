#!/usr/bin/env bash
# Throughput of iyl (and of wrk and oha, where installed) against iyi's
# own HTTP server, as the median of RUNS runs with the spread beside it:
#
#   scripts/bench.sh                      # bin/iyl and bin/target_server, built first
#   RUNS=5 DURATION=5 CONNS=128 scripts/bench.sh
#
# A load generator measured on a busy machine is noise, not a number: run this
# on a quiet one. The server and the clients are pinned to separate halves of
# the cores when taskset is there, so that they do not fight for them.
set -euo pipefail
cd "$(dirname "$0")/.."

RUNS=${RUNS:-5}
DURATION=${DURATION:-3}
CONNS=${CONNS:-128}
PORT=${PORT:-3990}
IYL=${IYL:-bin/iyl}
SERVER=${SERVER:-bin/target_server}

mkdir -p bin
[ -x "$IYL" ] || iyi build --release -o "$IYL" iyl.iyi
[ -x "$SERVER" ] || iyi build --release -o "$SERVER" test/support/target_server.iyi

cores=$(nproc)
server_pin=""; client_pin=""; workers=$cores; server_workers=0
if command -v taskset >/dev/null && [ "$cores" -ge 4 ]; then
  half=$((cores / 2))
  server_pin="taskset -c 0-$((half - 1))"
  client_pin="taskset -c ${half}-$((cores - 1))"
  workers=$((cores - half))
  server_workers=$half
fi

$server_pin "$SERVER" "$PORT" "$server_workers" >/dev/null 2>&1 &
server=$!
trap 'kill $server 2>/dev/null || true' EXIT
sleep 1
url="http://127.0.0.1:$PORT/"

median() { sort -n | awk '{a[NR]=$1} END {print (NR % 2) ? a[(NR + 1) / 2] : (a[NR / 2] + a[NR / 2 + 1]) / 2}'; }
spread() { sort -n | awk 'NR == 1 {lo = $1} {hi = $1} END {printf "%.0f - %.0f", lo, hi}'; }

# measure NAME COMMAND...: prints a Markdown row from RUNS runs of a command
# that writes one requests-a-second number to standard output.
measure() {
  local name=$1; shift
  local results=()
  for _ in $(seq "$RUNS"); do results+=("$("$@")"); done
  local med spr
  med=$(printf '%s\n' "${results[@]}" | median)
  spr=$(printf '%s\n' "${results[@]}" | spread)
  printf '| %s | %.0f | %s |\n' "$name" "$med" "$spr"
}

run_iyl()      { $client_pin "$IYL" "$url" -d "${DURATION}s" -c "$CONNS" -w "$1" --no-progress --no-color --json | grep -m1 '"requests_per_second"' | tr -dc '0-9.'; echo; }
run_wrk()      { $client_pin wrk -t "$workers" -c "$CONNS" -d "${DURATION}s" "$url" | awk '/Requests\/sec/ {print $2}'; }
run_oha()      { $client_pin oha -c "$CONNS" -z "${DURATION}s" --no-tui --output-format json "$url" | grep -o '"requestsPerSec": *[0-9.]*' | head -1 | tr -dc '0-9.'; echo; }

echo "Target: iyi's own HTTP server, 2-byte answers, $server_workers workers; $cores cores, $CONNS connections, ${DURATION}s runs, median of $RUNS."
echo
echo "| Tool | Requests/s (median) | Spread |"
echo "|---|---:|---|"
for w in $(printf '%s\n' 1 4 8 "$workers" | sort -un); do
  [ "$w" -le "$workers" ] || continue
  measure "iyl -w $w" run_iyl "$w"
done
command -v wrk >/dev/null && measure "wrk -t $workers" run_wrk || true
command -v oha >/dev/null && measure "oha" run_oha || true
