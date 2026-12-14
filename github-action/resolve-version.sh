#!/bin/sh
# Maps the ref a workflow pinned the action to (github.action_ref) onto the
# release whose binary scripts/install.sh should install:
#
#   an explicit `version` input        -> that, as given (wins over the ref)
#   v1.2.3 / 1.2.3 / v1.2.3-rc.1       -> that exact release, so a pinned action
#                                         is a reproducible run
#   v1 / v1.2 / a branch / a SHA / ""  -> nothing printed: the latest release
#
# A standalone script so the mapping is tested without the Actions runtime
# (github-action/test.sh).
#
# Usage: resolve-version.sh <explicit-version> <action-ref>
set -eu

explicit="${1-}"
ref="${2-}"

if [ -n "$explicit" ]; then
  printf '%s\n' "${explicit#v}"
  exit 0
fi

# An exact release tag has all three numbers; a moving one (v1, v1.2) does not.
if printf '%s' "$ref" | grep -Eq '^v?[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.+-]+)?$'; then
  printf '%s\n' "${ref#v}"
  exit 0
fi

# v1 and v1.2 are how the action is meant to be followed: no notice. Anything
# else (a branch, a SHA) is probably not meant to float, so it is said.
if [ -n "$ref" ] && ! printf '%s' "$ref" | grep -Eq '^v?[0-9]+(\.[0-9]+)?$'; then
  echo "iyl action: '$ref' is not a release tag, so the latest release is installed. Pin sdogruyol/iyl@vX.Y.Z for a reproducible run." >&2
fi
