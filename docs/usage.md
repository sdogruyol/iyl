# Usage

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
| `--stages SPEC` | a load that changes over the run, [below](stages.md): `30s:100,1m:100-500,30s:0` |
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
| `--junit PATH` | also write a [JUnit XML report](ci.md#junit-and-github-annotations) to PATH |
| `--markdown PATH` | also write the Markdown report to PATH, for a job summary |
| `--annotations`, `--no-annotations` | GitHub Actions [workflow commands](ci.md#junit-and-github-annotations) on stderr (default: when `GITHUB_ACTIONS` is `true`) |
| `--timeline-interval TIME` | width of a slice of the report's [timeline](reports.md#timeline) (default `1s`, at least `100ms`) |
| `--progress`, `--no-progress` | live line on stderr (default: when stderr is a terminal) |
| `--no-color` | plain text; `NO_COLOR` does the same |

| Config | |
|---|---|
| `--config PATH`, `--no-config` | read this file instead of `iyl.toml`, or none ([below](config.md)) |
| `--profile NAME` | apply `[profile.NAME]` of the file over its top level |

A URL without a scheme is `http://`; credentials written in a URL
(`http://user:pass@host/`) are sent as Basic.
