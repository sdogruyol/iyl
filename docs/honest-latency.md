# Honest latency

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
