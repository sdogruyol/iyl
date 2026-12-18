# Comparison

iyl against the tools it is most often set beside. The columns were checked
against `oha 1.17.0` (its `--help`) and `wrk 4.1.0`; anything that is not in a
tool's own flags or documentation is marked `-`. Corrections are welcome.

| Feature | iyl | oha | wrk |
|---------|:---:|:---:|:---:|
| **Concurrent** connections (`-c`) | ✅ | ✅ | ✅ |
| **Duration** or **request count** | ✅ | ✅ | duration |
| **Multi-core** load generation | ✅ | ✅ | ✅ |
| **Rate limit** (`--rate`) | ✅ | ✅ | - |
| **Coordinated-omission correction** | ✅ | ✅ (`--latency-correction`, with `-q`) | - |
| **Gates read the corrected latency** | ✅ | - | - |
| **Schedule accounting** (requested, attained, skipped) | ✅ | - | - |
| **CI gates → exit code** | ✅ | - | - |
| **Failed requests fail the run** by default (a fast `500` is not a pass) | ✅ | - | - |
| **Per-endpoint gates** | ✅ | - | - |
| **Per-stage gates** | ✅ | - | - |
| **Exit code taxonomy** (slow / bad usage / unreachable / signal) | ✅ | - | - |
| **Assertions on response bodies** (JSON path, text) | ✅ | - | via Lua |
| **Stages**: steps, ramps, pauses | ✅ | - | via Lua |
| **Find the highest rate that holds your gates** (`find-limit`) | ✅ | - | - |
| **Timeline** of the run in the report | ✅ | live TUI | - |
| **Baseline** gate and **`compare`** of two reports | ✅ | - | - |
| **Config file** with profiles and `${ENV}` | ✅ | - | - |
| **Latency phases** (DNS, connect, TLS, TTFB) | ✅ | partial | - |
| **Per-URL** and **per-status** breakdown | ✅ | status | - |
| **Output**: text | ✅ | ✅ | ✅ |
| **Output**: JSON (versioned schema) | ✅ | ✅ | - |
| **Output**: CSV | ✅ | ✅ | - |
| **Output**: Markdown, JUnit XML, GitHub annotations | ✅ | - | - |
| **Redirects**, **proxy**, **cookies**, custom success codes | ✅ | partial | - |
| **HTTP/2** | - | ✅ | - |
| **Scriptable** (Lua) | - | - | ✅ |
| **TLS verification skip** (`--insecure`) | none, by design | ✅ | - |
| **Windows** | ✅ | ✅ | - |
| **Prebuilt binaries** | ✅ (static on Linux), Docker image, GitHub Action | ✅ | distribution packages |

## Which tool should I use?

**Choose wrk** when you need Lua-driven scenarios and maximum tuning on Linux or macOS.

**Choose oha** when you need HTTP/2, or a live terminal UI while you poke at a service by hand.

**Choose iyl** when you want to **gate a pipeline on honest latency**: percentiles timed from when each request was due, a gate matrix that can be scoped to an endpoint or a stage, assertions on the answer, `find-limit` to ask a service what it can carry, an exit code taxonomy, and reports a pipeline can consume (JSON with a versioned schema, Markdown, JUnit, GitHub annotations), in one cross-platform binary that uses every core.
