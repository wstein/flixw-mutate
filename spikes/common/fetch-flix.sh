#!/bin/sh
# Fetch the pinned Flix compiler jar and verify its SHA-256. The jar is never committed.
#
# Usage: sh spikes/common/fetch-flix.sh <target-dir>
# Environment (optional):
#   FLIXW_FLIX_VERSION   compiler version (default 0.81.0)
#   FLIXW_JAR_CACHE   directory with flix-<version>.jar; used (read only) if its digest matches
#   FLIXW_FLIX_BASE_URL   default https://github.com/flix/flix/releases/download
# Prints the path of the verified jar on stdout. Exit 1 on digest mismatch or download failure.
#
# 0.79.0: flixw-plugin-sdk versions.json; 0.80.0 and 0.81.0: flix/flix GitHub release asset SHA-256.
set -eu
umask 022
[ "$#" -eq 1 ] || { echo "usage: fetch-flix.sh <target-dir>" >&2; exit 2; }
version=${FLIXW_FLIX_VERSION:-0.81.0}
case $version in
  0.79.0) expected=8fad2aa09567a7edabcc43f4101fa6199131df2c22929e001c87659d764f6dcf ;;
  0.80.0) expected=0e9dec1e93071ada5eaba2e187499f0880b574e7e4ef62937d6f31c661c1fda0 ;;
  0.81.0) expected=8adc20d60e2a6227aa167782448032eb17a87b5591af7a40c18f3289732c9b74 ;;
  *) echo "fetch-flix: unknown Flix version: $version" >&2; exit 2 ;;
esac
dir=$1
base=${FLIXW_FLIX_BASE_URL:-https://github.com/flix/flix/releases/download}
if command -v sha256sum >/dev/null 2>&1; then sum="sha256sum"; else sum="shasum -a 256"; fi
digest() { $sum "$1" | cut -d' ' -f1; }
mkdir -p "$dir"
jar=$dir/flix-$version.jar
if [ -f "$jar" ] && [ "$(digest "$jar")" = "$expected" ]; then echo "$jar"; exit 0; fi
rm -f "$jar" "$jar.part"
cache=${FLIXW_JAR_CACHE:-}
if [ -n "$cache" ] && [ -f "$cache/flix-$version.jar" ] && [ "$(digest "$cache/flix-$version.jar")" = "$expected" ]; then
  cp "$cache/flix-$version.jar" "$jar.part"
else
  curl -fsSL --retry 3 --retry-delay 5 --connect-timeout 30 --max-time 600 -o "$jar.part" "$base/v$version/flix.jar" \
    || { rm -f "$jar.part"; echo "fetch-flix: cannot download Flix $version" >&2; exit 1; }
fi
got=$(digest "$jar.part")
if [ "$got" != "$expected" ]; then
  rm -f "$jar.part"
  echo "fetch-flix: digest mismatch for Flix $version (expected $expected, actual $got)" >&2
  exit 1
fi
mv "$jar.part" "$jar"
echo "$jar"
