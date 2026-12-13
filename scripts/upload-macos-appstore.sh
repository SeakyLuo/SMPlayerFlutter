#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(sed -n 's/^version: *\([^ ]*\).*/\1/p' pubspec.yaml)"
[[ "$version" == *+* ]] || { echo 'pubspec.yaml 必须包含版本号和构建号。'; exit 1; }
build_name="${version%%+*}"
build_number="${version#*+}"
archive="$PWD/build/macos/archive/Simple Melody Player-$build_name-build-$build_number.xcarchive"
[[ -d "$archive" ]] || { echo "找不到 $version 的归档，请先运行 macOS App Store 打包。"; exit 1; }
options="$(mktemp "${TMPDIR:-/tmp}/smplayer-upload.XXXXXXXX")"
trap 'rm -f "$options"' EXIT
cat > "$options" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>destination</key><string>upload</string>
<key>manageAppVersionAndBuildNumber</key><false/>
<key>method</key><string>app-store-connect</string>
<key>signingStyle</key><string>automatic</string>
<key>teamID</key><string>7LB7J48HY7</string>
<key>uploadSymbols</key><true/>
</dict></plist>
PLIST
echo "正在上传 macOS $version 到 App Store Connect…"
xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$options" -allowProvisioningUpdates
echo "上传完成，请等待 App Store Connect 处理构建版本。"
