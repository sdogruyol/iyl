#!/bin/sh
# Installs an iyl release (Linux, macOS, or Windows under Git Bash):
#
#   curl -fsSL https://raw.githubusercontent.com/sdogruyol/iyl/master/scripts/install.sh | sh
#
# One binary, no runtime, no root: it lands in ~/.local/bin by default.
#
#   --version X.Y.Z, IYL_VERSION      a release to pin; default is the latest
#   --dir DIR,       IYL_INSTALL_DIR  where to put it; default ~/.local/bin
#   IYL_RELEASE_URL                   where the release's files are, default the
#                                     GitHub release; an https:// URL or a
#                                     file:// directory (how CI installs a
#                                     build before it is released)
#
#   curl -fsSL .../install.sh | sh -s -- --version 1.0.0 --dir /usr/local/bin
#
# POSIX sh and curl are all it needs. The latest release is found by following
# GitHub's /releases/latest redirect, not the API: no token, no rate limit.
# The binary is checked against the SHA256SUMS the release publishes beside it
# before it is made executable, and a SHA256SUMS that cannot be fetched stops
# the install: a binary nobody checked is not one to put on a PATH.
#
# Every fetch is HTTPS, TLS 1.2 or newer, redirects included.
#
# The whole script is one function, called on the last line: `curl | sh` runs
# what has arrived so far, and a download cut off part-way is then a function
# that was never closed, which sh refuses, not the first half of an install.
set -eu

say() { printf '%s\n' "$*" >&2; }
die() { say "install.sh: $*"; exit 1; }

# fetch <url> <curl options...>: a file:// URL as it is, anything else over
# HTTPS only.
fetch() {
  url="$1"
  shift
  case "$url" in
    file://*) curl "$@" "$url" ;;
    *) curl --proto '=https' --proto-redir '=https' --tlsv1.2 "$@" "$url" ;;
  esac
}

usage() {
  say "usage: install.sh [--version X.Y.Z] [--dir DIR]"
  say "  IYL_VERSION, IYL_INSTALL_DIR and IYL_RELEASE_URL do the same as the flags."
}

main() {
  repo="sdogruyol/iyl"
  version="${IYL_VERSION:-}"
  dir="${IYL_INSTALL_DIR:-}"

  while [ $# -gt 0 ]; do
    case "$1" in
      --version) [ $# -ge 2 ] || die "--version needs a value"; version="$2"; shift 2 ;;
      --version=*) version="${1#--version=}"; shift ;;
      --dir) [ $# -ge 2 ] || die "--dir needs a value"; dir="$2"; shift 2 ;;
      --dir=*) dir="${1#--dir=}"; shift ;;
      -h | --help) usage; exit 0 ;;
      *) usage; die "unknown argument: $1" ;;
    esac
  done
  [ -n "$dir" ] || dir="$HOME/.local/bin"

  command -v curl >/dev/null 2>&1 || die "curl is required"

  os="$(uname -s)"
  arch="$(uname -m)"
  exe=""
  case "$os-$arch" in
    Linux-x86_64 | Linux-amd64) asset=iyl-linux-x86_64 ;;
    Linux-aarch64 | Linux-arm64) asset=iyl-linux-aarch64 ;;
    Darwin-arm64) asset=iyl-macos-arm64 ;;
    MINGW*-x86_64 | MSYS*-x86_64 | CYGWIN*-x86_64) asset=iyl-windows-x86_64.exe; exe=.exe ;;
    Darwin-x86_64) die "there is no Intel Mac binary: iyl is built with iyi, which runs on Apple Silicon. Build from source: https://github.com/$repo#installation" ;;
    *) die "no release for $os $arch: releases ship linux (x86_64, aarch64), macOS (arm64) and Windows (x86_64)" ;;
  esac

  if [ -z "$version" ]; then
    tag_url="$(fetch "https://github.com/$repo/releases/latest" -fsSLI -o /dev/null -w '%{url_effective}')" ||
      die "could not resolve the latest release of $repo"
    version="${tag_url##*/tag/v}"
    [ "$version" != "$tag_url" ] || die "unexpected redirect for the latest release: $tag_url (does $repo have a release yet?)"
  fi
  version="${version#v}"

  base="${IYL_RELEASE_URL:-https://github.com/$repo/releases/download/v$version}"
  case "$base" in
    https://* | file://*) ;;
    *) die "IYL_RELEASE_URL is $base: it has to be an https:// or a file:// URL" ;;
  esac

  mkdir -p "$dir" 2>/dev/null && [ -w "$dir" ] ||
    die "$dir is not writable; pass --dir (or set IYL_INSTALL_DIR) to a directory that is"

  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT

  say "iyl $version for $asset"
  fetch "$base/$asset" -fSL --progress-bar -o "$tmp/$asset" || die "download failed: $base/$asset"

  fetch "$base/SHA256SUMS" -fsSL -o "$tmp/SHA256SUMS" 2>/dev/null ||
    die "could not fetch $base/SHA256SUMS, and an unverified binary is not installed. Nothing was installed; try again, and if it repeats, say so at https://github.com/$repo/issues"
  expected="$(awk -v name="$asset" '$2 == name || $2 == "*" name { print $1; exit }' "$tmp/SHA256SUMS")"
  [ -n "$expected" ] || die "the release's SHA256SUMS has no line for $asset"
  if command -v sha256sum >/dev/null 2>&1; then
    actual="$(sha256sum "$tmp/$asset" | awk '{ print $1 }')"
  elif command -v shasum >/dev/null 2>&1; then
    actual="$(shasum -a 256 "$tmp/$asset" | awk '{ print $1 }')"
  else
    die "neither sha256sum nor shasum is here to check the download"
  fi
  [ "$actual" = "$expected" ] ||
    die "$asset does not match the release's SHA256SUMS: expected $expected, got $actual. Nothing was installed; try again, and if it repeats, say so at https://github.com/$repo/issues"
  say "verified: sha256 $actual"

  # Copied beside its destination and renamed into place: an upgrade over a
  # binary that is running replaces it whole, and never leaves half of one.
  dest="$dir/iyl$exe"
  chmod +x "$tmp/$asset"
  "$tmp/$asset" --version >/dev/null 2>&1 || die "the downloaded binary does not start on this machine"
  cp "$tmp/$asset" "$dest.new.$$"
  mv -f "$dest.new.$$" "$dest"

  say "installed $dest ($("$dest" --version 2>&1))"

  # In GitHub Actions the next steps should find it without being told.
  if [ -n "${GITHUB_PATH:-}" ]; then
    printf '%s\n' "$dir" >> "$GITHUB_PATH"
    say "added $dir to GITHUB_PATH"
  fi

  case ":$PATH:" in
    *":$dir:"*) ;;
    *) say "note: add $dir to PATH, e.g. export PATH=\"$dir:\$PATH\"" ;;
  esac
  say "try: iyl http://localhost:3000 -d 10s"
}

main "$@"
