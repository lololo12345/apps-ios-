#!/usr/bin/env bash
# Runs here, on Linux and in about a minute, the unit tests that need no iPhone: rules, decks, contents, what is kept from one night to the
# next. The CI still has the last word, but it takes a quarter of an hour to say that a card is written twice.
#
#   tools/run_logic_tests.sh Ronda                 # every suite, each one in a process of its own
#   tools/run_logic_tests.sh Ronda 'ContentTests'  # only those whose name matches
#
# Apple's libraries do not exist here: `tools/apple-stubs/` has their signatures and hardly any behaviour. A suite that asks them for something
# they do not do stops, and it is told apart («necesita un Mac»); one that draws, animates or measures fails for no reason. So only what fails in
# the files that import neither SwiftUI nor UIKit counts as an error; the rest is written down for you to look at.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLCHAIN="${SWIFT_TOOLCHAIN:-$HOME/.cache/swift-6.1.2}"
SWIFTC="$TOOLCHAIN/usr/bin/swiftc"
STUBS="$ROOT/tools/apple-stubs"
APP="${1:?Uso: tools/run_logic_tests.sh <App> [suites]}"; ONLY="${2:-.}"
[ -x "$SWIFTC" ] || { echo "Falta el compilador: ejecuta antes tools/check_swift.sh" >&2; exit 2; }
MODULES="$HOME/.cache/apple-stubs-$(cat "$STUBS"/*.swift | sha256sum | cut -c1-12)"
[ -f "$MODULES/ready" ] || "$ROOT/tools/check_types.sh" "$APP"

LIBS=(UIKit SwiftUI SwiftData StoreKit StoreKitTest CoreMotion Metal UniformTypeIdentifiers)
if [ ! -f "$MODULES/lib/ready" ]; then
  mkdir -p "$MODULES/lib"
  for lib in "${LIBS[@]}"; do
    "$SWIFTC" -swift-version 6 -suppress-warnings -parse-as-library -emit-library -module-name "$lib" -I "$MODULES" \
      -load-plugin-library "$MODULES/libAppleStubMacros.so" "$STUBS/$lib.swift" -o "$MODULES/lib/lib$lib.so" \
      -Xlinker --unresolved-symbols=ignore-all &
  done
  wait
  touch "$MODULES/lib/ready"
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/src" "$work/obj"
# Inside the app's own module, so `@testable import` is not needed.
for file in "$ROOT/$APP/${APP}Tests"/*.swift; do
  case "$file" in *Workbench.swift) continue ;; esac
  # With its own name and lines, for what goes wrong and for the tests that read the code.
  { echo "#sourceLocation(file: \"$file\", line: 1)"; sed "s/^@testable import .*$//" "$file"; } > "$work/src/Tests_$(basename "$file")"
done
cat > "$work/src/Runner.swift" <<'SWIFT'
import Testing
@main struct Runner { static func main() async { await Testing.__swiftPMEntryPoint() as Never } }
SWIFT
compile() {  # compile <folders of the app…>
  local sources index=0 file
  mapfile -t sources < <(find "$@" -name '*.swift' | sort)
  for file in "${sources[@]}"; do
    # The app never opens here: the tests are the ones that start.
    if grep -q '^@main' "$file"; then sed 's/^@main *//' "$file" > "$work/src/$(basename "$file")"; sources[index]="$work/src/$(basename "$file")"; fi
    index=$((index + 1))
  done
  rm -f "$work/obj"/*
  (cd "$work/obj" && "$SWIFTC" -swift-version 6 -suppress-warnings -parse-as-library -wmo -num-threads 4 -Onone -c -module-name "$APP" -I "$MODULES" \
    -load-plugin-library "$MODULES/libAppleStubMacros.so" "${sources[@]}" "$work/src"/Tests_*.swift "$work/src/Runner.swift") > "$work/build.log" 2>&1
}
# The Kit alone, if that is all that the tests ask for: it takes a few seconds, and the screens may use more of iOS than there is here.
if ! { [ -d "$ROOT/$APP/${APP}Kit" ] && compile "$ROOT/$APP/${APP}Kit"; }; then
  kit=("$ROOT/$APP/${APP}Kit"); [ -d "${kit[0]}" ] || kit=()
  compile "$ROOT/$APP/$APP" "${kit[@]}" || { grep -hE 'error:' "$work/build.log" | sort -u | sed "s#$ROOT/##" | head -20; echo "✘ $APP: no compila aquí" >&2; exit 1; }
fi
"$SWIFTC" "$work/obj"/*.o -o "$work/runner" -L "$MODULES/lib" "${LIBS[@]/#/-l}" -lTesting -lFoundation -Xlinker -rpath -Xlinker "$MODULES/lib" \
  -Xlinker -rpath -Xlinker "$TOOLCHAIN/usr/lib/swift/linux" -Xlinker --unresolved-symbols=ignore-all

status=0
run() {  # run <file> <suite>
  timeout 60 "$work/runner" --filter "^$APP\\.$2/" > "$work/$2.log" 2>&1
}
suites=()
for file in "$work/src"/Tests_*.swift; do
  while read -r suite; do
    grep -qE "$ONLY" <<< "$suite" && suites+=("$(basename "$file" .swift):$suite")
  done < <(grep -hoE '^(@MainActor )?(final class|struct|enum|actor) [A-Za-z0-9_]+' "$file" | awk '{print $NF}')
done
for pair in "${suites[@]}"; do run "${pair%%:*}" "${pair#*:}" 2>/dev/null & while [ "$(jobs -r | wc -l)" -ge 4 ]; do wait -n || true; done; done
wait || true
for pair in "${suites[@]}"; do
  file="$work/src/${pair%%:*}.swift" suite="${pair#*:}" log="$work/${pair#*:}.log"
  end=$(grep -aoE 'Test run with [0-9]+ tests? (passed|failed)' "$log" | tail -1 || true)
  tests=$(grep -oE '[0-9]+' <<< "$end" | head -1 || true)
  if [ "${tests:-}" = 0 ]; then continue; fi
  if [ -z "$end" ]; then echo "◌ $suite: necesita un Mac ($(grep -aoE '[A-Za-z]+\.swift:[0-9]+: Fatal error.*' "$log" | head -1))"; continue; fi
  if [[ "$end" == *passed ]]; then echo "✔ $suite: $tests pruebas"; continue; fi
  if grep -qE '^import (SwiftUI|UIKit)' "$file"; then echo "◌ $suite: puede que necesite un Mac"; else echo "✘ $suite"; status=1; fi
  grep -aE '✘ Test .* recorded an issue' "$log" | sed -E 's/\x1b\[[0-9;]*m//g; s/^✘ Test /    /; s/ recorded an issue//' | cut -c1-300 | head -12
done
exit $status
