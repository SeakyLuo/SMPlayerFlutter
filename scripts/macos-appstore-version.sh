# Shared by the macOS package and upload commands, run from the project root.
version="$(awk '/^version:/ {print $2; exit}' pubspec.yaml)"
build_name="${version%%+*}"
archive_dir="$PWD/build/macos/archive"
counter="$HOME/Library/Application Support/com.seaky.smplayerFlutter/mac-appstore-build-$build_name"

resolve_store_version() {
  local action="$1" path number major minor patch prefix sequence=0 legacy=0
  if [[ "$version" == *+* ]]; then
    build_number="${version#*+}"
  else
    # macOS requires increasing CFBundleVersion across releases. 4.3.1 → 403.1.N
    IFS=. read -r major minor patch <<< "$build_name"
    if [[ ! "$build_name" =~ ^[0-9]+\.[0-9]{1,2}\.[0-9]+$ ]]; then
      echo "自动构建号需要三段版本号，次版本号不超过 99。"
      exit 1
    fi
    prefix="$((major * 100 + minor)).$patch"
    for path in "$archive_dir/Simple Melody Player-$build_name-build-"*.xcarchive "$PWD/build/macos/appstore-$build_name-build-"*; do
      [[ -d "$path" ]] || continue
      [[ "$action" == package || "$path" == *.xcarchive ]] || continue
      number="${path##*-build-}"
      number="${number%.xcarchive}"
      if [[ "$number" == "$prefix."* ]]; then
        number="${number##*.}"
        if (( number > sequence )); then sequence="$number"; fi
      elif [[ "$number" =~ ^[0-9]+$ ]] && (( number > legacy )); then
        legacy="$number"
      fi
    done
    if [[ "$action" == package ]]; then
      if [[ -f "$counter" ]]; then
        read -r number < "$counter"
        if (( number > sequence )); then sequence="$number"; fi
      fi
      build_number="$prefix.$((sequence + 1))"
    elif (( sequence > 0 )); then
      build_number="$prefix.$sequence"
    elif (( legacy > 0 )); then
      build_number="$legacy"
    else
      echo "找不到 $build_name 的归档，请先运行 macOS App Store 打包。"
      exit 1
    fi
  fi
  version="$build_name+$build_number"
  archive="$archive_dir/Simple Melody Player-$build_name-build-$build_number.xcarchive"
  export_dir="$PWD/build/macos/appstore-$build_name-build-$build_number"
}
