#!/bin/bash
# Everything that must pass before a commit: style, flows of the package, build without warnings.
# With --ui also the tests on a simulator: scripts/check.sh --ui "iPhone 18 Pro"
set -euo pipefail
cd "$(dirname "$0")/.."

swift format lint --strict --recursive --parallel App Card CardContent UITests Core/Package.swift Core/Tests \
    Core/Sources/Domain Core/Sources/Guidance $(find Core/Sources/Backend -name '*.swift' -not -path '*/Generated/*')
if LC_ALL=C git grep -nI --untracked $'\xe2\x80\x94' -- . ; then echo "em dash found"; exit 1; fi

swift test --package-path Core --quiet

if [[ "${1:-}" == "--ui" ]]; then
    destination="platform=iOS Simulator,${2:+name=$2}"
    [[ "${2:-}" =~ ^[0-9A-F-]{36}$ ]] && destination="platform=iOS Simulator,id=$2"
    xcodebuild test -project TransitMesh.xcodeproj -scheme TransitMesh -destination "$destination" -derivedDataPath build \
        -collect-test-diagnostics never -quiet
else
    xcodebuild build -project TransitMesh.xcodeproj -scheme TransitMesh -destination 'generic/platform=iOS Simulator' \
        -derivedDataPath build -quiet
fi
echo "All good."
