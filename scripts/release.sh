#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tag=${1:-}
if [[ ! "$tag" =~ ^v[1-9][0-9]{0,3}\.(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)$ ]]; then
    echo "Expected a stable version such as v1.0.0" >&2
    exit 2
fi
version=${tag#v}
name="Arbol-$version-universal.dmg"
mkdir -p dist
tmp=$(mktemp -d "${TMPDIR:-/tmp}/arbol-release.XXXXXXXX")
mounted=false
cleanup() {
    if [[ "$mounted" == true ]]; then
        hdiutil detach "$tmp/mount" -quiet || return 1
    fi
    rm -r -- "$tmp"
}
trap cleanup EXIT

# Build in isolation so a local bundle cannot introduce stale files into a release.
mkdir "$tmp/src" "$tmp/image" "$tmp/mount"
cp -R Sources Resources Tests build.sh test.sh "$tmp/src/"
(
    cd "$tmp/src"
    ARBOL_UNIVERSAL=1 ARBOL_VERSION="$version" ./test.sh
)
ditto --noextattr --norsrc "$tmp/src/Arbol.app" "$tmp/image/Arbol.app"
ln -s /Applications "$tmp/image/Applications"
cp LICENSE "$tmp/image/LICENSE.txt"

hdiutil create -quiet -volname "Árbol $version" -fs HFS+ -format UDZO \
    -srcfolder "$tmp/image" "$tmp/$name"
hdiutil verify "$tmp/$name"
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$tmp/mount" "$tmp/$name"
mounted=true
bundle="$tmp/mount/Arbol.app"
codesign --verify --deep --strict --all-architectures "$bundle"
for binary in MacOS/Arbol Helpers/ArbolHelper; do
    archs=$(lipo -archs "$bundle/Contents/$binary")
    echo "$binary: $archs"
    [[ " $archs " == *" arm64 "* && " $archs " == *" x86_64 "* ]]
done
for key in CFBundleShortVersionString CFBundleVersion; do
    [[ "$(plutil -extract "$key" raw "$bundle/Contents/Info.plist")" == "$version" ]]
done
[[ "$(readlink "$tmp/mount/Applications")" == /Applications ]]
cmp LICENSE "$tmp/mount/LICENSE.txt"
cmp "$tmp/src/Arbol.app/Contents/Helpers/ArbolHelper" "$bundle/Contents/Helpers/ArbolHelper"
hdiutil detach "$tmp/mount" -quiet
mounted=false

mv "$tmp/$name" "dist/$name"
cd dist
shasum -a 256 "$name" > "$name.sha256"
shasum -a 256 -c "$name.sha256"
