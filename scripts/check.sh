#!/usr/bin/env bash
# The full check CI runs (sessions run only the parts their change touches): lint,
# format check, typecheck, tests, then the requirement trace. Contract for the block
# below: exit non-zero if anything fails, and have the tests write JUnit XML into
# reports/junit/ so scripts/trace_check.py can see which requirements pass.
set -euo pipefail
cd "$(dirname "$0")/.."
# Start empty: a stale report would let a removed or now-skipped test still count.
rm -rf reports/junit && mkdir -p reports/junit
# The trace runs last, even when a step below fails: in the red phase its report is the
# point. Keep this line when you replace the block.
trap 'status=$?; python3 scripts/trace_check.py || status=1; exit "$status"' EXIT

# Lint and format check: swift-format, which comes with the Swift toolchain. Settings: .swift-format.
swift format lint --strict --recursive Package.swift Sources Tests App
# The core imports no interface framework (ADR-0002). An import may follow attributes (@preconcurrency, @_exported,
# @_spi(…)) and an access level, and may name a kind (import struct SwiftUI.Color). The list is the common
# interface frameworks; review catches any other.
ui_frameworks='SwiftUI|SwiftUICore|UIKit|AppKit|Cocoa|AVKit|PhotosUI|QuickLookUI|MapKit|Charts|WebKit|WatchKit|WidgetKit'
ui_import="^[[:space:]]*((@[A-Za-z_][A-Za-z0-9_]*(\\([^)]*\\))?|open|public|package|internal|fileprivate|private)[[:space:]]+)*"
ui_import+="import[[:space:]]+((typealias|struct|class|enum|protocol|let|var|func)[[:space:]]+)?($ui_frameworks)([.;[:space:]]|$)"
if grep -rnE "$ui_import" Sources/PhotocaseCore; then
  echo "Sources/PhotocaseCore imports an interface framework (ADR-0002)." >&2
  exit 1
fi
# Typecheck: build the core, the tool, and the tests, then the app for Mac and for iPhone and iPad.
swift build --build-tests
for destination in 'generic/platform=macOS' 'generic/platform=iOS Simulator'; do
  xcodebuild build -quiet -project App/Photocase.xcodeproj -scheme Photocase -destination "$destination" \
    -derivedDataPath .build/xcode CODE_SIGNING_ALLOWED=NO
done
# Tests. Swift Testing writes reports/junit/swift-swift-testing.xml; XCTest, if any, writes swift.xml. The time zone
# is one far from UTC, so a test of a day in UTC fails code that takes the machine's day.
TZ=Pacific/Kiritimati swift test --skip-build --xunit-output reports/junit/swift.xml
