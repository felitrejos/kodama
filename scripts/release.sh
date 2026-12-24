#!/bin/zsh
# Builds Kodama.app, signs it with the Kodo Code Signing identity from the keychain given, and
# packages it into build/release: Kodama-<version>.dmg, a drag-to-install disk image, and
# appcast.xml, the feed installed copies update from, with this version's notes from
# CHANGELOG.md.
#
# Every release is signed by the same self-signed certificate, so macOS treats each update
# as the same app and keeps its microphone and audio capture permissions. The app isn't
# notarized, so macOS asks before the first launch.
#
# KODAMA_UPDATE_KEY holds the private key the update is signed with, the other half of
# SUPublicEDKey in Info.plist.
#
#     KODAMA_UPDATE_KEY=<key> scripts/release.sh <keychain>
set -euo pipefail

keychain=$1
update_key=$KODAMA_UPDATE_KEY
unset KODAMA_UPDATE_KEY
cd "$(dirname "$0")/.."
./scripts/build-app.sh

app=build/Kodama.app
sign() { codesign --force --sign "Kodo Code Signing" --keychain "$keychain" --options runtime --timestamp=none "$@"; }
sparkle=$app/Contents/Frameworks/Sparkle.framework
for part in XPCServices/Installer.xpc XPCServices/Downloader.xpc Autoupdate Updater.app; do
    sign --preserve-metadata=entitlements "$sparkle/Versions/B/$part"
done
sign "$sparkle"
sign "$app/Contents/Resources/Kodo.driver"
sign --entitlements Resources/Kodama.entitlements "$app"
codesign --verify --strict --deep -R "=$(cat scripts/app.requirement)" "$app"

version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist")
out=build/release
rm -rf "$out"
mkdir -p "$out"
awk -v version="$version," '/^## / { found = $2 == version; next } found' CHANGELOG.md > "$out/Kodama-$version.md"
grep -q . "$out/Kodama-$version.md" || { echo "CHANGELOG.md has no section for $version" >&2; exit 1; }
dmg="$out/Kodama-$version.dmg"
uvx --quiet --from dmgbuild==2.0.0 --with ds_store==1.3.4 --with mac_alias==2.2.4 \
    dmgbuild -s Resources/dmg/settings.py -D app="$app" Kodama "$dmg"

printf %s "$update_key" | build/xcode/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast \
    --ed-key-file - --embed-release-notes --maximum-deltas 0 \
    --download-url-prefix "https://github.com/felitrejos/kodama/releases/download/v$version/" "$out"
grep -q sparkle:edSignature "$out/appcast.xml" || { echo "The update isn't signed" >&2; exit 1; }

echo "Built $dmg"
