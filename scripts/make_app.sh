#!/bin/sh
# Build Qubit3D.app (release), ad-hoc sign it, and produce a zip + DMG in dist/.
# Version defaults to the latest reachable git tag (leading "v" stripped);
# override with e.g. VERSION=1.2.3 ./scripts/make_app.sh
set -eu

cd "$(dirname "$0")/.."

VERSION="${VERSION:-}"
if [ -z "$VERSION" ]; then
    TAG=$(git describe --tags --abbrev=0 2>/dev/null || echo "")
    VERSION=$(printf %s "$TAG" | sed 's/^v//')
    [ -n "$VERSION" ] || VERSION="0.0.0-dev"
fi

APP_NAME=Qubit3D
DIST=dist
APP="$DIST/$APP_NAME.app"
ZIP="$DIST/$APP_NAME-$VERSION-macOS.zip"
DMG="$DIST/$APP_NAME-$VERSION.dmg"

echo "==> Building $APP_NAME $VERSION (release)"
swift build -c release --product "$APP_NAME"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/release/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"
cp Packaging/Icon.icns "$APP/Contents/Resources/Icon.icns"
sed "s/__VERSION__/$VERSION/g" Packaging/Info.plist > "$APP/Contents/Info.plist"
chmod +x "$APP/Contents/MacOS/$APP_NAME"

echo "==> Ad-hoc signing"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
plutil -lint "$APP/Contents/Info.plist" >/dev/null

rm -f "$ZIP" "$DMG"
ditto -c -k --keepParent "$APP" "$ZIP"

STAGING=$(mktemp -d)
trap 'rm -rf "$STAGING"' EXIT
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING" -format UDZO "$DMG" >/dev/null

echo "==> Done:"
echo "    $APP"
echo "    $ZIP"
echo "    $DMG"
