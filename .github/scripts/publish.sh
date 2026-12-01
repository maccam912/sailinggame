#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob

assets=(
    SailingGame-Android.apk
    SailingGame-Linux-x64.tar.gz
    SailingGame-Windows-x64.zip
    SailingGame-macOS.zip
)
for directory in releases/*; do
    name=${directory##*/}
    code=${name%%-*}
    commit=${name#*-}
    [[ "$code" =~ ^[1-9][0-9]*$ && "$commit" =~ ^[0-9a-f]{40}$ ]]
    tag="build-$commit"
    title="Sailing Game v0.1.$code"
    notes="Build of commit $commit for Android (ARM), Linux and Windows (x86-64), and macOS (Universal)."

    # A retry can complete an interrupted draft. Leave published builds intact.
    if draft=$(gh release view "$tag" --json isDraft --jq .isDraft); then
        [[ "$draft" == true ]] || continue
    else
        gh release create "$tag" --target "$commit" --draft --title "$title" --notes "$notes"
    fi

    (
        cd "$directory"
        sha256sum --strict --check SHA256SUMS.txt
        gh release upload "$tag" "${assets[@]}" SHA256SUMS.txt --clobber
    )
    gh release edit "$tag" --title "$title" --notes "$notes" --draft=false --latest=false
done

# Pushes may finish out of order. The publish job is serialized, so Latest
# always points at the greatest successfully published build number.
latest=$(gh api --paginate --slurp 'repos/{owner}/{repo}/releases?per_page=100' |
    jq -r '[.[][] | select(.draft == false and .prerelease == false)
        | select(.tag_name | test("^build-[0-9a-f]{40}$"))
        | (.name | capture("^Sailing Game v0[.]1[.](?<code>[0-9]+)$")) as $version
        | {tag: .tag_name, code: ($version.code | tonumber)}]
        | max_by(.code) | .tag // empty')
if [[ -n "$latest" ]]; then
    gh release edit "$latest" --latest
fi
