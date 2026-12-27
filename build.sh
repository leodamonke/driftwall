#!/bin/bash
# Builds the app and its DMG into build/. "./build.sh app" stops before the DMG.
set -euo pipefail
cd "$(dirname "$0")"
NAME="Driftwall"; ID="app.grabbit.driftwall"; VERSION="1.2"
OUT="${OUT:-build}"; APP="$OUT/$NAME.app"; EXT="$APP/Contents/Extensions/DriftwallWallpaper.appex"
rm -rf "$OUT/dmg" "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/Videos" "$EXT/Contents/MacOS"

pids=()
for arch in ${ARCHS:-arm64 x86_64}; do
  swiftc -O -swift-version 5 -target $arch-apple-macosx26.0 App/*.swift Shared/*.swift -o "$OUT/app-$arch" & pids+=($!)
  swiftc -O -swift-version 5 -target $arch-apple-macosx26.0 -module-name DriftwallWallpaper -parse-as-library -application-extension \
    -import-objc-header Extension/Private.h -Xlinker -e -Xlinker _NSExtensionMain Extension/*.swift Shared/*.swift -o "$OUT/ext-$arch" & pids+=($!)
done
for p in "${pids[@]}"; do wait "$p"; done
lipo -create "$OUT"/app-* -output "$APP/Contents/MacOS/$NAME"
lipo -create "$OUT"/ext-* -output "$EXT/Contents/MacOS/DriftwallWallpaper"
rm "$OUT"/app-* "$OUT"/ext-*
# these come with the app; the app downloads the others from the "backgrounds-1" release when they are wanted
cp -c videos/{aurora,village,reef,rain,planet,silk,nightshift,garden,robots}.mov videos/ridgeline-*.mov "$APP/Contents/Resources/Videos/"
cp -R backgrounds "$APP/Contents/Resources/Backgrounds"
cp tools/icon.icns "$APP/Contents/Resources/AppIcon.icns"
cp LICENSES.txt "$APP/Contents/Resources/"

plist() { # file, then the keys of its dictionary
  printf '%s' '<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>' "$2" '</dict></plist>' > "$1"
  plutil -lint -s "$1"
}
COMMON="<key>CFBundleShortVersionString</key><string>$VERSION</string><key>CFBundleVersion</key><string>${BUILD:-$(date +%Y%m%d%H%M)}</string>
<key>LSMinimumSystemVersion</key><string>26.0</string><key>CFBundleInfoDictionaryVersion</key><string>6.0</string><key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>"
plist "$APP/Contents/Info.plist" "$COMMON
<key>CFBundleName</key><string>$NAME</string><key>CFBundleExecutable</key><string>$NAME</string>
<key>CFBundleIdentifier</key><string>$ID</string><key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleIconFile</key><string>AppIcon</string><key>LSApplicationCategoryType</key><string>public.app-category.entertainment</string>
<key>NSHighResolutionCapable</key><true/>
<key>CFBundleDocumentTypes</key><array><dict><key>CFBundleTypeRole</key><string>Viewer</string><key>LSHandlerRank</key><string>None</string>
<key>LSItemContentTypes</key><array><string>public.movie</string><string>public.image</string></array></dict></array>"
plist "$EXT/Contents/Info.plist" "$COMMON
<key>CFBundleName</key><string>$NAME</string><key>CFBundleDisplayName</key><string>$NAME</string><key>CFBundleExecutable</key><string>DriftwallWallpaper</string>
<key>CFBundleIdentifier</key><string>$ID.wallpaper</string><key>CFBundlePackageType</key><string>XPC!</string>
<key>EXAppExtensionAttributes</key><dict><key>EXExtensionPointIdentifier</key><string>com.apple.wallpaper</string></dict>"
plist "$OUT/ext.entitlements" "<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.temporary-exception.files.home-relative-path.read-only</key><array><string>/Library/Application Support/$ID/</string></array>"

# "-" signs without an identity. With a paid Developer ID, set SIGN to it and notarize the DMG.
codesign --force --options runtime --entitlements "$OUT/ext.entitlements" --sign "${SIGN:--}" "$EXT"
codesign --force --options runtime --sign "${SIGN:--}" "$APP"
rm "$OUT/ext.entitlements"
codesign --verify --deep --strict "$APP"
"$APP/Contents/MacOS/$NAME" --self-test
[ "${1:-}" = app ] && exit

mkdir "$OUT/dmg"; cp -Rc "$APP" "$OUT/dmg/"; ln -s /Applications "$OUT/dmg/Applications"
hdiutil create -quiet -ov -volname "$NAME" -srcfolder "$OUT/dmg" -format UDZO "$OUT/$NAME.dmg"
rm -rf "$OUT/dmg"; ls -lh "$OUT/$NAME.dmg"
