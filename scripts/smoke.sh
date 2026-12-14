#!/bin/sh
# Runs a built iyl binary against a local server and checks what a release
# must get right: it starts, it measures, it fails a build when a gate is
# breached, and (when asked) it speaks TLS with the machine's own root store.
#
#   scripts/smoke.sh path/to/iyl
#
# IYL_SMOKE_HTTPS=https://example.com/   also run against this HTTPS URL
#
# Needs python3 (or python) for the local server.
set -eu

bin="${1:-}"
[ -x "$bin" ] || { echo "usage: smoke.sh <iyl binary>" >&2; exit 2; }

python="$(command -v python3 || command -v python)" || { echo "smoke.sh: python is needed for the local server" >&2; exit 2; }
port="${IYL_SMOKE_PORT:-8765}"
work="$(mktemp -d)"
"$python" -m http.server "$port" --bind 127.0.0.1 --directory "$work" >/dev/null 2>&1 &
server=$!
trap 'kill $server 2>/dev/null || true; rm -rf "$work"' EXIT
url="http://127.0.0.1:$port/"

echo "== version"
"$bin" --version | grep -q '^iyl [0-9]'

echo "== wait for the server"
tries=0
until "$bin" "$url" -n 1 --no-progress --no-annotations -o quiet >/dev/null 2>&1; do
  tries=$((tries + 1))
  [ "$tries" -lt 30 ] || { echo "smoke.sh: the local server never answered" >&2; exit 1; }
  sleep 0.5
done

echo "== measures"
"$bin" "$url" -n 100 -c 4 --no-progress --no-annotations --json > "$work/result.json"
grep -q '"requests": 100' "$work/result.json"
grep -q '"failed": 0' "$work/result.json"

echo "== a breached gate is exit 1"
status=0
"$bin" "$url" -n 20 -c 2 --no-progress --no-annotations --max-p99 1ns -o quiet || status=$?
[ "$status" = 1 ] || { echo "smoke.sh: a breached gate exited $status, not 1" >&2; exit 1; }

echo "== an unreachable target is exit 3"
status=0
"$bin" http://127.0.0.1:1/ -n 1 --no-progress --no-annotations -o quiet || status=$?
[ "$status" = 3 ] || { echo "smoke.sh: an unreachable target exited $status, not 3" >&2; exit 1; }

if [ -n "${IYL_SMOKE_HTTPS:-}" ]; then
  echo "== https: $IYL_SMOKE_HTTPS"
  # The network is not ours: three tries before it counts against the binary.
  tries=0
  until "$bin" "$IYL_SMOKE_HTTPS" -n 5 -c 1 --no-progress --no-annotations -o quiet; do
    tries=$((tries + 1))
    [ "$tries" -lt 3 ] || { echo "smoke.sh: https failed three times" >&2; exit 1; }
    sleep 2
  done
fi

echo "smoke: ok"
