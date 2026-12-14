#!/bin/sh
# Tests of the action's two scripts, without the Actions runtime:
#
#   sh github-action/test.sh
#
# resolve-version.sh: which release a ref asks for.
# run.sh:             the command line an input set becomes (IYL_ACTION_DRY_RUN).
set -u
here="$(cd "$(dirname "$0")" && pwd)"
failures=0

check() { # check <name> <expected> <actual>
  if [ "$2" = "$3" ]; then
    printf 'ok   %s\n' "$1"
  else
    printf 'FAIL %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3"
    failures=$((failures + 1))
  fi
}

version_for() { sh "$here/resolve-version.sh" "$1" "$2" 2>/dev/null; }

check "an exact tag pins that release" "1.2.3" "$(version_for '' v1.2.3)"
check "a prerelease tag pins that release" "1.2.3-rc.1" "$(version_for '' v1.2.3-rc.1)"
check "the major tag follows the latest" "" "$(version_for '' v1)"
check "a minor tag follows the latest" "" "$(version_for '' v1.2)"
check "a branch follows the latest" "" "$(version_for '' master)"
check "no ref follows the latest" "" "$(version_for '' '')"
check "an explicit version beats the ref" "2.0.0" "$(version_for v2.0.0 v1.2.3)"

noticed() { { sh "$here/resolve-version.sh" "$1" "$2" > /dev/null; } 2>&1; }
check "following v1 is silent" "" "$(noticed '' v1)"
check "following v1.2 is silent" "" "$(noticed '' v1.2)"
check "following a branch is said" "yes" "$(noticed '' master | grep -q 'not a release tag' && echo yes)"
check "an explicit version has no v" "2.0.0" "$(version_for 2.0.0 '')"

# args_of VAR=value ...: the arguments run.sh builds, one a line, joined by |.
args_of() {
  env -i PATH="$PATH" IYL_ACTION_DRY_RUN=1 RUNNER_TEMP=/t "$@" sh "$here/run.sh" | tr '\n' '|'
}

check "a url and typed inputs" \
  "http://h/|--duration|30s|--connections|64|--max-p99|250ms|--save|iyl-result.json|--markdown|/t/iyl-summary.md|" \
  "$(args_of INPUT_URL=http://h/ INPUT_DURATION=30s INPUT_CONNECTIONS=64 INPUT_MAX_P99=250ms)"

check "several urls, one a line, CRLF and blanks ignored" \
  "http://a/|http://b/|--save|iyl-result.json|--markdown|/t/iyl-summary.md|" \
  "$(args_of "INPUT_URL=$(printf '  http://a/ \r\n\r\nhttp://b/\r\n')")"

check "find-limit comes first" \
  "find-limit|http://h/|--max-p99|100ms|--save|iyl-result.json|--markdown|/t/iyl-summary.md|" \
  "$(args_of INPUT_COMMAND=find-limit INPUT_URL=http://h/ INPUT_MAX_P99=100ms)"

check "headers and assertions keep their spaces, one argument each" \
  "http://h/|--header|X-Run: a b c|--header|Accept: */*|--assert-json|.status == ok|--save|iyl-result.json|--markdown|/t/iyl-summary.md|" \
  "$(args_of INPUT_URL=http://h/ "INPUT_HEADERS=$(printf 'X-Run: a b c\nAccept: */*')" "INPUT_ASSERT_JSON=.status == ok")"

check "args: a flag, its value as written, a bare flag, a comment" \
  "http://h/|--stages|30s:100,1m:100-500|-H|X-A: b  c|--no-color|--save|iyl-result.json|--markdown|/t/iyl-summary.md|" \
  "$(args_of INPUT_URL=http://h/ "INPUT_ARGS=$(printf -- '# the load\n--stages   30s:100,1m:100-500\n-H X-A: b  c\n--no-color\n')")"

check "a value cannot become another argument or a command" \
  'http://h/|--bearer|a;touch /tmp/pwned $(id) `id`|--save|iyl-result.json|--markdown|/t/iyl-summary.md|' \
  "$(args_of INPUT_URL=http://h/ 'INPUT_ARGS=--bearer a;touch /tmp/pwned $(id) `id`')"
[ ! -e /tmp/pwned ] || { echo "FAIL the injection ran"; failures=$((failures + 1)); }

check "junit, a result file and a profile" \
  "--profile|ci|--save|out.json|--markdown|/t/iyl-summary.md|--junit|iyl.xml|" \
  "$(args_of INPUT_PROFILE=ci INPUT_RESULT_FILE=out.json INPUT_JUNIT=iyl.xml)"

status=0
env -i PATH="$PATH" INPUT_COMMAND=compare sh "$here/run.sh" >/dev/null 2>&1 || status=$?
check "an unknown command is a usage error" "2" "$status"

[ "$failures" = 0 ] || { echo "$failures failed"; exit 1; }
echo "all passed"
