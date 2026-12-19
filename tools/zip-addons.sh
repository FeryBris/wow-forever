#!/usr/bin/env bash
# Zips SoT addons for upload in Admin > Companion > Addons.
#
#   tools/zip-addons.sh                 SoT, SoT_Logs, SoT_EPGP and SoT_Guild
#   tools/zip-addons.sh SoT SoT_EPGP    only these
#
# Each zip holds the addon's own folder (SoT/SoT.toc, SoT/Core.lua...), as
# SoT Companion extracts it straight into Interface/AddOns. Only files git
# tracks go in - WebData.lua (written by the Companion), saved data and
# anything else lying in the folder stay out. The files are taken as they are
# on disk, so uncommitted changes are included (the script warns about them).
#
# Output: dist/<Addon>-<Version>.zip in the game folder (ignored by git).
# The addon's zips of other versions are deleted; git can rebuild them.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ADDONS_DIR="$ROOT/Interface/AddOns"
OUT_DIR="$ROOT/dist"
DEFAULT_ADDONS=(SoT SoT_Logs SoT_EPGP SoT_Guild)

command -v zip >/dev/null || { echo "zip is not installed" >&2; exit 1; }

addons=("$@")
[ ${#addons[@]} -eq 0 ] && addons=("${DEFAULT_ADDONS[@]}")

mkdir -p "$OUT_DIR"
cd "$ADDONS_DIR"

for addon in "${addons[@]}"; do
    toc="$addon/$addon.toc"
    if [ ! -f "$toc" ]; then
        echo "$addon: no $toc - skipped" >&2
        continue
    fi

    version="$(sed -n 's/^## Version:[[:space:]]*//p' "$toc" | tr -d '\r' | head -n1)"
    [ -n "$version" ] || { echo "$addon: no '## Version:' in $toc - skipped" >&2; continue; }

    mapfile -t files < <(git ls-files -- "$addon")
    if [ ${#files[@]} -eq 0 ]; then
        echo "$addon: git tracks no files in it - skipped" >&2
        continue
    fi

    if [ -n "$(git status --porcelain -- "$addon")" ]; then
        echo "$addon: has uncommitted changes (zipped as they are on disk):" >&2
        git status --short -- "$addon" | sed 's/^/    /' >&2
    fi

    zipfile="$OUT_DIR/$addon-$version.zip"
    rm -f "$zipfile"
    # -X: no extra file attributes (uid/gid, timestamps), so the zip doesn't
    # carry this machine's details.
    zip -q -X "$zipfile" "${files[@]}"
    # Only now that the new one is there. "-[0-9]": SoT's don't match SoT_EPGP's.
    find "$OUT_DIR" -maxdepth 1 -type f -name "$addon-[0-9]*.zip" ! -name "$addon-$version.zip" -delete

    echo "$addon $version -> $zipfile ($(du -h "$zipfile" | cut -f1), ${#files[@]} files)"
done
