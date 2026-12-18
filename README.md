<p align="center">
  <img src="assets/banner.svg" alt="iyl: HTTP load testing that tells the truth" width="920">
</p>

<p align="center">
  <b>Most load testers tell you how fast your server answers.<br>iyl tells you how long your users waited, and fails the build when it's too long.</b>
</p>

<p align="center">
  <a href="https://github.com/sdogruyol/iyl/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/sdogruyol/iyl/ci.yml?style=flat-square&label=CI"></a>
  <img alt="Platforms" src="https://img.shields.io/badge/Linux%20%C2%B7%20macOS%20%C2%B7%20Windows-tested%20on%20every%20push-0a98b4?style=flat-square">
  <img alt="Single binary" src="https://img.shields.io/badge/single%20binary-5.5%20MB%20%C2%B7%20no%20OpenSSL-3fe0a8?style=flat-square">
  <img alt="iyi" src="https://img.shields.io/badge/built%20with-iyi%200.22+-3fe0a8?style=flat-square">
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/github/license/sdogruyol/iyl?style=flat-square"></a>
  <a href="https://github.com/sdogruyol/iyl"><img alt="Stars" src="https://img.shields.io/github/stars/sdogruyol/iyl?style=flat-square&label=%E2%98%85&color=gold"></a>
</p>

<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="#four-ways-a-load-test-lies">Four lies</a> ·
  <a href="#your-p99-is-lying-to-you">Honest latency</a> ·
  <a href="#dont-guess-your-capacity-ask">Find the limit</a> ·
  <a href="#cicd">CI/CD</a> ·
  <a href="#how-iyl-compares">Compare</a> ·
  <a href="#faq">FAQ</a> ·
  <a href="docs/">Docs</a>
</p>

<br>

<table>
  <tr>
    <td width="33%" valign="top">
      <h3>🎯 Honest</h3>
      <p>Latency is timed from when each request was <i>due</i>, not from when it got sent. A target that stalls can't make its own numbers look better.</p>
    </td>
    <td width="33%" valign="top">
      <h3>🔎 Curious</h3>
      <p><code>iyl find-limit</code> asks your service how much it can take: the highest rate that still holds your gates, in a handful of trials.</p>
    </td>
    <td width="33%" valign="top">
      <h3>🚦 Built for pipelines</h3>
      <p>Gates, assertions on the answer, JUnit, GitHub annotations, and exit codes that mean something. One native binary, on three operating systems.</p>
    </td>
  </tr>
</table>

---

## Quick start

```bash
curl -fsSL https://raw.githubusercontent.com/sdogruyol/iyl/master/scripts/install.sh | sh     # see Installation for Windows, Docker, Actions
iyl http://localhost:3000 -d 30s -c 64 --max-p99 250ms
```

Thirty seconds, 64 connections, and an exit code that is `1` when the p99 goes over 250 ms, or when any request fails: a fast `500` is not a pass. That is the whole setup.

<p align="center">
  <img src="assets/demo.svg" alt="iyl against a target that stalls: the server's own p99 looks fine, the latency a user waited does not, and the gate fails the build" width="860">
</p>

<p align="center"><sub>A real run, not a mock-up: a target that takes 200 ms a request, asked for 50 a second on one connection.<br>The server's 201 ms is true. The 1.84 s a user waited is what iyl reports, and what the gate reads.</sub></p>

---

## Four ways a load test lies

Your load tester says it went fine. Here are four runs where it didn't.

Each is a real run: [oha](https://github.com/hatoo/oha) 1.16.0 and iyl 1.1.0, one after the other, against the same server ([`test/support/target_server.iyi`](test/support/target_server.iyi)) on one Windows 11 machine. oha is a good tool, and every number it printed is true. The trouble is what a pipeline does with a number nobody reads: it reads the exit code.

### 1. The server got slow, and the latency stayed fine

A target that takes 200 ms a request, asked for 50 a second on one connection, for 10 s.

| | oha | iyl |
|---|---|---|
| p99 | 212.2 ms | **9.77 s** corrected · 205.7 ms service |
| Rate | 5.0 req/s | requested 50/s · attained 5.0/s (10.0%) · 445 skipped |
| `--max-p99 500ms` | not a flag: exit 0 | **FAIL**, exit 1 |

Every request really was served in about 200 ms. But the ones that went out late had waited up to 9.6 s for their turn, and 445 never went out at all; only a tool that times from when a request was *due* counts that wait. oha can too, with `--latency-correction` (it reported a p99 of 8.88 s here), but it is off by default and nothing turns the number into an exit code. More in [Your p99 is lying to you](#your-p99-is-lying-to-you).

### 2. Every request failed, and the run looked its fastest

A target that answers `500` to everything, 64 connections, 5 s.

| | oha | iyl |
|---|---|---|
| Summary | `Success rate: 100.00%`, 93,604 req/s | `Succeeded 0 (0.00%)`, 528,291 failed |
| p99 | 6.11 ms | 2.88 ms |
| `--max-p99 250ms` | not a flag: exit 0 | **FAIL**, exit 1 (`max-fail-rate 100.00 <= 0.00`) |

A `500` is the fastest answer a server can give, so a broken deploy makes every percentile look better. oha's success rate counts the answers that arrived. The `[500] 471486 responses` line is there below it, for a person to notice, and `--stats-success-breakdown` splits the latencies by it; the exit code is 0 either way. iyl fails the run on any failed request unless you allow some with `--max-fail-rate`.

### 3. Every answer was `200`, and every answer was empty

A target that answers `200` with no body, 16 connections, 5 s.

| | oha | iyl |
|---|---|---|
| Summary | `Success rate: 100.00%`, `[200] 356334 responses` | 313,571 answers judged, 313,571 broke `.status == ok`: *the body is not JSON* |
| `--assert-json '.status == ok'` | not a flag: exit 0 | **FAIL**, exit 1 |

A status code says the server answered, not that it answered right. iyl knows what right looks like once you tell it, in one flag. The check runs after the clock stops, so it is never part of a latency.

### 4. You asked for 1,000 a second and tested 80

A target that takes 100 ms a request, asked for 1,000 a second on 8 connections (at most 80 a second), for 5 s.

| | oha | iyl |
|---|---|---|
| Rate | 79.7 req/s | requested 1,000/s · attained 79.2/s (7.9%) · 4,520 skipped |
| p99 | 112.9 ms | **5.49 s** corrected · 104.5 ms service |
| `--fail-on-rate-miss` | not a flag: exit 0 | **FAIL**, exit 1 (`attainment_percent 7.92 >= 99.00`) |

oha's 79.7 req/s is the truth; it just isn't held against the 1,000 you asked for. A load test that did not send the load proves nothing about that load, so iyl says what it skipped, every run, and `--fail-on-rate-miss` makes it a gate.

<details>
<summary>Run them yourself</summary>

```bash
iyi run test/support/target_server.iyi -- 3000 &

# 1. A slow server
oha -q 50 -c 1 -z 10s --no-tui http://127.0.0.1:3000/slow/200
iyl http://127.0.0.1:3000/slow/200 -q 50 -c 1 -d 10s --max-p99 500ms

# 2. Fast failures
oha -c 64 -z 5s --no-tui http://127.0.0.1:3000/status/500
iyl http://127.0.0.1:3000/status/500 -c 64 -d 5s --max-p99 250ms

# 3. A 200 with nothing in it
oha -c 16 -z 5s --no-tui http://127.0.0.1:3000/bytes/0
iyl http://127.0.0.1:3000/bytes/0 -c 16 -d 5s --assert-json '.status == ok'

# 4. A rate that was never reached
oha -q 1000 -c 8 -z 5s --no-tui http://127.0.0.1:3000/slow/100
iyl http://127.0.0.1:3000/slow/100 -q 1000 -c 8 -d 5s --fail-on-rate-miss
```

Your numbers will differ; the exit codes will not.

</details>

---

## Why iyl?

Plenty of tools can send a lot of requests. iyl is built for the moment a number has to be *true* before it is allowed to fail a build.

| You ask | iyl answers |
|---------|-------------|
| "Did my deploy make it slower?" | Gates that fail the build, a `--baseline` that fails a regression, `iyl compare` for two saved runs |
| "Is that p99 even honest?" | Every request is timed from when it was due, so a stall can't hide |
| "It returned 200, but was it right?" | Assertions on the body: `--assert-json '.status == ok'` |
| "How much can it take?" | `iyl find-limit` searches for the highest rate that holds your gates |
| "What happens as load climbs? Does it recover?" | `--stages "30s:100,1m:100-500,30s:0,30s:100"`, reported and gated per stage |
| "Where do the results go?" | Text, JSON with a versioned schema, CSV, Markdown for the job summary, JUnit XML, GitHub annotations |
| "Can the flags live in the repo?" | An `iyl.toml` with profiles and `${ENV}` secrets, read by the same code as the flags |
| "Will it run where my CI runs?" | One native binary for Linux, macOS and Windows. TLS is built in. No OpenSSL, no runtime |

If you need a graph on your laptop, use wrk. If you need to **fail a pipeline when p99 goes over 200 ms, and be sure that p99 is honest**, use iyl.

---

## Features

- ⚡ **Multi-core** by default (`-w`), concurrent connections (`-c`), duration or request-count mode
- 🎯 **Honest latency**: corrected percentiles, send delay, and schedule accounting (requested, attained, scheduled, issued, skipped)
- 🚦 **A gate for every number**: `--max-p50` … `--max-p999`, `--max-avg`, `--max-latency`, `--min-rps`, `--max-fail-rate`, per endpoint with `--url-threshold`, per stage with `--stage-threshold`
- ✅ **Assertions on bodies**: JSON paths (`.items[0].price < 20`, `.error missing`) and text, judged after the clock stops
- 🔎 **`iyl find-limit`**: your service's limit, by doubling and bisection, with a minimum you can gate on
- 📈 **Stages**: steps, straight-line ramps and pauses on a fixed schedule
- 🕒 **A timeline** of the run, a second at a time, in the report and as a sparkline
- 🔁 **`--baseline` and `iyl compare`**: fail when p50, p99 or throughput regressed against an earlier run
- 🧾 **Reports for machines and people**: text, JSON, CSV, Markdown, **JUnit XML** and **GitHub annotations**
- 🔍 **Phase breakdown**: DNS, connect, TLS and time to first byte
- 🗂️ **Per URL, per status, per error kind**, never one global number
- 🧰 **`iyl.toml`** with `[profile.*]` and `${ENV}`; the command line always wins
- 🚦 **Exit codes that mean something**: a slow service (1), a broken command line (2) and a target that never answered (3) are different failures
- 🌐 **HTTP/1.1 done carefully**: keep-alive, length/chunked/close framing, redirects, proxies (`CONNECT` for https), cookies, Basic and Bearer, request deadlines
- 🔒 **Its own TLS** (1.3, and 1.2 where a server needs it), `--cacert`, and no switch to skip verification, on purpose
- 🖥️ **Cross-platform**: built and tested on Linux, macOS and Windows on every push

---

## Your p99 is lying to you

Most load testers time a request from the moment it is *sent*. That sounds reasonable until the target stalls: while it is frozen nothing new gets sent, so nothing slow gets recorded, and the report shows the fast answers from before and after. **A target that stops answering makes the numbers look better.** It is called coordinated omission, and it is not a rounding error.

Give iyl a rate and it keeps a schedule that no delay can move. Every request is timed twice, from the send (**service**) and from when it was *due* (**corrected**), and the gates read the corrected one.

<p align="center">
  <img src="assets/honest-latency.svg" alt="p99 per second while a target freezes for 1.5 seconds: timed from the send the whole run has a p99 of 47 ms and passes a 100 ms gate; timed from when each request was due it is 1.43 s and fails" width="860">
</p>

<p align="center"><sub>A real run: 200 requests a second asked for, 16 connections, a target frozen for 1.5 s at t = 4 s.</sub></p>

| | Timed from the send | iyl (from when it was due) |
|---|---|---|
| p99 of the run | 47 ms | **1.43 s** |
| Requests answered in the freeze second | 1 of the 200 asked for | all 200 still count, each charged for its wait |
| `--max-p99 100ms` | **PASS**, exit 0 | **FAIL**, exit 1 |

Read the last row twice. Same run, same server, same outage. The 47 ms is *true*, the requests really were served fast once they got out, and it is not what a single user experienced. The outage lives in the waiting.

And you can see it happen. The report keeps the run a second at a time:

```text
Latency           avg      p50      p90      p95      p99    p99.9      max
  service      24.56ms    336us  41.85ms  42.27ms  44.43ms    1.49s    1.50s
  corrected    229.4ms   1.00ms    1.00s    1.25s    1.43s    1.49s    1.50s
  send delay   204.9ms    510us  914.8ms    1.16s    1.35s    1.40s    1.42s

Timeline  1s a cell, 10 cells
  req/s ▅▅▅▅▁▄█▅▅▅  peak 391.0
  p99   ▁▁▁▁▁█▆▁▁▁  worst 1.50s (corrected)

Schedule
  requested 200/s · attained 200.1/s (100.0%)
  scheduled 2,000 · issued 2,000 · skipped 0 · worst send delay 1.42s
```

The freeze is the dip in `req/s`, then the backlog draining; the tail is the spike in `p99`. iyl also says how much it did *not* send: a run can never claim a rate it didn't reach, and `--fail-on-rate-miss` turns that into a gate. More in [docs/honest-latency.md](docs/honest-latency.md).

---

## Don't guess your capacity. Ask.

`iyl find-limit` takes every option of a run and chooses the one thing a run is given: the rate. It tries rates, judges each by your gates *and by whether the rate was actually attained*, and closes in on the highest one that holds.

```bash
iyl find-limit http://localhost:3000/api -c 64 -d 10s --max-p99 100ms --max-fail-rate 0.1
```

```text
iyl find-limit 1.0.0  http://127.0.0.1:3940/spin/10
  trials of 2s · 32 connections · from 40/s · within 5% · at most 12 trials

   #         rate      attained        p99   failed
   1         40/s        40.3/s    16.35ms    0.00%  ✔
   2         80/s        80.1/s    13.73ms    0.00%  ✔
   3        160/s        99.3/s      1.23s    0.00%  ✘  max-p99: corrected_p99 1.23s <= 100.0ms; …
   4        120/s        91.5/s    713.3ms    0.00%  ✘  max-p99: corrected_p99 713.3ms <= 100.0ms; …
   5        100/s        99.0/s    29.54ms    0.00%  ✔
   6        110/s        99.3/s    222.7ms    0.00%  ✘  max-p99: corrected_p99 222.7ms <= 100.0ms; …
   7        105/s        99.2/s    126.3ms    0.00%  ✘  max-p99: corrected_p99 126.3ms <= 100.0ms; …

LIMIT  holds 100/s; 105/s does not
```

That target does 10 ms of work a request on one thread, so its limit is exactly 100 a second. Seven trials found it. Put `--min-limit 800` on the command and a CI job fails the day the service can no longer carry 800. See [docs/find-limit.md](docs/find-limit.md).

## Load that behaves like traffic

```bash
iyl http://localhost:3000/api -c 64 \
  --stages "30s:100,1m:100-500,30s:500,30s:0,30s:100" \
  --stage-threshold "2 max-p99 400ms" --stage-threshold "5 max-p99 150ms"
```

Each stage is `LENGTH:RATE`: a rate holds, `FROM-TO` ramps in a straight line, `0` is a pause so the next stage shows the service *recovering*. A request is counted in the stage it was due in, so a stall during a ramp is charged to the stage that asked for the load:

```text
Stages  (latency corrected)
    #   length         rate        due       sent      req/s   failed        p50        p99
    1       2s        200/s        400        400      200.0    0.00%      316us     2.85ms
    2       2s   200-1000/s      1,200      1,200      600.0    0.00%      251us     3.06ms
    3       2s          0/s          0          0        0.0    0.00%        0us        0us
    4       2s        500/s      1,000      1,000      500.4    0.00%      259us     3.24ms
```

See [docs/stages.md](docs/stages.md).

## A `200` is not a pass

```bash
iyl http://localhost:3000/orders/1 -d 30s -c 32 \
  --assert-json '.status == ok' \
  --assert-json '.items[0].price < 20' \
  --assert-json '.error missing' \
  --assert-body-not-contains 'Traceback'
```

An answer that breaks one counts as failed. The report lists every assertion with how many answers it judged, how many broke it, and the first sentence it failed with (`got 3`, `no value at that path`). Judging happens after the clock stops, so assertions never become part of a latency. Details in [docs/ci.md](docs/ci.md#assertions).

---

## Performance

iyl is built so that measuring costs little: one fixed buffer per connection (a response is parsed where it lies and its body is only counted), log-bucketed histograms with no samples kept, one tally per worker thread with nothing shared but a few atomics, and a single merge at the end.

On the one machine it has been measured on, against iyi's own HTTP server, 2-byte answers, loopback, `-c 128 -d 3s`, median of three (Windows 11, 12 virtual CPUs under QEMU):

| `-w` | requests a second | p50 | p99 |
|---:|---:|---:|---:|
| 1 | 18,554 | 5.95 ms | 26.7 ms |
| 4 | 100,912 | 0.88 ms | 5.95 ms |
| 8 | 181,637 | 0.54 ms | 2.94 ms |
| 12 | 184,178 | 0.57 ms | 2.63 ms |

One worker reached 96% of what a bare loop of socket writes and reads reached on the same machine (19,266 a second), and past 8 workers the client and the target fight for the same cores: `-w` is a dial, not a number to max out.

These are **loopback numbers on one virtual machine, taken before assertions, the timeline and stages were added**: a ceiling for the load generator, not a claim about your network or your service. **Measure your own**: [`scripts/bench.sh`](scripts/bench.sh) runs iyl (and `wrk` and `oha`, when they are installed) the same way, with the server and the clients pinned to separate cores, and prints the median and the spread of `RUNS` runs. A load generator measured on a busy machine is noise, not a number.

The release binary is one ~5.5 MB file that links nothing but libc.

---

## Installation

iyl is one executable with no runtime to install and no OpenSSL: TLS is iyi's own. Pick the way that fits where you are.

**Linux, macOS** (a script, no root; it installs to `~/.local/bin`):

```bash
curl -fsSL https://raw.githubusercontent.com/sdogruyol/iyl/master/scripts/install.sh | sh
```

**Windows** (PowerShell, no admin; it installs to `%LOCALAPPDATA%\Programs\iyl\bin` and adds that to your PATH):

```powershell
irm https://raw.githubusercontent.com/sdogruyol/iyl/master/scripts/install.ps1 | iex
```

**Docker** (about 5 MB: the binary and a CA bundle, on an empty base):

```bash
docker run --rm ghcr.io/sdogruyol/iyl http://host.docker.internal:3000 -d 30s --max-p99 250ms
```

**GitHub Actions:**

```yaml
- uses: sdogruyol/iyl@v1
  with:
    url: http://localhost:3000/api
    duration: 30s
    max-p99: 250ms
```

[The action](docs/github-action.md) installs iyl, runs it, and puts the report on the job summary.

**By hand:** every release has the binaries (`iyl-linux-x86_64`, `iyl-linux-aarch64`, `iyl-macos-arm64`, `iyl-windows-x86_64.exe`) and a `SHA256SUMS` on its [releases page](https://github.com/sdogruyol/iyl/releases). The Linux ones are fully static (musl), so they run on any distribution, Alpine and an empty container included.

**Pin a version, or choose a directory:**

```bash
curl -fsSL https://raw.githubusercontent.com/sdogruyol/iyl/master/scripts/install.sh | sh -s -- --version 1.0.0 --dir /usr/local/bin
```

```powershell
$env:IYL_VERSION = "1.0.0"; irm https://raw.githubusercontent.com/sdogruyol/iyl/master/scripts/install.ps1 | iex
```

**Is it the file we built?** The scripts check the download against the release's `SHA256SUMS` before they install anything, and refuse to install without it. Each binary also carries a build provenance attestation, which says which commit and workflow built it:

```bash
gh attestation verify iyl-linux-x86_64 --repo sdogruyol/iyl
```

**From source** needs [iyi](https://github.com/iyilang/iyi) 0.22.0 or later:

```bash
curl -fsSL https://raw.githubusercontent.com/iyilang/iyi/master/install.sh | sh        # Linux, macOS
irm https://raw.githubusercontent.com/iyilang/iyi/master/install.ps1 | iex             # Windows (PowerShell)
git clone https://github.com/sdogruyol/iyl && cd iyl
mkdir -p bin && iyi build --release -o bin/iyl iyl.iyi
```

There is no Intel Mac binary: iyi, which builds iyl, runs on Apple Silicon.

---

## Usage

```bash
iyl [options] <url>...
```

```bash
# 10,000 requests over 100 connections
iyl http://localhost:3000 -n 10000 -c 100

# 30 seconds at a steady 500 requests a second, gated on the honest p99
iyl http://localhost:3000/api -d 30s -q 500 --max-p99 250ms --fail-on-rate-miss

# POST JSON, warm up first, never wait more than 2 s on one request
iyl http://localhost:3000/orders -d 1m -c 32 -m POST \
  --content-type application/json -b '{"sku":"A-1","qty":2}' \
  --warmup 5s --request-timeout 2s

# Several endpoints in turn, each with its own gate
iyl --urls-file urls.txt -d 30s -c 50 \
  --url-threshold "/search max-p99 400" \
  --url-threshold "/orders max-fail-rate 0.5" \
  --min-rps 2000
```

| Option | Description |
|--------|-------------|
| `-n`, `--requests` | Send N requests in all |
| `-d`, `--duration` | Run for `30`, `30s`, `2m`, `1h30m`, `500ms` (default 10s) |
| `-c`, `--connections` | Connections open at once (default 10) |
| `-w`, `--workers` | Threads driving them (default: the cores, at most one per connection) |
| `-q`, `--rate` | Requests a second across all connections, fractions allowed; latency is then timed from the schedule |
| `--stages` | A load that changes: `30s:100,1m:100-500,30s:0` |
| `--warmup` | Load without measuring first |
| `-m`, `-b`, `--body-file`, `--body-stdin`, `-H` | Method, body, headers |
| `-a`, `--bearer`, `--cookie` | Basic / Bearer credentials, cookies |
| `-L`, `--follow-redirects` | Follow 3xx answers, as one request |
| `--proxy`, `--cacert` | HTTP proxy (`CONNECT` for https); extra CA certificates |
| `--urls-file`, `--random-path` | Many URLs, one a line; a random segment on every path |
| `--success-status` | Which statuses count as success (default `200-299`) |
| `--assert-json`, `--assert-body-contains`, `--assert-body-not-contains` | [Assertions](docs/ci.md#assertions) |
| `-o`, `--output-format` | `text`, `json`, `csv`, `markdown`, `junit` or `quiet` (`--json` for short) |
| `--save`, `--junit`, `--markdown` | Also write the JSON / JUnit / Markdown report to a file |
| `--config`, `--profile` | [`iyl.toml`](docs/config.md) and a profile of it |

The full list is in [docs/usage.md](docs/usage.md) and `iyl --help`.

---

## CI/CD

iyl is built for pipelines. `-o json` and `--save` give structured output, `-o quiet` an exit code alone, `-o markdown` a table for the job summary.

### Gates

Any breached gate exits `1`. Latency limits are milliseconds, or a time with its unit (`1.5s`).

| Flag | Breached when |
|------|---------------|
| `--max-p50` … `--max-p999 MS` | that percentile is above MS |
| `--max-avg MS`, `--max-latency MS` | the average, or the slowest request, is above MS |
| `--min-rps N` | throughput is below N requests a second |
| `--max-fail-rate PCT` | more than PCT percent of requests failed (HTTP or transport); default 0, see below |
| `--fail-on-error`, `--fail-on-transport-error` | any request failed, or got no HTTP answer |
| `--fail-on-rate-miss` | the run attained less than 99% of the rate asked for |
| `--url-threshold 'PATTERN METRIC VALUE'` | METRIC, over the URLs containing PATTERN, breaches VALUE |
| `--stage-threshold 'N METRIC VALUE'` | METRIC, over the requests due in stage N, breaches VALUE |
| `--baseline PATH` | p50, p99 or throughput regressed more than `--max-regression` percent (default 10) against an earlier report |

A failed request breaches the run even when no gate names failures: without that, an answer that is fast and wrong would pass every latency gate, and a target answering nothing but `503`s would look its fastest. This default is a `max-fail-rate` gate of 0 that leaves broken [assertions](ci.md#assertions) to `--max-assertion-fail-rate`. Any `max-fail-rate` (global, `--url-threshold` or `--stage-threshold`) or `--fail-on-error` replaces it; `--max-fail-rate 100` turns it off, and `--success-status` says which statuses count as a success.

A `--url-threshold` whose pattern matches none of the URLs is a usage error, so a renamed endpoint fails the build instead of quietly losing its gate.

### Exit codes

| Code | Meaning |
|------|---------|
| `0` | The run finished and every gate held |
| `1` | A gate was breached |
| `2` | Usage or configuration error: a bad flag, URL, file, certificate, or an fd limit too low |
| `3` | Target unreachable: no HTTP answer at all, and at least one transport error |
| `130` | Interrupted (SIGINT) |
| `143` | Terminated (SIGTERM) |

A breached gate outranks a signal; an unreachable target outranks a gate, since there was nothing to measure. The same is in the JSON report as `verdict.exit_code` and `verdict.reason`.

### GitHub Actions

```yaml
- name: Load test
  id: load
  uses: sdogruyol/iyl@v1
  with:
    url: http://localhost:3000/api
    duration: 30s
    rate: 500
    max-p99: 250ms
    baseline: perf/baseline.json
    junit: iyl.xml
    upload-artifact: iyl-report
    args: |
      --fail-on-rate-miss
      --assert-json .status == ok
```

The Markdown report lands in the job summary, `iyl.xml` is a JUnit report any test-report action reads (a test case for the run, every gate and every assertion), and the JSON report is uploaded as an artifact, ready to be the next run's `baseline`. The step fails with iyl's exit code when a gate breaks, and its outputs (`p99-ms`, `requests-per-second`, `limit` for `find-limit`, ...) are there for the steps after it. Under `GITHUB_ACTIONS`, iyl also writes `::error` annotations for each breach, so a failure shows up on the pull request instead of in a log. [The action's reference](docs/github-action.md) lists every input; [docs/ci.md](docs/ci.md) has the rest, including `iyl compare BEFORE.json AFTER.json` for holding two saved runs against each other. Without the action it is `curl ... | sh` and one `iyl` line.

### Configuration file

```toml
# iyl.toml: read when it is in the working directory; the command line wins
url = "http://localhost:3000/api"
duration = "30s"
connections = 64
rate = 500
max-p99 = "250ms"
fail-on-rate-miss = true
assert-json = [".status == ok"]
junit = "iyl.xml"

[headers]
Authorization = "Bearer ${API_TOKEN}"

[profile.soak]
duration = "1h"
connections = 200
```

`iyl` runs it, `iyl --profile soak` layers the profile over it, and `iyl -c 8 --max-p99 100ms` overrides both. A key is a long flag without its dashes, so the file has nothing new to learn and the flag's own code checks the value. Every profile is checked on every run, so a typo in the one that runs at night is found by the one that does not. See [docs/config.md](docs/config.md).

---

## How iyl compares

| Feature | iyl | oha | wrk |
|---------|:---:|:---:|:---:|
| **CI gates → exit code** (percentiles, throughput, failure rate) | ✅ | - | - |
| **Failed requests fail the run** by default | ✅ | - | - |
| **Per-endpoint and per-stage gates** | ✅ | - | - |
| **Exit code taxonomy** (slow / bad usage / unreachable) | ✅ | - | - |
| **Coordinated-omission correction** | ✅ | ✅ (with `-q`) | - |
| **Gates read the corrected latency** | ✅ | - | - |
| **Assertions on response bodies** | ✅ | - | via Lua |
| **Stages**: steps, ramps, pauses | ✅ | - | via Lua |
| **Find the highest rate that holds your gates** | ✅ | - | - |
| **Timeline** in the report, **baseline**, **`compare`** | ✅ | live TUI | - |
| **Config file** with profiles and `${ENV}` | ✅ | - | - |
| **JSON · CSV · Markdown · JUnit · GitHub annotations** | all five | JSON, CSV | - |
| **Multi-core** | ✅ | ✅ | ✅ |
| **HTTP/2** | - | ✅ | - |
| **Scriptable** (Lua) | - | - | ✅ |
| **Windows** | ✅ | ✅ | - |

The `oha` and `wrk` columns were checked against `oha 1.17.0` and `wrk 4.1.0`. Corrections are welcome. Full matrix and notes: [docs/comparison.md](docs/comparison.md).

---

## Built with iyi

iyl is written in [iyi](https://iyi.dev), a compiled language with Crystal-like syntax that produces one native binary and ships a standard library with its own TLS, HTTP, JSON, TOML and XML. iyl is about 6,000 lines of it, plus 2,200 lines of tests, and its compiler checks what the workers share: everything they read is immutable, and the only things they write together are a few atomics.

[![iyi](https://img.shields.io/badge/Built%20with-iyi-3fe0a8?style=flat-square)](https://iyi.dev)

---

## FAQ

**Why not just use ab / hey / wrk / oha?**

They are great for local benchmarks. `wrk` still wins on Lua-scripted scenarios, and `oha` speaks HTTP/2. iyl is built for CI/CD: gates that read honest latency, assertions on the answer, stages and `find-limit` for capacity, and reports a pipeline can consume (JUnit, annotations, a versioned JSON schema). If you want to fail a pipeline when p99 goes over 200 ms, and be sure that p99 is honest, use iyl.

**What is coordinated omission and why should I care?**

Most load testers start the latency clock when a request is *sent*. When the target stalls nothing gets sent, so nothing slow gets measured, and the report shows only the fast answers on either side of the stall. A target that stops responding looks *faster*. iyl keeps a schedule and times each request from when it was due. See [Your p99 is lying to you](#your-p99-is-lying-to-you).

**Does iyl support HTTP/2?**

Not yet. HTTP/1.1 only.

**Is there a prebuilt binary, a Docker image, a GitHub Action?**

All three. Binaries for Linux (x86_64, aarch64; fully static), macOS (arm64) and Windows, an install script for each platform that checks the download against the release's checksums, a multi-architecture image on `ghcr.io/sdogruyol/iyl`, and `sdogruyol/iyl` for GitHub Actions. See [Installation](#installation). The release is built and smoke-tested by one workflow, and CI tries the install scripts and the action on every push.

**Why is there no `--insecure`?**

On purpose. A load test that quietly skips certificate checks is measuring a connection nobody would use. A test server's CA goes in `--cacert` instead.

**Can I use iyl for DDoS?**

No. iyl is for testing your own servers and CI pipelines. Do not use it against targets you don't own.

**Why did a run exit with 3, not 1?**

`1` is a breached gate: a real regression to triage. `2` is a broken command line or file. `3` is a target that never answered, usually a broken test harness, not a slow service. Signals exit `130`/`143`, so a killed run never looks like a pass.

**Who makes this?**

[Serdar Doğruyol](https://github.com/sdogruyol), who also made the iyi language and the Kemal web framework.

---

## Documentation

| | |
|---|---|
| [Usage](docs/usage.md) | Every option, with examples |
| [Honest latency](docs/honest-latency.md) | Coordinated omission, the schedule, send delay |
| [Stages](docs/stages.md) | Steps, ramps and pauses; per-stage gates |
| [Find the limit](docs/find-limit.md) | `iyl find-limit`: how it searches, how it ends |
| [CI](docs/ci.md) | Gates, assertions, exit codes, JUnit and annotations, `compare`, Actions |
| [The GitHub Action](docs/github-action.md) | Inputs, outputs, `args`, versions, examples |
| [Configuration file](docs/config.md) | `iyl.toml`, profiles, `${ENV}` |
| [Reports](docs/reports.md) | JSON schema, CSV, the timeline |
| [How it works](docs/how-it-works.md) | Workers, histograms, TLS; development |
| [Comparison](docs/comparison.md) | The full matrix against `wrk` and `oha` |

## Sponsors

If iyl saves your pipeline from a bad deploy, consider [sponsoring](https://github.com/sponsors/sdogruyol). Every dollar helps me keep building open source tools full time.

[![Sponsor](https://img.shields.io/badge/Sponsor-30363D?style=flat-square&logo=githubsponsors&logoColor=white)](https://github.com/sponsors/sdogruyol)

---

## License

MIT
