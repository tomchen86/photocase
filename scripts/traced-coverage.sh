#!/usr/bin/env bash
# Traced coverage (skills/review-pr, step 6): runs only the tests that cite requirement IDs (the
# AcceptanceTests target) with coverage on, then reports the code in Sources/ they execute.
# Swift records no branch coverage; regions take its place: a region with count 0 is a branch no
# acceptance test runs. The listing shows only the files that have one.
set -euo pipefail
cd "$(dirname "$0")/.."
swift test --filter AcceptanceTests --enable-code-coverage
bin=$(swift build --show-bin-path)
# Newer toolchains build one bundle per test target; older ones one bundle for the whole package.
for name in AcceptanceTests PhotocasePackageTests; do
  binary="$bin/$name.xctest/Contents/MacOS/$name"
  [ -f "$binary" ] && break
done
options=(-instr-profile "$bin/codecov/default.profdata" -ignore-filename-regex '/(Tests|\.build)/')
xcrun llvm-cov report "$binary" "${options[@]}"
xcrun llvm-cov show "$binary" "${options[@]}" -show-regions -region-coverage-lt=100
