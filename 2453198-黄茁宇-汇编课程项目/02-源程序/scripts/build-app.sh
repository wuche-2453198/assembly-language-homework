#!/bin/sh
set -eu
root=$(CDPATH='' cd "$(dirname "$0")/.." && pwd)
build="$root/build/macos"
cmake -S "$root" -B "$build" -G "Unix Makefiles" \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 -DSCANLITE_BUILD_APP=ON -DBUILD_TESTING=ON
cmake --build "$build"
ctest --test-dir "$build" --output-on-failure
printf 'ScanLite: %s/ScanLite.app\n' "$build"
