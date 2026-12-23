#!/bin/bash
# Copies the contract of the backend and writes its messages in Swift.
#   scripts/generate.sh <checkout of the backend>
set -euo pipefail
cd "$(dirname "$0")/.."

backend="${1:?usage: scripts/generate.sh <checkout of the backend>}"
version=37.1
checksum=0dbf9dd5ff09718aff74085866efacea8b9ae96f529f6be077c5b34d339529f1
protoc="build/protoc-$version"
protos="Core/Proto/transitmesh/v1"
generated="Core/Sources/Backend/Generated"

if [[ ! -x "$protoc/bin/protoc" ]]; then
    download="$(mktemp -d)"
    trap 'rm -rf "$download"' EXIT
    curl --fail --silent --show-error --location --output "$download/protoc.zip" \
        "https://github.com/protocolbuffers/protobuf/releases/download/v$version/protoc-$version-osx-universal_binary.zip"
    echo "$checksum  $download/protoc.zip" | shasum --algorithm 256 --check --quiet
    mkdir -p "$protoc"
    unzip -q -o "$download/protoc.zip" -d "$protoc"
fi

swift build --package-path Core --configuration release --product protoc-gen-swift --quiet
plugin="$(swift build --package-path Core --configuration release --show-bin-path)/protoc-gen-swift"

mkdir -p "$protos" "$generated"
for name in common mobility planner realtime sharing; do
    cp "$backend/proto/transitmesh/v1/$name.proto" "$protos/"
done
"$protoc/bin/protoc" --plugin="protoc-gen-swift=$plugin" --proto_path=Core/Proto \
    --swift_out="$generated" --swift_opt=Visibility=Internal --swift_opt=FileNaming=DropPath "$protos"/*.proto
