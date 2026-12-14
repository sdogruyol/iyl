#!/bin/sh
# Fails unless a release tag names the version the source carries.
#
#   scripts/check-version.sh v1.0.0    exit 1 unless the source says 1.0.0
#   scripts/check-version.sh           print the version the source carries
#
# The binary prints the version in iyl/plan.iyi, and the release's assets,
# its notes and the install script's pin all come from the tag. A tag that
# disagrees with the source ships a binary that lies about what it is.
set -eu

tag="${1:-}"
source_file="$(dirname "$0")/../iyl/plan.iyi"

# `pub def version`, then the string literal on the next line.
carried="$(awk '/^pub def version/ { getline; gsub(/[ \t"]/, ""); print; exit }' "$source_file")"
[ -n "$carried" ] || { echo "check-version.sh: no version found in $source_file" >&2; exit 1; }

if [ -n "$tag" ] && [ "${tag#v}" != "$carried" ]; then
  echo "check-version.sh: tag $tag, but iyl/plan.iyi says $carried" >&2
  exit 1
fi
echo "$carried"
