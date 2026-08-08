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

mkdir -p "$macos_dir"
install -m 755 "$bin_dir/eggbabeWebP" "$macos_dir/eggbabeWebP"
install -m 644 "$script_dir/Packaging/Info.plist" "$contents_dir/Info.plist"
xattr -cr "$app_dir"
if xattr -p com.apple.FinderInfo "$app_dir" >/dev/null 2>&1; then
    xattr -d com.apple.FinderInfo "$app_dir"
fi
codesign --force --sign - "$app_dir"

echo "$app_dir"
