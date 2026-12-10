#!/usr/bin/env bash
set -euo pipefail
shopt -s nullglob
failed=0
for directory in releases/*; do
    apk="$directory/LittleIndustries.apk"
    if [[ ! -s "$apk" ]] || ! (cd "$directory" && sha256sum --strict --check SHA256SUMS.txt); then
        echo "::error::Missing APK or checksum mismatch in $directory"
        failed=1
        continue
    fi
    { read -r version; read -r code; read -r commit; } < "$directory/VERSION"
    tag="v$version"
    title="Little Industries $version"
    notes="Android build $version (version code $code) of commit $commit.

Install LittleIndustries.apk on an Android phone (allow installs from unknown sources). Later numbered builds update earlier versions in place."
    # Retry interrupted uploads while the release is still a draft.
    if draft=$(gh release view "$tag" --json isDraft --jq .isDraft 2>/dev/null); then
        if [[ "$draft" != true ]]; then
            echo "Release $tag already exists"
            continue
        fi
    else
        gh release create "$tag" --target "$commit" --title "$title" --notes "$notes" --draft
    fi
    gh release upload "$tag" "$apk" "$directory/SHA256SUMS.txt" --clobber
    gh release edit "$tag" --draft=false --latest=false
done
exit "$failed"
