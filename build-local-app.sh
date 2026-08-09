#!/bin/bash

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "$0")" && pwd)"
if [[ -z "$script_dir" || "$script_dir" == "/" ]]; then
    echo "无法确定项目目录。" >&2
    exit 1
fi

swift test --package-path "$script_dir"
swift build -c release --package-path "$script_dir"

bin_dir="$(swift build -c release --package-path "$script_dir" --show-bin-path)"
if [[ -z "$bin_dir" || ! -x "$bin_dir/eggbabeWebP" ]]; then
    echo "没有找到已构建的 eggbabeWebP 可执行文件。" >&2
    exit 1
fi

app_dir="$script_dir/dist/eggbabeWebP.app"
contents_dir="$app_dir/Contents"
macos_dir="$contents_dir/MacOS"
resources_dir="$contents_dir/Resources"
icon_source="$script_dir/Packaging/AppIcon.svg"
icon_work_dir="$script_dir/.build/AppIcon.iconset"
icon_file="$script_dir/.build/AppIcon.icns"

if [[ ! -f "$icon_source" ]]; then
    echo "没有找到应用图标源文件。" >&2
    exit 1
fi

mkdir -p "$macos_dir" "$resources_dir" "$icon_work_dir"
sips -s format png "$icon_source" --out "$icon_work_dir/icon_512x512@2x.png" >/dev/null
sips -z 512 512 "$icon_work_dir/icon_512x512@2x.png" --out "$icon_work_dir/icon_512x512.png" >/dev/null
sips -z 512 512 "$icon_work_dir/icon_512x512@2x.png" --out "$icon_work_dir/icon_256x256@2x.png" >/dev/null
sips -z 256 256 "$icon_work_dir/icon_512x512@2x.png" --out "$icon_work_dir/icon_256x256.png" >/dev/null
sips -z 256 256 "$icon_work_dir/icon_512x512@2x.png" --out "$icon_work_dir/icon_128x128@2x.png" >/dev/null
sips -z 128 128 "$icon_work_dir/icon_512x512@2x.png" --out "$icon_work_dir/icon_128x128.png" >/dev/null
sips -z 64 64 "$icon_work_dir/icon_512x512@2x.png" --out "$icon_work_dir/icon_32x32@2x.png" >/dev/null
sips -z 32 32 "$icon_work_dir/icon_512x512@2x.png" --out "$icon_work_dir/icon_32x32.png" >/dev/null
sips -z 32 32 "$icon_work_dir/icon_512x512@2x.png" --out "$icon_work_dir/icon_16x16@2x.png" >/dev/null
sips -z 16 16 "$icon_work_dir/icon_512x512@2x.png" --out "$icon_work_dir/icon_16x16.png" >/dev/null
iconutil --convert icns "$icon_work_dir" --output "$icon_file"

install -m 755 "$bin_dir/eggbabeWebP" "$macos_dir/eggbabeWebP"
install -m 644 "$script_dir/Packaging/Info.plist" "$contents_dir/Info.plist"
install -m 644 "$icon_file" "$resources_dir/AppIcon.icns"
xattr -cr "$app_dir"
if xattr -p com.apple.FinderInfo "$app_dir" >/dev/null 2>&1; then
    xattr -d com.apple.FinderInfo "$app_dir"
fi
codesign --force --sign - "$app_dir"
xattr -d com.apple.FinderInfo "$app_dir" >/dev/null 2>&1 || :

echo "$app_dir"
