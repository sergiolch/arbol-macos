#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
app="Arbol.app/Contents"
mkdir -p .build/Arbol.iconset "$app"/{Resources,MacOS,Helpers}
cp Resources/Info.plist "$app/Info.plist"
if [[ -n "${ARBOL_VERSION:-}" ]]; then
    plutil -replace CFBundleShortVersionString -string "$ARBOL_VERSION" "$app/Info.plist"
    plutil -replace CFBundleVersion -string "$ARBOL_VERSION" "$app/Info.plist"
fi
plutil -lint "$app/Info.plist"
for lang in en es; do
    plutil -lint "Resources/$lang.lproj/Localizable.strings"
    mkdir -p "$app/Resources/$lang.lproj"
    cp "Resources/$lang.lproj/Localizable.strings" "$app/Resources/$lang.lproj/"
done
swift Resources/Icon.swift .build/Arbol.iconset
iconutil -c icns .build/Arbol.iconset -o "$app/Resources/Arbol.icns"
architectures=("$(uname -m)")
if [[ "${ARBOL_UNIVERSAL:-0}" == 1 ]]; then
    architectures=(arm64 x86_64)
fi
for arch in "${architectures[@]}"; do
    clang -Wall -O2 -arch "$arch" -c Sources/Monitor.c -o ".build/Monitor-$arch.o"
done
# The test executable links the native object.
cp ".build/Monitor-$(uname -m).o" .build/Monitor.o

build_executable() {
    local output="$1" arch slice
    shift
    local slices=()
    for arch in "${architectures[@]}"; do
        slice=".build/$(basename "$output")-$arch"
        swiftc -swift-version 5 -target "$arch-apple-macosx$MACOSX_DEPLOYMENT_TARGET" -O \
            -import-objc-header Sources/Monitor.h Sources/{Localization,Core}.swift \
            ".build/Monitor-$arch.o" "$@" -o "$slice"
        slices+=("$slice")
    done
    if [[ ${#slices[@]} -eq 1 ]]; then
        cp "${slices[0]}" "$output"
    else
        lipo -create "${slices[@]}" -output "$output"
    fi
}

# The app verifies the signed helper as a whole, including both CPU slices.
helper="$app/Helpers/ArbolHelper"
build_executable "$helper" Sources/Helper.swift
codesign --force --sign - "$helper"
digest=$(/usr/bin/openssl dgst -sha256 -r "$helper" | cut -d ' ' -f1)
echo "let helperDigest = \"$digest\"" > .build/Digest.swift
build_executable "$app/MacOS/Arbol" .build/Digest.swift \
    Sources/{Authorization,Model,Sampler,Responsiveness,ProcessTable,Panels,App}.swift
codesign --force --sign - Arbol.app
codesign --verify --deep --strict Arbol.app
echo "Aplicación lista en $PWD/Arbol.app"
