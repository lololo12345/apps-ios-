#!/usr/bin/env bash
# Type-checks a whole app on Linux in seconds: SwiftUI screens, unit tests and UI tests, not only the plain-Swift
# logic. SwiftUI, UIKit, SwiftData… do not exist here, so `tools/apple-stubs/` has the signatures the apps use (no
# behaviour): a name that is not in scope, a wrong label or type, or a main-actor mistake shows up now instead of
# after a slow CI run on a Mac. The CI still has the last word: the stubs only cover what the apps use.
#
#   tools/check_types.sh Ronda
#
# «cannot find X» about something that does exist in Apple's SDK means its signature is missing: add it to the stubs.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOLCHAIN="${SWIFT_TOOLCHAIN:-$HOME/.cache/swift-6.1.2}"
SWIFTC="$TOOLCHAIN/usr/bin/swiftc"
STUBS="$ROOT/tools/apple-stubs"
[ $# -gt 0 ] || { echo "Uso: tools/check_types.sh <App>…" >&2; exit 2; }
[ -x "$SWIFTC" ] || { echo "Falta el compilador: ejecuta antes tools/check_swift.sh" >&2; exit 2; }

# The stubs are compiled once per version (about 15 s) and kept in ~/.cache.
MODULES="$HOME/.cache/apple-stubs-$(cat "$STUBS"/*.swift | sha256sum | cut -c1-12)"
if [ ! -f "$MODULES/ready" ]; then
  mkdir -p "$MODULES"
  host="$TOOLCHAIN/usr/lib/swift/host"
  "$SWIFTC" -swift-version 5 -suppress-warnings -emit-library -module-name AppleStubMacros -I "$host" -L "$host" \
    -lSwiftSyntax -lSwiftSyntaxMacros -lSwiftSyntaxBuilder "$STUBS/Macros.swift" -o "$MODULES/libAppleStubMacros.so" \
    -Xlinker -rpath -Xlinker "$host"
  stub() {
    "$SWIFTC" -swift-version 6 -suppress-warnings -parse-as-library -emit-module -module-name "$1" -I "$MODULES" \
      -load-plugin-library "$MODULES/libAppleStubMacros.so" "$STUBS/$1.swift" -emit-module-path "$MODULES/$1.swiftmodule"
  }
  stub UIKit
  stub SwiftUI
  stub StoreKit & stub SwiftData & stub CoreMotion & stub Metal & stub UniformTypeIdentifiers & stub XCTest & wait
  stub StoreKitTest
  touch "$MODULES/ready"
fi

# Not `-typecheck`: some mistakes («sending 'view' risks causing data races», a variable read before it has a value) only show up in the
# passes that come after it. The code they write is thrown away.
check() {  # check <module> <files…>
  local module=$1; shift
  "$SWIFTC" -emit-sil -enable-batch-mode -j4 -swift-version 6 -parse-as-library -module-name "$module" -I "$MODULES" \
    -load-plugin-library "$MODULES/libAppleStubMacros.so" "$@" 2>&1 >/dev/null || true
}

status=0
for app in "$@"; do
  work="$(mktemp -d)"
  mapfile -t sources < <(find "$ROOT/$app/$app" -name '*.swift' | sort)
  [ -d "$ROOT/$app/${app}Kit" ] && mapfile -t -O ${#sources[@]} sources < <(find "$ROOT/$app/${app}Kit" -name '*.swift' | sort)
  # The unit tests are checked inside the app's own module, so `@testable import` is not needed.
  for file in "$ROOT/$app/${app}Tests"/*.swift; do
    [ -f "$file" ] && sed "s/^@testable import .*$//" "$file" > "$work/Tests_$(basename "$file")"
  done
  mapfile -t tests < <(find "$work" -name '*.swift')
  mapfile -t ui < <(find "$ROOT/$app/${app}UITests" -name '*.swift' 2>/dev/null | sort)
  check "$app" "${sources[@]}" "${tests[@]}" > "$work/app.log" &
  { [ ${#ui[@]} -eq 0 ] || check "${app}UITests" "${ui[@]}"; } > "$work/ui.log" &
  wait
  if grep -hE '^[^ |`].*error:' "$work/app.log" "$work/ui.log" | sort -u | sed "s#$ROOT/##"; then
    echo "✘ $app: errores de tipos arriba" >&2; status=1
  else
    echo "✔ $app: los tipos cuadran en $(( ${#sources[@]} + ${#tests[@]} + ${#ui[@]} )) archivos (pantallas y tests)"
  fi
  rm -rf "$work"
done
exit $status
