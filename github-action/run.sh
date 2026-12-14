#!/bin/sh
# Builds iyl's command line from the INPUT_* variables action.yml exports,
# runs it, and publishes the result: the Markdown report on the job summary,
# the numbers as step outputs.
#
# The command line is assembled with `set --` and never passed through eval,
# so an input's value reaches iyl as one argument, verbatim: no quoting to get
# right, nothing a value can break out of.
#
# `args` is how every iyl option the typed inputs do not name is reached. One
# option a line, and everything after the option's name on its line is its
# value, as written (no quotes):
#
#   args: |
#     --stages 30s:100,1m:100-500,30s:0
#     -H X-Run: ${{ github.run_id }}
#     --assert-json .status == ok
#     --no-color
#
# A line that does not start with "-" is one positional argument; a line that
# starts with "#" is a comment.
#
# The outputs are written before iyl's own exit code is returned: a breached
# gate still fails the step, and `if: always()` steps can read the numbers.
#
# IYL_ACTION_DRY_RUN=1 prints the arguments, one a line, and runs nothing
# (github-action/test.sh).
set -eu

fail() {
  echo "iyl action: $*" >&2
  exit 2
}

# The non-blank lines of an input, trimmed. Windows runners hand multiline
# inputs over with CRLF line ends.
lines() {
  printf '%s\n' "$1" | tr -d '\r' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e '/^$/d'
}

command="${INPUT_COMMAND:-run}"
case "$command" in
  run | find-limit) ;;
  *) fail "command is '$command'; it has to be run or find-limit" ;;
esac

if [ "$command" = find-limit ]; then set -- find-limit; else set --; fi

# The loops below are inline, not a helper: `set --` inside a function would
# change the function's arguments and not these.
while IFS= read -r line; do
  [ -n "$line" ] || continue
  set -- "$@" "$line"
done <<EOF
$(lines "${INPUT_URL:-}")
EOF

# Typed inputs: one option each, set only when given.
[ -z "${INPUT_REQUESTS:-}" ] || set -- "$@" --requests "$INPUT_REQUESTS"
[ -z "${INPUT_DURATION:-}" ] || set -- "$@" --duration "$INPUT_DURATION"
[ -z "${INPUT_CONNECTIONS:-}" ] || set -- "$@" --connections "$INPUT_CONNECTIONS"
[ -z "${INPUT_RATE:-}" ] || set -- "$@" --rate "$INPUT_RATE"
[ -z "${INPUT_STAGES:-}" ] || set -- "$@" --stages "$INPUT_STAGES"
[ -z "${INPUT_WARMUP:-}" ] || set -- "$@" --warmup "$INPUT_WARMUP"
[ -z "${INPUT_MAX_P95:-}" ] || set -- "$@" --max-p95 "$INPUT_MAX_P95"
[ -z "${INPUT_MAX_P99:-}" ] || set -- "$@" --max-p99 "$INPUT_MAX_P99"
[ -z "${INPUT_MAX_FAIL_RATE:-}" ] || set -- "$@" --max-fail-rate "$INPUT_MAX_FAIL_RATE"
[ -z "${INPUT_MIN_RPS:-}" ] || set -- "$@" --min-rps "$INPUT_MIN_RPS"
[ -z "${INPUT_BASELINE:-}" ] || set -- "$@" --baseline "$INPUT_BASELINE"
[ -z "${INPUT_CONFIG:-}" ] || set -- "$@" --config "$INPUT_CONFIG"
[ -z "${INPUT_PROFILE:-}" ] || set -- "$@" --profile "$INPUT_PROFILE"

while IFS= read -r line; do
  [ -n "$line" ] || continue
  set -- "$@" --header "$line"
done <<EOF
$(lines "${INPUT_HEADERS:-}")
EOF

while IFS= read -r line; do
  [ -n "$line" ] || continue
  set -- "$@" --assert-json "$line"
done <<EOF
$(lines "${INPUT_ASSERT_JSON:-}")
EOF

# The free-form options, last, so a repeated option is the one written here.
while IFS= read -r line; do
  [ -n "$line" ] || continue
  case "$line" in
    "#"*) ;;
    -*)
      flag="${line%%[[:space:]]*}"
      value="${line#"$flag"}"
      value="${value#"${value%%[![:space:]]*}"}"
      if [ -n "$value" ]; then set -- "$@" "$flag" "$value"; else set -- "$@" "$flag"; fi
      ;;
    *) set -- "$@" "$line" ;;
  esac
done <<EOF
$(lines "${INPUT_ARGS:-}")
EOF

result="${INPUT_RESULT_FILE:-iyl-result.json}"
temp="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
summary_file="$temp/iyl-summary.md"
rm -f "$summary_file" "$result"
set -- "$@" --save "$result" --markdown "$summary_file"
if [ -n "${INPUT_JUNIT:-}" ]; then set -- "$@" --junit "$INPUT_JUNIT"; fi

if [ "${IYL_ACTION_DRY_RUN:-}" = 1 ]; then
  printf '%s\n' "$@"
  exit 0
fi

command -v iyl >/dev/null 2>&1 || fail "iyl is not on PATH (did the install step run?)"

code=0
iyl "$@" || code=$?

# The Markdown report on the job's summary page.
if [ "${INPUT_SUMMARY:-true}" = true ] && [ -n "${GITHUB_STEP_SUMMARY:-}" ] && [ -f "$summary_file" ]; then
  cat "$summary_file" >> "$GITHUB_STEP_SUMMARY"
fi

# The numbers, when the report was written and jq is here to read it.
output() { [ -n "${GITHUB_OUTPUT:-}" ] && printf '%s=%s\n' "$1" "$2" >> "$GITHUB_OUTPUT"; return 0; }
output exit-code "$code"
if [ -f "$result" ]; then
  output result-file "$result"
  if command -v jq >/dev/null 2>&1; then
    read_json() { jq -r "$1 // empty" "$result" | tr -d '\r'; }
    output verdict "$(read_json '.verdict.reason')"
    if [ "$command" = find-limit ]; then
      output limit "$(read_json '.result.limit_per_second')"
      output status "$(read_json '.result.status')"
    else
      output requests "$(read_json '.summary.requests')"
      output requests-per-second "$(read_json '.summary.requests_per_second')"
      output failure-rate-percent "$(read_json '.summary.failure_rate_percent')"
      # The latencies the gates read: measured from when each request was due.
      output p50-ms "$(read_json '.corrected_latency_ms.p50')"
      output p95-ms "$(read_json '.corrected_latency_ms.p95')"
      output p99-ms "$(read_json '.corrected_latency_ms.p99')"
    fi
  else
    echo "iyl action: jq is not installed, so only exit-code and result-file are set as outputs" >&2
  fi
fi

exit "$code"
