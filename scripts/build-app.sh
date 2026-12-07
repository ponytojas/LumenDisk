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
xcrun swift build --disable-sandbox -c "$configuration"
binary_path="$(xcrun swift build --disable-sandbox -c "$configuration" --show-bin-path)/LumenDisk"

mkdir -p "$contents_path/MacOS" "$contents_path/Resources"
cp -f "$binary_path" "$contents_path/MacOS/LumenDisk"
cp -f "$project_root/Support/Info.plist" "$contents_path/Info.plist"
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

# With LUMEN_NOTARY_PROFILE, a profile saved with `xcrun notarytool store-credentials`,
# Apple checks the app and its ticket is attached, so Gatekeeper opens it elsewhere.
if [[ -n "${LUMEN_NOTARY_PROFILE:-}" ]]; then
    if [[ "$sign_identity" == "-" ]]; then
        print -u2 "Notarising needs LUMEN_SIGN_IDENTITY: Apple rejects ad hoc signatures."
        exit 2
    fi
    archive_path="$project_root/.build/LumenDisk.zip"
    /usr/bin/ditto -c -k --keepParent "$app_path" "$archive_path"
    xcrun notarytool submit "$archive_path" --keychain-profile "$LUMEN_NOTARY_PROFILE" --wait
    xcrun stapler staple "$app_path"
    # The archive to hand out holds the app with its ticket.
    /usr/bin/ditto -c -k --keepParent "$app_path" "$archive_path"
    print "$archive_path"
fi

# Finder and the Dock keep the old icon until the bundle's date changes.
touch "$app_path"

print "$app_path"
