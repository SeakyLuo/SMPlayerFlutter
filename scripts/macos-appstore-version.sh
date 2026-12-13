# Shared by the macOS package and upload commands, run from the project root.
version="$(awk '/^version:/ {print $2; exit}' pubspec.yaml)"
build_name="${version%%+*}"
[[ -n "$build_name" ]] || { echo 'pubspec.yaml 缺少版本号。'; exit 1; }
archive_dir="$PWD/build/macos/archive"
counter="$HOME/Library/Application Support/com.seaky.smplayerFlutter/mac-appstore-build"

resolve_store_version() {
  local action="$1" path number
  if [[ "$version" == *+* ]]; then
    build_number="${version#*+}"
  else
    build_number=0
    for path in "$archive_dir"/"Simple Melody Player-"*-build-*.xcarchive "$PWD"/build/macos/appstore-*-build-*; do
      [[ -d "$path" ]] || continue
      if [[ "$action" == upload && "$path" != "$archive_dir/Simple Melody Player-$build_name-build-"*.xcarchive ]]; then
        continue
      fi
      number="${path##*-build-}"
      number="${number%.xcarchive}"
      if [[ "$number" =~ ^[1-9][0-9]*$ ]] && (( number > build_number )); then
        build_number="$number"
      fi
    done
    if [[ "$action" == package ]]; then
      # Keep numbering across flutter clean.
      if [[ -f "$counter" ]]; then
        read -r number < "$counter"
        if (( number > build_number )); then build_number="$number"; fi
      fi
      build_number=$((build_number + 1))
    elif (( build_number == 0 )); then
      echo "找不到 $build_name 的归档，请先运行 macOS App Store 打包。"
      exit 1
    fi
  fi
  version="$build_name+$build_number"
  archive="$archive_dir/Simple Melody Player-$build_name-build-$build_number.xcarchive"
  export_dir="$PWD/build/macos/appstore-$build_name-build-$build_number"
}
