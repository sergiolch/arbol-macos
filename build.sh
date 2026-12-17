#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
app="Arbol.app/Contents"
mkdir -p .build/Arbol.iconset "$app"/{Resources,MacOS,Helpers}
cp Resources/Info.plist "$app/Info.plist"
plutil -lint "$app/Info.plist"
for lang in en es; do
    plutil -lint "Resources/$lang.lproj/Localizable.strings"
    mkdir -p "$app/Resources/$lang.lproj"
    cp "Resources/$lang.lproj/Localizable.strings" "$app/Resources/$lang.lproj/"
done
swift Resources/Icon.swift .build/Arbol.iconset
iconutil -c icns .build/Arbol.iconset -o "$app/Resources/Arbol.icns"
clang -Wall -O2 -c Sources/Monitor.c -o .build/Monitor.o
flags=(-swift-version 5 -O -import-objc-header Sources/Monitor.h Sources/{Localization,Core}.swift .build/Monitor.o)
helper="$app/Helpers/ArbolHelper"
swiftc "${flags[@]}" Sources/Helper.swift -o "$helper"
codesign --force --sign - "$helper"
digest=$(/usr/bin/openssl dgst -sha256 -r "$helper" | cut -d ' ' -f1)
echo "let helperDigest = \"$digest\"" > .build/Digest.swift
swiftc "${flags[@]}" .build/Digest.swift Sources/{Authorization,Model,Sampler,Responsiveness,ProcessTable,Panels,App}.swift -o "$app/MacOS/Arbol"
codesign --force --sign - Arbol.app
codesign --verify --deep --strict Arbol.app
echo "Aplicación lista en $PWD/Arbol.app"
