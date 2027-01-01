#!/bin/bash
# Builds the packages attached to a release, without any developer identity:
# an unsigned IPA to sign yourself, and a Mac app with an ad-hoc signature.
#
# Usage: build.release.sh ios|macos <output file>
set -euo pipefail

platform=${1:?ios or macos}
output=${2:?output file}
mkdir -p "$(dirname "$output")"
output="$(cd "$(dirname "$output")" && pwd)/$(basename "$output")"
root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$root"

case "$platform" in
ios)
    destination='generic/platform=iOS'
    products=Release-iphoneos
    signing=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=)
    ;;
macos)
    destination='generic/platform=macOS'
    products=Release
    # Keeps the sandbox: without a signature there would be no entitlements.
    # The hardened runtime only loads libraries signed by the same team, and an
    # ad-hoc signature has none.
    signing=(CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual OTHER_CODE_SIGN_FLAGS= ENABLE_HARDENED_RUNTIME=NO)
    ;;
*)
    echo "unknown platform: $platform" >&2
    exit 1
    ;;
esac

# Signing settings of whoever builds must not end up in a public package.
project=$work/source
git ls-files -z --cached --others --exclude-standard |
    while IFS= read -r -d '' file; do
        # Files deleted but not committed yet are still listed.
        if [ -e "$file" ]; then printf '%s\0' "$file"; fi
    done | rsync -a --from0 --files-from=- ./ "$project/"
: >"$project/Configuration/Developer.xcconfig"

format=(cat)
if command -v xcbeautify >/dev/null; then
    format=(xcbeautify --quiet)
fi
xcodebuild -workspace "$project/Pineash.xcworkspace" -scheme Pineash -configuration Release \
    -destination "$destination" -derivedDataPath "$work/build" \
    -skipPackagePluginValidation -skipMacroValidation \
    DEVELOPMENT_TEAM= "${signing[@]}" build | "${format[@]}"

app=$work/build/Build/Products/$products/Pineash.app
rm -f "$output"
if [ "$platform" = ios ]; then
    mkdir "$work/Payload"
    cp -R "$app" "$work/Payload/"
    (cd "$work" && zip -qry "$output" Payload)
else
    codesign --verify --deep --strict "$app"
    ditto -c -k --sequesterRsrc --keepParent "$app" "$output"
fi
python3 "$root/Resources/Scripts/check.release.privacy.py" "$output"
