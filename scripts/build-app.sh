#!/bin/zsh

set -euo pipefail

configuration="${1:-release}"
if [[ "$configuration" != "debug" && "$configuration" != "release" ]]; then
    print -u2 "Usage: $0 [debug|release]"
    exit 2
fi

project_root="${0:A:h:h}"
app_path="$project_root/.build/LumenDisk.app"
contents_path="$app_path/Contents"
module_cache_path="$project_root/.build/ModuleCache"

find_developer_directory() {
    if [[ -n "${DEVELOPER_DIR:-}" && -x "$DEVELOPER_DIR/usr/bin/xcodebuild" ]]; then
        print "$DEVELOPER_DIR"
        return
    fi

    local selected_path
    selected_path="$(/usr/bin/xcode-select -p 2>/dev/null || true)"
    if [[ -x "$selected_path/usr/bin/xcodebuild" ]]; then
        print "$selected_path"
        return
    fi

    local xcode_app
    for xcode_app in /Applications/Xcode*.app(N); do
        if [[ -x "$xcode_app/Contents/Developer/usr/bin/xcodebuild" ]]; then
            print "$xcode_app/Contents/Developer"
            return
        fi
    done

    print -u2 "A full Xcode installation is required to build LumenDisk."
    print -u2 "Install Xcode in /Applications or set DEVELOPER_DIR to its Contents/Developer directory."
    exit 1
}

export DEVELOPER_DIR="$(find_developer_directory)"
export CLANG_MODULE_CACHE_PATH="$module_cache_path"
export SWIFTPM_MODULECACHE_OVERRIDE="$module_cache_path"

cd "$project_root"
mkdir -p "$module_cache_path"
print "Building with $DEVELOPER_DIR"
# LUMEN_UNIVERSAL=1 builds one binary for Apple silicon and Intel, as releases are.
build_arguments=(--disable-sandbox -c "$configuration")
if [[ "${LUMEN_UNIVERSAL:-0}" == 1 ]]; then
    build_arguments+=(--arch arm64 --arch x86_64)
fi
xcrun swift build "${build_arguments[@]}"
binary_path="$(xcrun swift build "${build_arguments[@]}" --show-bin-path)/LumenDisk"

mkdir -p "$contents_path/MacOS" "$contents_path/Resources"
cp -f "$binary_path" "$contents_path/MacOS/LumenDisk"
cp -f "$project_root/Support/Info.plist" "$contents_path/Info.plist"
# LUMEN_VERSION (a tag such as v0.2.0, or 0.2.0) and LUMEN_BUILD_NUMBER override the
# versions in Support/Info.plist; releases take them from the tag and the run number.
if [[ -n "${LUMEN_VERSION:-}" ]]; then
    version="${LUMEN_VERSION#v}"
    if [[ ! "$version" =~ '^[0-9]+(\.[0-9]+){1,2}$' ]]; then
        print -u2 "LUMEN_VERSION must look like v1.2.3, got: $LUMEN_VERSION"
        exit 2
    fi
    plutil -replace CFBundleShortVersionString -string "$version" "$contents_path/Info.plist"
fi
if [[ -n "${LUMEN_BUILD_NUMBER:-}" ]]; then
    plutil -replace CFBundleVersion -string "$LUMEN_BUILD_NUMBER" "$contents_path/Info.plist"
fi
cp -f "$project_root/Support/AppIcon.icns" "$contents_path/Resources/AppIcon.icns"
# The translations. SwiftUI looks strings up in the app's own bundle.
for localization in "$project_root"/Support/*.lproj(N); do
    rm -rf "$contents_path/Resources/${localization:t}"
    cp -R "$localization" "$contents_path/Resources/"
done

# Without LUMEN_SIGN_IDENTITY the app is signed ad hoc, which is enough to run it on
# this Mac. To hand it to someone else, sign it with a Developer ID certificate:
#
#     LUMEN_SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" ./scripts/build-app.sh
sign_identity="${LUMEN_SIGN_IDENTITY:--}"
if [[ "$sign_identity" == "-" ]]; then
    codesign --force --sign - "$app_path"
else
    # Notarisation requires the hardened runtime and a secure timestamp.
    codesign --force --options runtime --timestamp --sign "$sign_identity" "$app_path"
fi

# Notarisation: Apple checks the app and its ticket is stapled to it, so Gatekeeper
# opens it on any Mac. Credentials come either from LUMEN_NOTARY_PROFILE, a profile saved
# with `xcrun notarytool store-credentials`, or from an App Store Connect API key:
# LUMEN_NOTARY_KEY_PATH (the .p8), LUMEN_NOTARY_KEY_ID and LUMEN_NOTARY_ISSUER (CI).
notary_credentials=()
if [[ -n "${LUMEN_NOTARY_PROFILE:-}" ]]; then
    notary_credentials=(--keychain-profile "$LUMEN_NOTARY_PROFILE")
elif [[ -n "${LUMEN_NOTARY_KEY_PATH:-}" ]]; then
    if [[ -z "${LUMEN_NOTARY_KEY_ID:-}" || -z "${LUMEN_NOTARY_ISSUER:-}" ]]; then
        print -u2 "LUMEN_NOTARY_KEY_PATH needs LUMEN_NOTARY_KEY_ID and LUMEN_NOTARY_ISSUER."
        exit 2
    fi
    notary_credentials=(--key "$LUMEN_NOTARY_KEY_PATH" --key-id "$LUMEN_NOTARY_KEY_ID" --issuer "$LUMEN_NOTARY_ISSUER")
fi
if (( ${#notary_credentials} )); then
    if [[ "$sign_identity" == "-" ]]; then
        print -u2 "Notarising needs LUMEN_SIGN_IDENTITY: Apple rejects ad hoc signatures."
        exit 2
    fi
    archive_path="$project_root/.build/LumenDisk.zip"
    rm -f "$archive_path"
    /usr/bin/ditto -c -k --keepParent "$app_path" "$archive_path"
    submission="$(xcrun notarytool submit "$archive_path" "${notary_credentials[@]}" --wait --timeout 30m --output-format json)"
    print "$submission"
    submission_id="$(print -r -- "$submission" | plutil -extract id raw -o - - 2>/dev/null || true)"
    submission_status="$(print -r -- "$submission" | plutil -extract status raw -o - - 2>/dev/null || true)"
    if [[ "$submission_status" != "Accepted" ]]; then
        print -u2 "Apple did not accept the app (status: ${submission_status:-unknown})."
        [[ -n "$submission_id" ]] && xcrun notarytool log "$submission_id" "${notary_credentials[@]}" >&2 || true
        exit 1
    fi
    xcrun stapler staple "$app_path"
    xcrun stapler validate "$app_path"
    # The archive to hand out holds the app with its ticket.
    rm -f "$archive_path"
    /usr/bin/ditto -c -k --keepParent "$app_path" "$archive_path"
    print "$archive_path"
fi

# Finder and the Dock keep the old icon until the bundle's date changes.
touch "$app_path"

print "$app_path"
