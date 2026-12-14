# iyl

**HTTP load testing that tells the truth, built for CI.** One native binary,
written in [iyi](https://iyi.dev): it drives every core, measures latency the
way a user feels it, and turns a run into an exit code a pipeline can act on.

```console
$ iyl http://localhost:3000/api -d 30s -c 64 --max-p99 250ms
```

- **Honest latency.** Under `--rate`, every request is also timed from the
  slot the schedule gave it, so a target that stalls is charged for the queue
  it caused instead of looking faster ([below](#honest-latency)).
- **Gates, not graphs.** `--max-p99`, `--min-rps`, `--max-fail-rate` and the
  rest exit 1 when breached; `--url-threshold` scopes a gate to some URLs;
  `--baseline` fails a run that regressed against an earlier one.
- **Exit codes that mean something.** A slow service (1), a broken command
  line (2) and a target that never answered (3) are different failures.
- **Where the time went.** DNS, connect and TLS per new connection; time to
  first byte and total per response; per status, per URL, per error kind.
- **Reports for machines and people.** Text with color, JSON with a versioned
  schema, CSV one row per run, and Markdown for a job summary or a pull
  request. `--save` keeps the JSON beside any of them.
- **Multi-core.** Connections are spread over worker threads, each worker's
  connections taking turns on it, nothing shared but a handful of atomics.
- **HTTP/1.1 done carefully.** Keep-alive, bodies framed by length, chunks or
  close, read through one fixed buffer per connection and never kept;
  redirects, proxies (`CONNECT` for https), Basic and Bearer credentials,
  cookies, custom success codes, request deadlines.

## Install

iyl is built from source with the iyi toolchain, 0.22.0 or later
([install iyi](https://github.com/iyilang/iyi#install)):

```sh
git clone https://github.com/sdogruyol/iyl && cd iyl
mkdir -p bin && iyi build --release -o bin/iyl iyl.iyi
bin/iyl --version
```

The result is a single executable with no runtime to install and no OpenSSL:
TLS is iyi's own.

## Usage

```console
$ iyl [options] <url>...
```

```sh
# 10,000 requests over 100 connections
iyl http://localhost:3000 -n 10000 -c 100

# 30 seconds at a steady 500 requests a second, gated on the honest p99
iyl http://localhost:3000/api -d 30s -q 500 --max-p99 250 --fail-on-rate-miss

# POST JSON, warm up first, never wait more than 2s on one request
iyl http://localhost:3000/orders -d 1m -c 32 -m POST \
  --content-type application/json -b '{"sku":"A-1","qty":2}' \
  --warmup 5s --request-timeout 2s

# Several endpoints in turn, each with its own gate
iyl --urls-file urls.txt -d 30s -c 50 \
  --url-threshold "/search max-p99 400" \
  --url-threshold "/orders max-fail-rate 0.5" \
  --min-rps 2000
```

`iyl --help` lists every option:

| Load | |
|---|---|
| `-n, --requests N` | send N requests in all |
| `-d, --duration TIME` | run for TIME: `30`, `30s`, `2m`, `1h30m`, `500ms` (default 10s). With `-n` too, the run ends at whichever comes first |
| `-c, --connections N` | connections open at once (default 10); the open file limit is raised toward its hard limit when N needs it, and a hard limit too low for N is a usage error (2), not a run of failed connects |
| `-w, --workers N` | threads driving them (default: the cores, at most one per connection) |
| `-q, --rate R` | requests a second across all connections, fractions allowed |
| `--stages SPEC` | a load that changes over the run, [below](#stages): `30s:100,1m:100-500,30s:0` |
| `--warmup TIME` | load without measuring first; its connections stay open for the run |
| `--timeout TIME` | bound on each connect, read and write (default 10s, `0` for none) |
| `--request-timeout TIME` | bound on a whole request, redirects and body included |
| `--disable-keepalive` | a new connection for every request, its setup counted |
| `-L, --follow-redirects` | follow 3xx answers, as one request (`--max-redirects N`, default 10) |

| Request | |
|---|---|
| `-m, --method METHOD` | HTTP method (default GET) |
| `-b, --body TEXT`, `--body-file PATH`, `--body-stdin` | request body |
| `-H, --header 'K: V'` | header, repeatable |
| `--content-type TYPE` | Content-Type of the body |
| `-a, --basic-auth USER:PASS`, `--bearer TOKEN` | credentials |
| `--cookie NAME=VALUE` | cookie, repeatable |
| `--user-agent TEXT`, `--host-header HOST` | override those headers |
| `--urls-file PATH` | URLs one a line, optionally after a method: `POST https://...` |
| `--random-path` | a random segment on every path, to get past caches |
| `--proxy URL` | send through an HTTP proxy, `user:pass@` for its credentials |
| `--cacert PATH` | trust the CA certificates in this PEM file instead of the system's |
| `--success-status LIST` | statuses that count as success (default `200-299`), e.g. `200-299,304` |

| Output | |
|---|---|
| `-o, --output-format FMT` | `text`, `json`, `csv`, `markdown`, `junit` or `quiet` (`--json` for short) |
| `--save PATH` | also write the JSON report to PATH |
| `--junit PATH` | also write a [JUnit XML report](#junit-and-github-annotations) to PATH |
| `--annotations`, `--no-annotations` | GitHub Actions [workflow commands](#junit-and-github-annotations) on stderr (default: when `GITHUB_ACTIONS` is `true`) |
| `--timeline-interval TIME` | width of a slice of the report's [timeline](#timeline) (default `1s`, at least `100ms`) |
| `--progress`, `--no-progress` | live line on stderr (default: when stderr is a terminal) |
| `--no-color` | plain text; `NO_COLOR` does the same |

| Config | |
|---|---|
| `--config PATH`, `--no-config` | read this file instead of `iyl.toml`, or none ([below](#configuration-file)) |
| `--profile NAME` | apply `[profile.NAME]` of the file over its top level |

A URL without a scheme is `http://`; credentials written in a URL
(`http://user:pass@host/`) are sent as Basic.

## Configuration file

A run that CI repeats belongs in a file the repository keeps. `iyl.toml` in
the working directory is read when there is one; `--config PATH` reads another
and `--no-config` none. A key is a long flag without its dashes, and nothing
else: `max-p99 = "250ms"` is `--max-p99 250ms`, so there is no second
vocabulary to learn, and the flag's own code checks the value (its refusals
name the flag).

```toml
# iyl.toml
url = "http://localhost:3000/api"
duration = "30s"
connections = 64
rate = 500
max-p99 = "250ms"
fail-on-rate-miss = true
assert-json = [".status == ok", ".error missing"]
junit = "iyl.xml"

[headers]
Authorization = "Bearer ${API_TOKEN}"

[profile.soak]
duration = "1h"
connections = 200
max-p99 = "400ms"
```

```sh
iyl                      # the file as it is
iyl --profile soak       # [profile.soak] over the top level
iyl -c 8 --max-p99 100ms # the command line over both
```

- **The command line wins.** The file's flags are read first, the command line's
  after, so a scalar on the command line replaces the file's, and so does a
  gate (`max-p99` is one gate, not two). A URL on the command line replaces the
  file's `url`/`urls`. Repeated keys (`header`, `cookie`, `assert-*`,
  `url-threshold`, `[headers]`) add up instead.
- **Values.** Strings and numbers as the flag takes them (`duration = "30s"` or
  `warmup = 2`); `true`/`false` for the switches (`follow-redirects`,
  `random-path`, `fail-on-*`, `progress`, `annotations`, `color`, and
  `keepalive = false` for `--disable-keepalive`; `latency-correction` too);
  an array or one string for a repeated key. `url` or `urls` name the targets,
  each `URL` or `METHOD URL`. `[headers]` is a table of names and values.
  Paths (`body-file`, `save`, `junit`, ...) are relative to where iyl runs.
- **Profiles.** `[profile.NAME]` holds the keys that differ for a run chosen with
  `--profile NAME`: its scalars override the top level's, its repeated keys
  add to them, its `urls` replace them. Every profile is checked on every run,
  so a typo in the one that runs at night is found by the one that does not.
- **Secrets stay out of the file.** `${NAME}` in a string is the environment
  variable's value, and one that is not set is an error, not an empty string.
  `$${` is a literal `${`. Only the profile in use has its variables looked up.
- **Not in a file:** `--help`, `--version`, `--body-stdin`, `--json` and the
  config flags themselves. `--help` and `--version` read no file, so a broken
  one never hides them. A file that is wrong is a usage error (exit 2), naming
  the file and, for TOML, the line.

The JSON report says which file configured the run: `config.config_file`.

## Honest latency

A load tester that measures from the moment it sends a request has a blind
spot exactly where it matters. When the target stalls, the connections that
would have sent requests are stuck waiting, nothing is sent, and so nothing
slow is measured: the report shows the fast answers from before and after
the stall. A target that stops answering for a second looks *better*. This is
coordinated omission.

Give iyl a rate and it keeps a schedule: request *k* is due at
`start + k / rate`, whatever happened before it. Slots are handed out on that
fixed timeline, never re-anchored to "now", so a stall leaves a backlog rather
than a gap, and each request is timed twice:

- **service** — from when it was actually sent to the last byte of its answer:
  what the server spent;
- **corrected** — from when it was *due* to the last byte: what a user who
  arrived on schedule waited.

Their difference is the **send delay**, reported on its own. The schedule also
says how many requests fell due and how many were sent; the rest are
**skipped**, so a run can never claim a rate it did not reach.

Here is a target that takes 200 ms per request, asked for 50 a second on one
connection:

```text
Latency           avg      p50      p90      p95      p99    p99.9      max
  service      200.8ms  201.6ms  201.6ms  203.6ms  203.6ms  203.6ms  203.7ms
  corrected      1.83s    1.84s    3.27s    3.46s    3.46s    3.46s    3.46s
  send delay     1.63s    1.63s    3.08s    3.26s    3.26s    3.26s    3.26s

Schedule
  requested 50/s · attained 5.0/s (10.0%)
  scheduled 150 · issued 20 · skipped 130 · worst send delay 3.26s

Gates
  ✘ max-p99                  corrected_p99 3.46s <= 300.0ms
  ✘ fail-on-rate-miss        attainment_percent 9.95 >= 99.00
```

The service p99 of 204 ms is true and would have passed a 300 ms gate; it is
also not what anyone experienced. Latency gates read the corrected numbers
whenever `--rate` is set; `--latency-correction off` makes them read service
time. Without `--rate` there is no schedule, and the two are the same.

## Stages

A load that is one rate for thirty seconds tells you whether the service holds
that rate. The question that comes before a capacity decision is where it
stops: how it behaves as the load climbs, whether it recovers after a spike.
`--stages` is the schedule of `--rate` with the rate changing as the run goes:

```sh
iyl http://localhost:3000/api -c 64 \
  --stages "30s:100,1m:100-500,30s:500,30s:0,30s:100" \
  --stage-threshold "2 max-p99 400ms" --stage-threshold "5 max-p99 150ms"
```

Each stage is `LENGTH:RATE`, in requests a second across all connections: a
rate alone holds it, `FROM-TO` ramps in a straight line, and a rate of `0` is
a pause, so the stage after it shows the service coming back. Fractions are
fine (`1m:0.5`), and the last stage cannot be a pause. The run lasts as long as
the stages do (a shorter `--duration`, or `--requests`, ends it sooner), and
`--stages` replaces `--rate`.

It is a schedule in the sense the [honest latency](#honest-latency) section
means: request *k* is due when the requests the stages ask for, counted from
the start, reach *k*, whatever happened before it, so a service that stalls in
a ramp is charged for the backlog and a run can never claim a rate it did not
reach. Latency is measured, and gated, from when each request was due.

```text
Stages  (latency corrected)
    #   length         rate        due       sent      req/s   failed        p50        p99
    1       2s        200/s        400        400      200.0    0.00%      316us     2.85ms
    2       2s   200-1000/s      1,200      1,200      600.0    0.00%      251us     3.06ms
    3       2s          0/s          0          0        0.0    0.00%        0us        0us
    4       2s        500/s      1,000      1,000      500.4    0.00%      259us     3.24ms
```

A request belongs to the stage it was *due* in, so a stall during a ramp is
reported against the stage that asked for the load, not the one that happened
to be running when the answer came. `--stage-threshold 'N METRIC VALUE'` is a
[gate](#gates) over one stage's requests (`METRIC` as for `--url-threshold`;
`min-rps` reads the time the run spent in that stage). The JSON report holds
the same rows as `stages`, and the [timeline](#timeline) shows the pauses as a
run of dots.

`stages` is a key of [`iyl.toml`](#configuration-file) too, as one string or as a list of
them:

```toml
stages = ["30s:100", "1m:100-500", "30s:0"]
```

## Finding the limit

`iyl find-limit` answers the question that comes before a capacity decision:
the highest rate at which the service still holds its gates. It takes every
option of a run (the URLs, the gates, the assertions, the config file) and
chooses the one thing a run is given, the rate.

```sh
iyl find-limit http://localhost:3000/api -c 64 -d 10s --max-p99 100ms --max-fail-rate 0.1
```

```text
iyl find-limit 1.0.0  http://127.0.0.1:3940/spin/10
  trials of 2s · 32 connections · from 40/s · within 5% · at most 12 trials

   #         rate      attained        p99   failed
   1         40/s        40.3/s    16.35ms    0.00%  ✔
   2         80/s        80.1/s    13.73ms    0.00%  ✔
   3        160/s        99.3/s      1.23s    0.00%  ✘  max-p99: corrected_p99 1.23s <= 100.0ms; fail-on-rate-miss: attainment_percent 62.06 >= 99.00
   4        120/s        91.5/s    713.3ms    0.00%  ✘  max-p99: ...
   5        100/s        99.0/s    29.54ms    0.00%  ✔
   6        110/s        99.3/s    222.7ms    0.00%  ✘  max-p99: ...
   7        105/s        99.2/s    126.3ms    0.00%  ✘  max-p99: ...

LIMIT  holds 100/s; 105/s does not
      7 trials, exit 0, limit
```

(That target does 10 ms of work a request on one thread: its limit is 100 a second.)

Each trial is a paced run at one rate, judged like any run: by the gates, by the
assertions, and by the rate itself. A trial that fell short of the rate it was
asked for (`fail-on-rate-miss`, always on here) did not hold it, whatever its
latencies say: a service that queues instead of failing would otherwise pass
every rate. Latency is the corrected one (see [honest latency](#honest-latency)),
so a service that stalls is charged for the queue it made.

The search doubles from `--from` while a rate holds, halves if the first one does
not, and then closes in on the rate between the last that held and the first that
did not, until they are within `--precision` percent of each other or the trials
run out.

| Flag | |
|---|---|
| `--from RATE` | the first rate, requests a second (default 100) |
| `--to RATE` | never try a rate above this (default none) |
| `--precision PCT` | stop when the rate that held and the one that did not are within PCT percent (default 5) |
| `--max-trials N` | trials at most (default 12) |
| `--min-limit RATE` | exit 1 if the limit found is lower |
| `-d, --duration TIME` | the length of a trial (default 10s); `--warmup` is before each |
| `-o`, `--save PATH` | `text` (a line a trial as it finishes), `json`, `markdown` or `quiet`; `--save` writes the JSON |

How it ends, as `result.status` in the JSON and in the last line:

| Status | Means | Exit |
|---|---|---|
| `limit` | a rate held and the next one up did not, and they are close | 0 |
| `bracket` | the same, but the trials ran out before they were close | 0 |
| `capped` | it held up to `--to`, as high as it was asked to go | 0 |
| `unbounded` | it held at every rate tried and never failed: raise `--max-trials`, `--from` or `--to` | 0 |
| `none` | not even 1 a second held | 1 |
| below `--min-limit` | a limit was found, but it is lower than the minimum | 1 |
| `target_unreachable`, `interrupted`, `terminated` | the search stopped at that trial | 3, 130, 143 |

Read the result as a measurement, not a constant. Every trial is one sample, so
a rate close to the limit may pass one run and fail the next; the gap
`--precision` leaves is about that noise, and the table shows every trial. Give
it connections enough to carry the rate (about the rate times the latency, `-c`),
or the generator, not the service, is what saturates: a trial that cannot reach
its rate fails it. To check that a service still sustains one rate, a paced run
with `--rate` and the gates is one trial, and cheaper; `--min-limit` is for
asking the search to find out.

`--stages` and `--requests` are refused (the search chooses the rate, and trials
are a length, not a count); a `rate` in `iyl.toml` is replaced.

## Timeline

A run's numbers are one number each, and a stall is a thing that happens at
a moment. The report also keeps the run a slice at a time (one second, or
`--timeline-interval`), every request in the slice its answer ended in:

```text
Timeline  1s a cell, 13 cells
  req/s ▇████████████  peak 10.0
  p99   ▂▂▃▃▄▄▅▅▆▆▇▇█  worst 6.56s (corrected)
```

That is a target that takes 100 ms a request, asked for 20 a second on one
connection: it answers 10 a second all along while the corrected p99 climbs,
second after second, with the backlog. A dot in the first line would be a
slice in which nothing was answered.

The JSON report's [`timeline`](#reports) holds the slices themselves, empty
ones included, with the corrected p99 under `--rate`; a slice's
`requests_per_second` is its requests over the interval. A run keeps at most 3,600 slices; answers past
the last are counted in it, and `capped` says so.

## In CI

### Gates

Any breached gate exits 1. Latency limits are milliseconds, or a time with
its unit (`1.5s`).

| Flag | Breached when |
|---|---|
| `--max-p50`, `--max-p75`, `--max-p90`, `--max-p95`, `--max-p99`, `--max-p999 MS` | that percentile is above MS |
| `--max-avg MS` | the average is above MS |
| `--max-latency MS` | the slowest request took longer |
| `--min-rps N` | throughput is below N requests a second |
| `--max-fail-rate PCT` | more than PCT percent of requests failed (HTTP or transport) |
| `--fail-on-error` | any request failed |
| `--fail-on-transport-error` | any request got no HTTP answer |
| `--fail-on-rate-miss` | the run attained less than 99% of `--rate` |
| `--max-assertion-fail-rate PCT` | more than PCT percent of the answers judged broke an [assertion](#assertions); always evaluated when there are assertions, default 0 |
| `--url-threshold 'PATTERN METRIC VALUE'` | METRIC, over the URLs containing PATTERN, breaches VALUE |
| `--stage-threshold 'N METRIC VALUE'` | METRIC, over the requests due in stage N (from 1) of [`--stages`](#stages), breaches VALUE |
| `--baseline PATH` | p50, p99 or throughput regressed more than `--max-regression` percent (default 10) against an earlier JSON report |

A `--url-threshold` whose pattern matches none of the URLs under load is a
usage error, so a renamed endpoint fails the build instead of quietly losing
its gate.

### JUnit and GitHub annotations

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

### Comparing two runs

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

### Assertions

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

### Exit codes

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

### GitHub Actions

```yaml
- name: Load test
  run: |
    iyl http://localhost:3000/api -d 30s -q 500 \
      --max-p99 250 --fail-on-rate-miss \
      --baseline perf/baseline.json --save result.json \
      -o markdown >> "$GITHUB_STEP_SUMMARY"
```

The Markdown report lands in the job's summary; `result.json` is the next
run's baseline.

## Reports

`--json` prints one document; every key is always present, `null` where it
does not apply. All latencies are milliseconds.

| Key | |
|---|---|
| `schema_version` | `1`; moves only when a key changes meaning or goes away |
| `tool`, `title`, `mode` | `{name, version}`, the URL (or the first and a count), and `duration`, `requests` or `both` |
| `config` | workers, connections, requests, duration, warmup, rate, stages, method, keep-alive, redirects, latency correction, timeouts, success statuses, config_file |
| `summary` | requests, responses, ok, failed (HTTP), transport_errors, abandoned (in flight when the run was cut), redirects, elapsed_seconds, requests_per_second, failure_rate_percent |
| `rate` | requested and attained rate, attainment_percent, scheduled, issued and skipped requests, max_send_delay_ms; all but `attained_per_second` null without `--rate` |
| `transfer` | total body bytes as received, per response, per second |
| `latency_ms`, `corrected_latency_ms`, `send_delay_ms` | count, avg, min, max, stdev, p50, p75, p90, p95, p99, p999 |
| `phases_ms` | `dns`, `connect`, `tls` (per new connection), `ttfb`, `total` (per response): count, avg, min, max, p50, p95, p99 |
| `histogram` | ten bars, each the same ratio wide: start_ms, end_ms, count, percent |
| `stages` | under `--stages`, per stage: stage, start_seconds, length_seconds, rate_from, rate_to, requests_due, requests, attained_per_second, failed, transport_errors, failure_rate_percent and service and corrected p50 and p99; `null` otherwise |
| `statuses` | per status: code, count, percent, success, avg_ms, p50_ms, p95_ms, p99_ms |
| `transport_errors` | per kind: category, count, percent, one sample message |
| `assertions` | with assertions: answers_judged, answers_failed, failure_rate_percent, max_failure_rate_percent, and per assertion its text, kind, evaluated, failed and one sample sentence; `null` otherwise |
| `timeline` | the run a slice at a time: interval_seconds, capped, and per slice start_seconds, requests, requests_per_second, failed, transport_errors, p50_ms, p99_ms and corrected_p99_ms (the last only under `--rate`); a slice with no answer has null latencies |
| `urls` | per URL with more than one URL (up to 1000): requests, responses, failures, rate and latencies; `null` otherwise |
| `baseline` | with `--baseline`: the path, the allowed regression, and before/after/change for each metric compared |
| `gates` | `passed`, and every gate `evaluated` and `breached`: name, scope, metric, comparator, limit, actual, passed |
| `verdict` | exit_code, and reason: `passed`, `gate_breached`, `target_unreachable`, `interrupted`, `terminated` |

Transport errors are one of a fixed vocabulary, so a pipeline can match on
them: `dns_failure`, `connect_refused`, `connect_timeout`, `connect_failed`,
`read_timeout`, `write_timeout`, `request_timeout`, `connection_reset`,
`connection_closed`, `tls_error`, `proxy_error`, `protocol_error`, `other`.
A request whose kept connection the server had closed while idle is sent
again once on a new one, when its method is idempotent, and is not counted
as a failure.

`-o csv` writes a header and one row: the summary, the latency
percentiles and the answers that broke an assertion, ready to be appended to a history file.

## How it works

Each worker is a task on iyi's pool of threads (`spawn_parallel`), and each
of its connections is a task on that worker, taking turns at every wait on
the network. What all workers read — the plan, built once from the command
line — is immutable, which the compiler checks (`Share`, SPEC.md III.4.4):
the only things they write together are the atomics behind the schedule, the
request count and the progress line. Each worker records into its own
histograms without a lock; they are merged once, at the end.

Latencies go into log-bucketed histograms, 1% wide from a microsecond to an
hour, with Welford's mean and variance, so percentiles cost no samples and
workers merge exactly. A response is parsed where it lies in the
connection's buffer: status, framing and the few headers that matter are
read off the bytes, and the body is counted on its way past.

TLS is iyi's own (TLS 1.3, and 1.2 for a server that speaks no newer). A server's certificate is
always checked: against the system's roots, or the CA certificates `--cacert`
names. There is deliberately no switch to skip the check; a test server's CA
goes in `--cacert` instead.

## Performance

`iyl http://127.0.0.1:3901/ -d 3s -c 128 -w N` against iyi's own HTTP server
on the same machine (Windows 11, 12 virtual CPUs under QEMU, loopback, both
built `--release`, 2-byte answers), the median of three runs:

| `-w` | requests a second | p50 | p99 |
|---:|---:|---:|---:|
| 1 | 18,554 | 5.95 ms | 26.7 ms |
| 4 | 100,912 | 0.88 ms | 5.95 ms |
| 8 | 181,637 | 0.54 ms | 2.94 ms |
| 12 | 184,178 | 0.57 ms | 2.63 ms |

One worker reaches 96% of what a bare loop of socket writes and reads, with
no parsing and no recording, reaches on the same machine and connections
(19,266 a second): measuring costs little. Past 8 workers the client and the
target fight for the same 12 cores and throughput stops rising: `-w` is a
dial, and a number worth reading is one taken where raising it no longer
helps.

These are loopback numbers on one virtual machine, a ceiling for the load
generator rather than a claim about any network.

## Development

```sh
iyi test                                         # every test/*_test.iyi
iyi run test/support/target_server.iyi -- 3000   # a target to point iyl at
mkdir -p bin && iyi build -o bin/iyl iyl.iyi && bin/iyl http://127.0.0.1:3000/bytes/1024 -d 5s
```

The end-to-end tests run iyl against servers in their own process: plain,
TLS under a test CA (`test/fixtures`), and a proxy that tunnels.

| Module | |
|---|---|
| `iyl.iyi` | the entry point |
| `iyl/cli` | the command line, read into a plan |
| `iyl/config`, `iyl/settings` | `iyl.toml`, turned into the flags it stands for |
| `iyl/plan` | the immutable plan every worker shares, and the request bytes |
| `iyl/target` | URLs and redirect locations |
| `iyl/engine` | workers, connections, the schedule, warmup, signals, progress |
| `iyl/wire` | HTTP/1.1 over TCP and TLS: connect, send, parse, count |
| `iyl/tally` | what a worker records |
| `iyl/histogram` | log-bucketed latency histograms |
| `iyl/check` | assertions on a body, read and judged |
| `iyl/timeline` | the run a slice at a time |
| `iyl/search`, `iyl/limit` | `iyl find-limit`: the search, and the trials it runs |
| `iyl/pacing` | `--stages`: when each request of a changing rate is due |
| `iyl/compare` | `iyl compare`: two reports against each other |
| `iyl/ci` | the JUnit report and GitHub annotations |
| `iyl/verdict` | gates, the baseline comparison, the exit code |
| `iyl/report` | text, JSON, CSV and Markdown |
| `iyl/duration` | `1h30m` and friends |

## License

MIT
