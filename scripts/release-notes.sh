#!/bin/sh
# Prints a release's notes: the body of its section in CHANGELOG.md.
#
#   scripts/release-notes.sh v1.0.0
#
# A section starts at "## 1.0.0" (a date or other words after the version are
# fine) and runs to the next "## ". Exit 1, with nothing on stdout, when the
# version has no section or the section is empty: a release is not cut without
# notes.
set -eu

tag="${1:-}"
[ -n "$tag" ] || { echo "usage: release-notes.sh <tag>" >&2; exit 2; }
version="${tag#v}"
changelog="${CHANGELOG:-CHANGELOG.md}"
[ -f "$changelog" ] || { echo "release-notes.sh: no $changelog" >&2; exit 1; }

notes="$(awk -v version="$version" '
  /^## / {
    if (capture) exit
    split($0, parts, /[ \t]+/)
    if (parts[2] == version || parts[2] == "[" version "]") capture = 1
    next
  }
  capture { print }
' "$changelog")"

# Trim blank lines at both ends.
notes="$(printf '%s\n' "$notes" | sed -e :a -e '/^[[:space:]]*$/{$d;N;ba' -e '}' | sed '/./,$!d')"
[ -n "$notes" ] || { echo "release-notes.sh: $changelog has no notes for $version" >&2; exit 1; }
printf '%s\n' "$notes"
