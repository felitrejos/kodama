#!/bin/zsh
# Builds build/Kodama.app from project.yml: the app and its Sound output driver, for Apple
# silicon and Intel. Pass --install to copy it to /Applications.
#
# A local build is signed ad hoc, so macOS asks for the microphone and audio capture
# permissions again after each rebuild. Releases are signed by scripts/release.sh.
set -euo pipefail

cd "$(dirname "$0")/.."
xcodegen generate --quiet
xcodebuild -quiet -project Kodama.xcodeproj -scheme Kodama -configuration Release \
    -derivedDataPath build/xcode -destination 'generic/platform=macOS' build

rm -rf build/Kodama.app
cp -R build/xcode/Build/Products/Release/Kodama.app build/Kodama.app

if [[ "${1:-}" == "--install" ]]; then
    rm -rf /Applications/Kodama.app
    cp -R build/Kodama.app /Applications/
    echo "Installed /Applications/Kodama.app"
else
    echo "Built build/Kodama.app"
fi
