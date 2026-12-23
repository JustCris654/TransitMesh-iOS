#!/bin/bash
# Brings the texts of the code into the String Catalog, as Xcode does in its own builds.
# Run it after a change of texts, then write the plurals of the new ones by hand.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodebuild build -project TransitMesh.xcodeproj -scheme TransitMesh -destination 'generic/platform=iOS Simulator' \
    -derivedDataPath build -quiet

# A file that is gone leaves its texts in the build folder.
found=()
for data in build/Build/Intermediates.noindex/TransitMesh.build/Debug-iphonesimulator/TransitMesh.build/Objects-normal/arm64/*.stringsdata; do
    [[ -n "$(find App -name "$(basename "$data" .stringsdata).swift")" ]] && found+=(--stringsdata "$data")
done
xcrun xcstringstool sync App/Resources/Localizable.xcstrings "${found[@]}"
