# The GitHub Action

```yaml
- name: Load test
  uses: sdogruyol/iyl@v1
  with:
    url: http://localhost:3000/api
    duration: 30s
    connections: 64
    max-p99: 250ms
```

The action installs the release binary (checked against the release's `SHA256SUMS`), runs iyl on the runner, puts the Markdown report on the job summary, and fails the step with iyl's own exit code when a gate breaks. It runs on Linux, macOS and Windows runners and reaches services on the runner's localhost, because there is no container in between.

## Versions

The binary follows the ref the action is pinned to:

| `uses:` | Installs |
|---------|----------|
| `sdogruyol/iyl@v1.0.0` | exactly that release: a reproducible run |
| `sdogruyol/iyl@v1` | the latest release |
| a branch or a commit SHA | the latest release |

The `version` input overrides it: `version: 1.0.0`. If `iyl` is already on the `PATH` at that version (a self-hosted runner), nothing is downloaded.

## Inputs

The typed inputs are the options a CI file sets most. **Every other iyl option goes in `args`**, so nothing iyl can do is out of the action's reach.

| Input | iyl option | Description |
|-------|-----------|-------------|
| `url` | positional | URL to load, one a line for several. Optional when an `iyl.toml` names it |
| `command` | | `run` (default) or [`find-limit`](find-limit.md) |
| `config`, `profile` | `--config`, `--profile` | An [`iyl.toml`](config.md) and a profile of it |
| `duration`, `requests` | `-d`, `-n` | How long, or how many |
| `connections` | `-c` | Connections open at once |
| `rate` | `-q` | Requests a second; each is timed from its slot |
| `stages` | `--stages` | A [load that changes](stages.md) |
| `warmup` | `--warmup` | Load before measuring |
| `max-p95`, `max-p99` | `--max-p95`, `--max-p99` | Fail the step over this latency |
| `max-fail-rate` | `--max-fail-rate` | Fail the step over this percent of failures (default 0: any failure fails it) |
| `min-rps` | `--min-rps` | Fail the step under this throughput |
| `baseline` | `--baseline` | Fail the step when slower than an earlier JSON report |
| `headers` | `--header` | One `Name: value` a line |
| `assert-json` | `--assert-json` | One [assertion](ci.md#assertions) a line |
| `args` | anything | Any other option, below |
| `working-directory` | | Where iyl runs and where `iyl.toml` and relative paths are read from (default `.`) |
| `version` | | The release to install |
| `result-file` | `--save` | Where the JSON report goes (default `iyl-result.json`) |
| `junit` | `--junit` | Also write a JUnit XML report here |
| `summary` | `--markdown` | Put the Markdown report on the job summary (default `true`) |
| `upload-artifact` | | Upload the JSON (and JUnit) report as an artifact of this name |

### `args`

One option a line. Everything after the option's name on its line is its value, **as written, with no quoting**; a line that starts with `#` is a comment:

```yaml
- uses: sdogruyol/iyl@v1
  with:
    url: https://staging.example.com/orders
    duration: 1m
    args: |
      # a ramp, then a drop, then the steady state
      --stages 30s:50,1m:50-300,30s:0,30s:100
      --stage-threshold 2 max-p99 400ms
      --bearer ${{ secrets.STAGING_TOKEN }}
      --assert-json .status == ok
      --no-color
```

A value is passed to iyl as one argument. It is never given to a shell, so a secret with a quote or a `$` in it arrives unchanged and cannot run anything.

## Outputs

| Output | Meaning |
|--------|---------|
| `exit-code` | iyl's: `0` passed, `1` a gate breached, `2` bad usage, `3` target unreachable |
| `verdict` | iyl's reason: `passed`, `gate_breached`, ... |
| `result-file` | The JSON report, relative to `working-directory` |
| `requests`, `requests-per-second`, `failure-rate-percent` | The run's totals |
| `p50-ms`, `p95-ms`, `p99-ms` | Latency measured from when each request was due, the number the gates read |
| `limit`, `status` | For `find-limit`: the highest rate that held, and how the search ended |

The outputs are set before the step fails, so a following `if: always()` step can read them:

```yaml
- id: load
  uses: sdogruyol/iyl@v1
  with:
    url: http://localhost:3000/
    max-p99: 250ms
- if: always() && steps.load.outputs.exit-code == '1'
  run: echo "p99 was ${{ steps.load.outputs.p99-ms }} ms"
```

Outputs other than `exit-code` and `result-file` are read from the report with `jq`, which every GitHub-hosted runner has; on a self-hosted runner without it, only those two are set.

## Examples

**Gate a pull request on honest latency, with a regression check:**

```yaml
- uses: sdogruyol/iyl@v1
  with:
    url: http://localhost:3000/api/items
    duration: 30s
    rate: 500
    max-p99: 250ms
    baseline: perf/baseline.json
    junit: iyl.xml
    upload-artifact: iyl-report
```

**Find the limit, and fail when a change lowers it:**

```yaml
- id: limit
  uses: sdogruyol/iyl@v1
  with:
    command: find-limit
    url: http://localhost:3000/api/items
    duration: 10s
    connections: 64
    max-p99: 250ms
    args: |
      --min-limit 800
- run: echo "holds ${{ steps.limit.outputs.limit }} requests a second"
```

**Flags in the repository, a profile in the workflow:**

```yaml
- uses: sdogruyol/iyl@v1
  with:
    profile: ci
```

## Without the action

Two lines do the same, if you would rather see them in the workflow file:

```yaml
- run: curl -fsSL https://raw.githubusercontent.com/sdogruyol/iyl/master/scripts/install.sh | sh
- run: iyl http://localhost:3000/api -d 30s --max-p99 250ms -o markdown >> "$GITHUB_STEP_SUMMARY"
```

The install script adds its directory to `GITHUB_PATH` itself when it runs in a workflow.
