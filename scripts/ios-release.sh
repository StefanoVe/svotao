#!/usr/bin/env bash
# Build the unsigned Svotao IPA locally and attach it to a GitHub release.
# The "Svotao iOS source" workflow then publishes apps.json on GitHub Pages.
set -euo pipefail
cd "$(dirname "$0")/../apps/svotao-ios"

VERSION=$(grep -m1 MARKETING_VERSION project.yml | sed 's/.*"\(.*\)".*/\1/')
TAG="svotao-v$VERSION"
OUT="$(pwd)/build-ipa"

xcodegen generate
rm -rf "$OUT" && mkdir -p "$OUT/Payload"
xcodebuild -project Svotao.xcodeproj -scheme Svotao -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$OUT/dd" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
cp -R "$OUT/dd/Build/Products/Release-iphoneos/Svotao.app" "$OUT/Payload/"
(cd "$OUT" && zip -qry Svotao.ipa Payload)

if gh release view "$TAG" >/dev/null 2>&1; then
  gh release upload "$TAG" "$OUT/Svotao.ipa" --clobber
  # asset replaced on an existing release: re-run the source workflow by hand
  gh workflow run svotao-ios-source.yml -f tag="$TAG"
else
  gh release create "$TAG" "$OUT/Svotao.ipa" --title "Svotao $VERSION" \
    --notes "Unsigned IPA for LiveContainer / SideStore."
fi
echo "Source: https://stefanove.github.io/svotao/apps.json"
