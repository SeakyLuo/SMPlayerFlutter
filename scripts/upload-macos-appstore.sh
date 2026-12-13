#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/macos-appstore-version.sh
resolve_store_version upload
[[ -d "$archive" ]] || { echo "找不到 $version 的归档，请先运行 macOS App Store 打包。"; exit 1; }
[[ -f "$export_dir/Simple Melody Player.pkg" ]] || { echo "$version 未完成导出，请先重新打包。"; exit 1; }
actual_name="$(/usr/libexec/PlistBuddy -c "Print :ApplicationProperties:CFBundleShortVersionString" "$archive/Info.plist")"
actual_number="$(/usr/libexec/PlistBuddy -c "Print :ApplicationProperties:CFBundleVersion" "$archive/Info.plist")"
[[ "$actual_name+$actual_number" == "$version" ]] || { echo "归档实际版本 $actual_name+$actual_number 与 $version 不符，已停止上传。"; exit 1; }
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
