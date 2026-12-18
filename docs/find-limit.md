# Finding the limit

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
assertions, by its failures (none, unless `--max-fail-rate` allows some: a
service that answers fast `503`s under load has not held that load), and by
the rate itself. A trial that fell short of the rate it was
asked for (`fail-on-rate-miss`, always on here) did not hold it, whatever its
latencies say: a service that queues instead of failing would otherwise pass
every rate. Latency is the corrected one (see [honest latency](honest-latency.md)),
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
