#!/bin/sh
# Execute compiler selection with stub runners; no compiler or packaged plugin is needed.
set -eu
umask 022
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/mutate compiler selection.XXXXXX")
trap 'rm -rf "$work"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
fail() { echo "test-compiler-selection: $*" >&2; exit 1; }
mkdir -p "$work/legacy/scripts" "$work/bin"
cp "$root/scripts/test-legacy.sh" "$work/legacy/scripts/"
for runner in engine plugin; do
  cat > "$work/legacy/scripts/test-$runner.sh" <<'RUNNER'
#!/bin/sh
printf '%s|%s|%s\n' "${0##*/}" "$FLIXW_FLIX_VERSION" "$*" >> "${0%/*}/../calls"
RUNNER
done
sh "$work/legacy/scripts/test-legacy.sh" /fixture/plugin.jar 0.0.0-test
cat > "$work/expected" <<'EXPECTED'
test-engine.sh|0.79.0|--fixtures
test-plugin.sh|0.79.0|/fixture/plugin.jar 0.0.0-test
test-engine.sh|0.80.0|--fixtures
test-plugin.sh|0.80.0|/fixture/plugin.jar 0.0.0-test
EXPECTED
cmp -s "$work/expected" "$work/legacy/calls" || fail 'legacy runner calls differ'
# The real plugin script first checks incomplete contexts. The stub answers those with exit 2,
# then records the first complete context and stops before any plugin or compiler can run.
cat > "$work/bin/java" <<JAVA
#!/bin/sh
case \${FLIXW_COMPILER_VERSION:-} in
  *[![:space:]]*)
    printf '%s|%s\n' "\$FLIXW_COMPILER_VERSION" "\$FLIXW_COMPILER_JAR" > "$work/observed"
    exit 97 ;;
esac
echo 'ABI version 1 FLIXW_COMPILER_JAR no lock FLIXW_COMPILER_VERSION' >&2
exit 2
JAVA
chmod +x "$work/bin/java"
for version in default 0.79.0 0.80.0 0.81.0; do
  rm -f "$work/observed"
  selected=$version
  [ "$version" != default ] || selected=
  if PATH="$work/bin:$PATH" FLIXW_FLIX_VERSION=$selected sh "$root/scripts/test-plugin.sh" /fixture/plugin.jar 0.0.0-test > "$work/out" 2> "$work/err"; then
    fail 'plugin runner ignored the stopping stub'
  fi
  [ -s "$work/observed" ] || { cat "$work/err" >&2; fail 'complete plugin context not observed'; }
  [ "$version" != default ] || selected=0.81.0
  IFS='|' read -r actual jar < "$work/observed"
  [ "$actual" = "$selected" ] || fail "plugin $version selected $actual"
  [ "${jar##*/}" = "flix-$selected.jar" ] || fail "plugin $version selected jar $jar"
done
echo 'test-compiler-selection: 5 passed, 0 failed'
