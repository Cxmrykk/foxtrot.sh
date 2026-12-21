#!/usr/bin/env bash
# Builds the single-file foxtrot client from src/NNN-*.sh.
# Usage: ./build.sh [OUTPUT]   (default: dist/foxtrot.sh)
# The version stamp comes from $FOXTROT_VERSION, else `git describe`, else "dev".
set -euo pipefail
LC_ALL=C
export LC_ALL

cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
out=${1:-dist/foxtrot.sh}

version=${FOXTROT_VERSION:-}
if [[ -z $version ]]; then
  version=$(git describe --tags --always --dirty 2>/dev/null || true)
fi
version=${version:-dev}
if [[ ! $version =~ ^[A-Za-z0-9._+-]+$ ]]; then
  echo "build: invalid version string: $version" >&2
  exit 1
fi

shopt -s nullglob
modules=(src/[0-9][0-9][0-9]-*.sh)
if (( ${#modules[@]} == 0 )); then
  echo "build: no modules found in src/" >&2
  exit 1
fi

mkdir -p -- "$(dirname -- "$out")"
tmp=$(mktemp "$out.XXXXXX")
trap 'rm -f -- "$tmp"' EXIT

{
  first=1
  for m in "${modules[@]}"; do
    (( first )) || printf '\n'
    first=0
    sed -e '/^# shellcheck shell=bash$/d' -e "s/@VERSION@/$version/g" "$m"
  done
} >"$tmp"

if ! bash -n "$tmp"; then
  echo "build: syntax check failed" >&2
  exit 1
fi

chmod 755 "$tmp"
mv -f -- "$tmp" "$out"
trap - EXIT
echo "built $out ($version) from ${#modules[@]} modules"
