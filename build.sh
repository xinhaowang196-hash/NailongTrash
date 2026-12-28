#!/bin/bash
# Build locally without fetching dependencies or modifying the installed app.
set -euo pipefail
cd "$(dirname "$0")"
root=$PWD
work="$root/.build"
assets="$root/Assets"
app="$root/dist/奶龙废纸篓.app"
mkdir -p "$work" "$root/dist"
case "${1:-}" in
    "") archs=("$(uname -m)") ;;
    --universal) archs=(arm64 x86_64) ;;
    *) echo "用法：bash build.sh [--universal]" >&2; exit 2 ;;
esac
if [[ ! -s "$assets/Timing.json" || ! -s "$assets/Laugh.wav" || ! -d "$assets/Poses" ]]; then
    echo "缺少 Assets。请重新下载完整源码。" >&2
    exit 1
fi
if [[ -e "$app" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" != "$(plutil -extract CFBundleIdentifier raw Info.plist)" ]]; then
    echo "输出位置已有其他应用，已停止。" >&2
    exit 1
fi

# Stage locally so cloud filesystem metadata does not enter the signature or release ZIP.
stage=$(mktemp -d "${TMPDIR:-/tmp}/NailongTrash.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
bundle="$stage/奶龙废纸篓.app"
dest="$bundle/Contents"
mkdir -p "$dest/MacOS" "$dest/Resources/Poses"
bins=()
for arch in "${archs[@]}"; do
    bin="$stage/DragonTrash-$arch"
    xcrun swiftc -O -module-cache-path "$work/cache" -target "$arch-apple-macosx13.0" Sources/*.swift -o "$bin"
    bins+=("$bin")
done
if [[ ${#bins[@]} == 1 ]]; then
    cp "${bins[0]}" "$dest/MacOS/DragonTrash"
else
    xcrun lipo -create "${bins[@]}" -output "$dest/MacOS/DragonTrash"
fi
xcrun swiftc -O -module-cache-path "$work/cache" Sources/Scene.swift Tools/Render.swift -o "$work/render"
"$work/render" "$assets" icon "$stage/Icon.png"
icons="$stage/Dragon.iconset"
mkdir "$icons"
for n in 16 32 128 256 512; do
    sips -z "$n" "$n" "$stage/Icon.png" --out "$icons/icon_${n}x${n}.png" >/dev/null
    sips -z "$((n * 2))" "$((n * 2))" "$stage/Icon.png" --out "$icons/icon_${n}x${n}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$dest/Resources/Dragon.icns"
cp -X Info.plist "$dest/"
cp -X "$assets/Laugh.wav" "$assets/Timing.json" "$dest/Resources/"
cp -X "$assets/Poses/"*.png "$dest/Resources/Poses/"
plutil -lint "$dest/Info.plist"
codesign --force --sign - "$bundle"
codesign --verify --strict --all-architectures "$bundle"
if [[ -d "$app" ]]; then
    # Keep the previous copy out of the way so removed resources cannot survive a rebuild.
    mv "$app" "$stage/previous.app"
fi
if ! ditto --norsrc --noextattr --noacl "$bundle" "$app"; then
    if [[ -d "$stage/previous.app" ]]; then
        if [[ -d "$app" ]]; then mv "$app" "$stage/incomplete.app"; fi
        mv "$stage/previous.app" "$app"
    fi
    exit 1
fi
codesign --verify --all-architectures "$app"
echo "已构建 $app"
if [[ "${1:-}" == --universal ]]; then
    zip="$root/dist/NailongTrash-macOS-Universal.zip"
    ditto -c -k --keepParent --norsrc --noextattr --noacl "$bundle" "$zip"
    ditto -x -k --norsrc --noextattr --noacl "$zip" "$stage/check"
    checked="$stage/check/奶龙废纸篓.app"
    codesign --verify --strict --all-architectures "$checked"
    xcrun lipo "$checked/Contents/MacOS/DragonTrash" -verify_arch arm64 x86_64
    (cd "$root/dist" && shasum -a 256 NailongTrash-macOS-Universal.zip > SHA256SUMS.txt)
    echo "已校验通用版 $zip"
fi
