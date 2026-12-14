# Stages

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

It is a schedule in the sense the [honest latency](honest-latency.md) section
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
[gate](ci.md#gates) over one stage's requests (`METRIC` as for `--url-threshold`;
`min-rps` reads the time the run spent in that stage). The JSON report holds
the same rows as `stages`, and the [timeline](reports.md#timeline) shows the pauses as a
run of dots.

`stages` is a key of [`iyl.toml`](config.md) too, as one string or as a list of
them:

```toml
stages = ["30s:100", "1m:100-500", "30s:0"]
```
