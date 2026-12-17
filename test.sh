#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./build.sh
clang -O2 Tests/Fixture.c -o .build/ArbolFixture
swiftc -swift-version 5 -import-objc-header Sources/Monitor.h Sources/{Localization,Core,Authorization,Model,Sampler,Responsiveness}.swift .build/Digest.swift Tests/Tests.swift .build/Monitor.o -o .build/Tests
.build/Tests
