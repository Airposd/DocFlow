#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
# Keep signed products away from File Provider metadata added to some project folders.
build="$TMPDIR/docflow-$(pwd | cksum | cut -d' ' -f1)"
plugin="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
if [ -f "$plugin/libTestingMacros.dylib" ]; then
    set -- -Xswiftc -plugin-path -Xswiftc "$plugin" "$@"
fi
exec swift test --scratch-path "$build" "$@"
