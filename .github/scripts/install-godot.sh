#!/usr/bin/env bash
set -euo pipefail

version=4.7.2
release="https://github.com/godotengine/godot-builds/releases/download/$version-stable"
cache="$HOME/.cache/sailinggame/godot-$version"
mkdir -p "$cache"

fetch() {
    curl --fail --location --silent --show-error --retry 3 "$release/$1" -o "$RUNNER_TEMP/$1"
    echo "$2  $RUNNER_TEMP/$1" | sha256sum --check --status
}

if [[ ! -x "$cache/godot" ]]; then
    editor="Godot_v${version}-stable_linux.x86_64"
    fetch "$editor.zip" cadd3204e728a35d3f13adb7fd0d7902636b79f6b95c40c265eb73b6c35329e4
    unzip -p "$RUNNER_TEMP/$editor.zip" "$editor" > "$cache/godot"
    chmod +x "$cache/godot"
fi

if [[ "${1:-}" == --export ]]; then
    members=(templates/version.txt templates/android_release.apk templates/linux_release.x86_64 templates/windows_release_x86_64.exe templates/macos.zip)
    for member in "${members[@]}"; do
        [[ -s "$cache/$member" ]] && continue
        archive="Godot_v${version}-stable_export_templates.tpz"
        fetch "$archive" f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011
        unzip -qo "$RUNNER_TEMP/$archive" "${members[@]}" -d "$cache"
        rm "$RUNNER_TEMP/$archive"
        break
    done

    templates="$HOME/.local/share/godot/export_templates"
    mkdir -p "$templates" "$HOME/.config/godot"
    ln -sfnT "$cache/templates" "$templates/$version.stable"

    cat > "$HOME/.config/godot/editor_settings-4.7.tres" <<SETTINGS
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$ANDROID_HOME"
export/android/java_sdk_path = "$JAVA_HOME"
SETTINGS
fi

"$cache/godot" --version
echo "GODOT_BIN=$cache/godot" >> "$GITHUB_ENV"
