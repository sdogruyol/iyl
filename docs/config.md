# Configuration file

A run that CI repeats belongs in a file the repository keeps. `iyl.toml` in
the working directory is read when there is one; `--config PATH` reads another
and `--no-config` none. A key is a long flag without its dashes, and nothing
else: `max-p99 = "250ms"` is `--max-p99 250ms`, so there is no second
vocabulary to learn, and the flag's own code checks the value (its refusals
name the flag).

```toml
# iyl.toml
url = "http://localhost:3000/api"
duration = "30s"
connections = 64
rate = 500
max-p99 = "250ms"
fail-on-rate-miss = true
assert-json = [".status == ok", ".error missing"]
junit = "iyl.xml"

[headers]
Authorization = "Bearer ${API_TOKEN}"

[profile.soak]
duration = "1h"
connections = 200
max-p99 = "400ms"
```

```sh
iyl                      # the file as it is
iyl --profile soak       # [profile.soak] over the top level
iyl -c 8 --max-p99 100ms # the command line over both
```

- **The command line wins.** The file's flags are read first, the command line's
  after, so a scalar on the command line replaces the file's, and so does a
  gate (`max-p99` is one gate, not two). A URL on the command line replaces the
  file's `url`/`urls`. Repeated keys (`header`, `cookie`, `assert-*`,
  `url-threshold`, `[headers]`) add up instead.
- **Values.** Strings and numbers as the flag takes them (`duration = "30s"` or
  `warmup = 2`); `true`/`false` for the switches (`follow-redirects`,
  `random-path`, `fail-on-*`, `progress`, `annotations`, `color`, and
  `keepalive = false` for `--disable-keepalive`; `latency-correction` too);
  an array or one string for a repeated key. `url` or `urls` name the targets,
  each `URL` or `METHOD URL`. `[headers]` is a table of names and values.
  Paths (`body-file`, `save`, `junit`, ...) are relative to where iyl runs.
- **Profiles.** `[profile.NAME]` holds the keys that differ for a run chosen with
  `--profile NAME`: its scalars override the top level's, its repeated keys
  add to them, its `urls` replace them. Every profile is checked on every run,
  so a typo in the one that runs at night is found by the one that does not.
- **Secrets stay out of the file.** `${NAME}` in a string is the environment
  variable's value, and one that is not set is an error, not an empty string.
  `$${` is a literal `${`. Only the profile in use has its variables looked up.
- **Not in a file:** `--help`, `--version`, `--body-stdin`, `--json` and the
  config flags themselves. `--help` and `--version` read no file, so a broken
  one never hides them. A file that is wrong is a usage error (exit 2), naming
  the file and, for TOML, the line.

The JSON report says which file configured the run: `config.config_file`.
