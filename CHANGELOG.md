# Changelog

## 1.1.0 (2026-12-18)

### Changed

- **A failed request now fails the run by default.** Before, a run with only latency gates passed however many of its requests failed, since a fast `500` or `503` pulls the percentiles down: `iyl URL --max-p99 250ms` passed a target that answered nothing but `500`s, and `iyl find-limit` said such a target "holds" any rate. Without a gate that names failures, every run is now held to a `max-fail-rate` of 0, reported like any other gate. Broken assertions are left to `--max-assertion-fail-rate`. Any `max-fail-rate` (global, per URL or per stage) or `--fail-on-error` replaces the default; `--max-fail-rate 100` restores the old behaviour.

## 1.0.1 (2026-12-14)

### Fixed

- The GitHub Action no longer prints a notice on every run when it is pinned to a moving tag (`sdogruyol/iyl@v1`, the documented way to follow the latest 1.x). A branch or a commit SHA still gets one.

## 1.0.0 (2026-12-14)

The first release.

### Load

- HTTP/1.1 and HTTPS load generation on every core (`-w`), by duration (`-d`) or request count (`-n`), with `-c` connections, keep-alive, redirects, custom methods, headers, bodies, cookies, basic auth and a proxy.
- Paced runs with `-q`, and **stages** with `--stages "30s:100,1m:100-500,30s:0"`: steps, straight-line ramps and pauses on a fixed schedule, reported per stage.
- Honest latency: every request is timed from when it was due, so a stall cannot hide. The report carries corrected and uncorrected percentiles, send delay, and the schedule's accounting (requested, attained, scheduled, issued, skipped).
- A timeline of the run, with sparklines in the text report and a `timeline` key in the JSON.
- An fd-limit preflight that says how to raise the limit before a run dies on it.

### Gates

- Thresholds for every number: `--max-p50` … `--max-p999`, `--max-avg`, `--max-latency`, `--min-rps`, `--max-fail-rate`, per endpoint with `--url-threshold` and per stage with `--stage-threshold`.
- Assertions on response bodies: `--assert-json`, `--assert-body-contains`, `--assert-body-not-contains`, `--assert-max-body`, `--max-assertion-fail-rate`.
- `--baseline` fails a regression against a saved run, and `iyl compare` sets two saved runs side by side.
- `iyl find-limit` searches for the highest rate that holds your gates, by doubling and bisection, with `--min-limit` as a gate on the answer.
- Exit codes: `0` pass, `1` a gate breached, `2` usage, `3` target unreachable, `130` and `143` for signals.

### Output and configuration

- Text, JSON (versioned schema), CSV, Markdown for the job summary, JUnit XML (`--junit`) and GitHub annotations.
- An `iyl.toml` with profiles, `${ENV}` expansion and validation of every profile, read by the same code as the flags.

### Distribution

- Prebuilt binaries for Linux (x86_64 and aarch64, fully static), macOS (arm64) and Windows (x86_64), each release with a `SHA256SUMS` and a build provenance attestation.
- `scripts/install.sh` and `scripts/install.ps1`, which verify the checksum before anything is installed.
- A multi-architecture container image on `ghcr.io/sdogruyol/iyl`.
- A GitHub Action, `sdogruyol/iyl`.
