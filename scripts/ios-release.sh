#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../apps/svotao-ios"

BUILD_ONLY=0
if [ "${1:-}" = "--build-only" ]; then
  BUILD_ONLY=1
fi

VERSION=$(grep -m1 MARKETING_VERSION project.yml | sed 's/.*"\(.*\)".*/\1/')
BUNDLE_PREFIX=$(grep -m1 '^ *BUNDLE_PREFIX:' project.yml | sed 's/.*BUNDLE_PREFIX: *//; s/ *$//')
GROUP_ID="group.$BUNDLE_PREFIX.svotao"
TAG="svotao-v$VERSION"
OUT="$(pwd)/build-ipa"
ENTITLEMENTS="$OUT/entitlements.plist"

xcodegen generate
rm -rf "$OUT" && mkdir -p "$OUT/Payload"
xcodebuild -project Svotao.xcodeproj -scheme Svotao -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' -derivedDataPath "$OUT/dd" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build
cp -R "$OUT/dd/Build/Products/Release-iphoneos/Svotao.app" "$OUT/Payload/"

cat > "$ENTITLEMENTS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.security.application-groups</key>
	<array>
		<string>$GROUP_ID</string>
	</array>
</dict>
</plist>
PLIST

APP="$OUT/Payload/Svotao.app"
APPEX="$APP/PlugIns/SvotaoWidgets.appex"
codesign -f -s - --entitlements "$ENTITLEMENTS" "$APPEX"
codesign -f -s - --entitlements "$ENTITLEMENTS" "$APP"

check_group() {
  local bundle="$1" entitlements
  entitlements=$(codesign -d --entitlements - --xml "$bundle" 2>/dev/null || true)
  case "$entitlements" in
    *"$GROUP_ID"*) ;;
    *)
      echo "error: $GROUP_ID is missing from the entitlements of $bundle" >&2
      exit 1
      ;;
  esac
}
check_group "$APPEX"
check_group "$APP"

(cd "$OUT" && zip -qry Svotao.ipa Payload)

if [ "$BUILD_ONLY" -eq 1 ]; then
  echo "IPA: $OUT/Svotao.ipa"
  exit 0
fi

if gh release view "$TAG" >/dev/null 2>&1; then
  gh release upload "$TAG" "$OUT/Svotao.ipa" --clobber
else
  gh release create "$TAG" "$OUT/Svotao.ipa" --title "Svotao $VERSION" \
    --notes "Unsigned IPA for LiveContainer / SideStore."
fi
gh workflow run svotao-ios-source.yml -f tag="$TAG"
echo "Source: https://stefanove.github.io/svotao/apps.json"
