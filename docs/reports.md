# Reports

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

The JSON report's [`timeline`](reports.md) holds the slices themselves, empty
ones included, with the corrected p99 under `--rate`; a slice's
`requests_per_second` is its requests over the interval. A run keeps at most 3,600 slices; answers past
the last are counted in it, and `capped` says so.
