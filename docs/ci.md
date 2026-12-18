# In CI

## Gates

Any breached gate exits 1. Latency limits are milliseconds, or a time with
its unit (`1.5s`).

| Flag | Breached when |
|---|---|
| `--max-p50`, `--max-p75`, `--max-p90`, `--max-p95`, `--max-p99`, `--max-p999 MS` | that percentile is above MS |
| `--max-avg MS` | the average is above MS |
| `--max-latency MS` | the slowest request took longer |
| `--min-rps N` | throughput is below N requests a second |
| `--max-fail-rate PCT` | more than PCT percent of requests failed (HTTP or transport); default 0, see below |
| `--fail-on-error` | any request failed |
| `--fail-on-transport-error` | any request got no HTTP answer |
| `--fail-on-rate-miss` | the run attained less than 99% of `--rate` |
| `--max-assertion-fail-rate PCT` | more than PCT percent of the answers judged broke an [assertion](ci.md#assertions); always evaluated when there are assertions, default 0 |
| `--url-threshold 'PATTERN METRIC VALUE'` | METRIC, over the URLs containing PATTERN, breaches VALUE |
| `--stage-threshold 'N METRIC VALUE'` | METRIC, over the requests due in stage N (from 1) of [`--stages`](stages.md), breaches VALUE |
| `--baseline PATH` | p50, p99 or throughput regressed more than `--max-regression` percent (default 10) against an earlier JSON report |

A failed request breaches the run even when no gate names failures: without
that, an answer that is fast and wrong would pass every latency gate, and a
target answering nothing but `503`s would look its fastest. The default is a
`max-fail-rate` gate of 0, reported like any other. It reads the failures
other than broken [assertions](#assertions), which `--max-assertion-fail-rate`
holds. Any `max-fail-rate` of its own (global, `--url-threshold` or
`--stage-threshold`) or `--fail-on-error` replaces it; `--max-fail-rate 100`
turns it off, and `--success-status` says which statuses count as a success.

A `--url-threshold` whose pattern matches none of the URLs under load is a
usage error, so a renamed endpoint fails the build instead of quietly losing
its gate.

## JUnit and GitHub annotations

CI systems already know how to show a test that failed. `--junit PATH` writes
the run as a JUnit report beside whatever else is printed (`-o junit` prints it
instead): one test suite, and a test case for

- `run`, an error when the run did not end as asked (`target_unreachable`,
  `interrupted`, `terminated`);
- every gate evaluated, named by its flag (`max-p99`, `max-fail-rate [/search]`,
  `baseline p99`), a failure when it breached, with what it read and the limit:
  `corrected_p99 3.46s <= 300.0ms`;
- every assertion, a failure when more than `--max-assertion-fail-rate` percent
  of the answers broke it, with how many did and the first sentence it failed with.

The suite's properties carry the numbers a dashboard may plot: requests, req/s,
failure rate, p50, p99, the exit code.

```yaml
- run: iyl http://localhost:3000/api -d 30s --max-p99 250 --junit iyl.xml
- uses: mikepenz/action-junit-report@v5
  if: always()
  with:
    report_paths: iyl.xml
```

Under GitHub Actions, iyl also writes [workflow
commands](https://docs.github.com/actions/reference/workflow-commands-for-github-actions)
on standard error, so a breach is an annotation on the run rather than a line to
find in a log: an `::error` for each gate breached, each assertion past its
tolerance and an unreachable target, a `::warning` for a run cut short, and one
`::notice` with the run in a line. It is on when `GITHUB_ACTIONS` is `true`;
`--annotations` and `--no-annotations` decide it elsewhere. Standard output is
untouched, so `-o json` or `-o markdown` still pipe cleanly.

## Comparing two runs

`--baseline` holds a run to an earlier report as it ends. To hold two reports
that already exist against each other, with no run, as a step of its own:

```sh
iyl compare perf/baseline.json result.json --max-regression 5
```

It lists every number both reports have, before, after and the change, and
exits 1 when p50, p99 or throughput is worse by more than `--max-regression`
percent (default 10), 2 when a file is missing or is not a report, 0 otherwise.
Latencies are read as the gates read them: corrected when both runs were paced
with `--rate`, service time otherwise. `-o json` and `-o markdown` write the
same comparison for a machine or a job summary. A host called `compare` is
written `http://compare`.

## Assertions

A `200` that carries the wrong answer is a failure, and a load test that
counts it as a success is measuring a fast error page. An assertion says what
a body must hold; an answer that breaks one counts as failed, and the run
fails unless the breaking stays within `--max-assertion-fail-rate` (default
0: a single broken answer fails it).

```sh
iyl http://localhost:3000/orders/1 -d 30s -c 32 \
  --assert-json '.status == ok' \
  --assert-json '.items[0].price < 20' \
  --assert-json '.error missing' \
  --assert-body-not-contains 'Traceback'
```

| Flag | The body must |
|---|---|
| `--assert-json 'PATH OP [VALUE]'` | hold, at PATH, a value that satisfies OP; repeatable |
| `--assert-body-contains TEXT` | hold TEXT; repeatable |
| `--assert-body-not-contains TEXT` | not hold TEXT; repeatable |
| `--assert-max-body BYTES` | (not an assertion) how much of a body is kept to be judged, default 1048576 |
| `--max-assertion-fail-rate PCT` | (not an assertion) the share of judged answers that may break one, default 0 |

A PATH is `.key`, `[index]` (negative counts from the end) and `["odd key"]`
steps, with an optional leading `$`: `.data.items[0].name`. The operators are
`==`, `!=`, `<`, `<=`, `>`, `>=` (numbers), `contains` (text in a string, or
an element of an array), `exists` and `missing` (these two take no value). A
VALUE is JSON when it reads as JSON (`5`, `true`, `null`, `"ok"`, `[1,2]`) and
text when it does not (`ok`); write `"5"` to compare with the string `5`.

- Only an answer whose status counted as a success is judged; a failed status
  is already a failure, and its error page would only add noise. With `-L`, the
  answer judged is the last one.
- The body is read into a buffer of its own, up to `--assert-max-body`. A body
  cut there still satisfies `--assert-body-contains` if the text is in what was
  kept, but fails every JSON assertion, saying so.
- Judging happens after the request's clock stops: assertions are never part of
  a latency. They do cost the load generator CPU, so a run with them reaches a
  lower rate (parsing JSON, about a fifth of the throughput against a tiny
  body on one 16-thread loopback run; text assertions cost less).
- Every assertion is listed in the report with how many answers it judged and
  failed, and the first sentence it failed with: `got 3` for a value, `no value at
  that path`, `the body is not JSON`.

## Exit codes

| Code | Meaning |
|---|---|
| `0` | the run finished and every gate held |
| `1` | a gate was breached |
| `2` | usage or configuration error: a bad flag, URL, file or certificate |
| `3` | the target was unreachable: no HTTP answer at all, and at least one transport error |
| `130` | interrupted (SIGINT) |
| `143` | terminated (SIGTERM) |

A breached gate outranks a signal; an unreachable target outranks a gate,
since there was nothing to measure. The JSON report carries the same as
`verdict.exit_code` and `verdict.reason`.

## GitHub Actions

```yaml
- name: Load test
  uses: sdogruyol/iyl@v1
  with:
    url: http://localhost:3000/api
    duration: 30s
    rate: 500
    max-p99: 250ms
    baseline: perf/baseline.json
    args: --fail-on-rate-miss
```

The Markdown report lands in the job's summary; the JSON report is the next
run's baseline. [The action](github-action.md) has every input and output.
Without it, the same run is

```yaml
- run: curl -fsSL https://raw.githubusercontent.com/sdogruyol/iyl/master/scripts/install.sh | sh
- run: |
    iyl http://localhost:3000/api -d 30s -q 500 \
      --max-p99 250ms --fail-on-rate-miss \
      --baseline perf/baseline.json --save result.json \
      -o markdown >> "$GITHUB_STEP_SUMMARY"
```
