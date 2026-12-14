# How it works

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

Those numbers were taken before assertions, the timeline and stages were added,
and only on that machine. To measure your own, run
[`scripts/bench.sh`](../scripts/bench.sh) on a quiet one:

```sh
RUNS=5 DURATION=5 CONNS=128 scripts/bench.sh
```

It builds iyl and iyi's own HTTP server if they are not in `bin/`, pins the
server and the clients to separate halves of the cores (`taskset`, where there
is one), runs iyl at `-w 1`, `4`, `8` and at every core left to the clients, and
runs `wrk` and `oha` the same way when they are installed. It prints
a Markdown table of the median of `RUNS` runs and the spread beside it. A load
generator measured on a busy machine is noise, not a number.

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
