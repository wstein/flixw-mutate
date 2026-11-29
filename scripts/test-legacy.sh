#!/bin/sh
# Retain fixture and plugin coverage for previous supported compilers.
set -eu
umask 022
[ "$#" -eq 2 ] || { echo 'usage: test-legacy.sh plugin.jar <version>' >&2; exit 2; }
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
for version in 0.79.0 0.80.0; do
  FLIXW_FLIX_VERSION=$version sh "$root/scripts/test-engine.sh" --fixtures
  FLIXW_FLIX_VERSION=$version sh "$root/scripts/test-plugin.sh" "$1" "$2"
done
