#!/bin/sh
# Builds the lure sheet tool and draws it: tools/lures/build.sh out.png [lure ids…]
set -e
here=$(cd "$(dirname "$0")/../.." && pwd)
sdk=$(xcrun --sdk macosx --show-sdk-path)
bin=${TMPDIR:-/tmp}/lure-sheet
xcrun swiftc -O -target arm64-apple-ios17.0-macabi -sdk "$sdk" -Fsystem "$sdk/System/iOSSupport/System/Library/Frameworks" \
  -I "$sdk/System/iOSSupport/usr/lib/swift" -L "$sdk/System/iOSSupport/usr/lib/swift" \
  "$here"/EgingLab/MeshGeometry.swift "$here"/EgingLab/EgiMesh.swift "$here"/EgingLab/LureMesh.swift "$here"/EgingLab/EgiPaint.swift "$here"/EgingLab/Gear.swift \
  "$here"/tools/lures/main.swift -o "$bin"
out=$1; shift
"$bin" "$out" "$here/Assets" "$@"
