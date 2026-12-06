#!/bin/bash
# Crea dist/Disableton.app (universale: Intel + Apple Silicon, macOS 12+) e dist/disableton (riga di comando).
set -euo pipefail
cd "$(dirname "$0")/.."

BUILD="${BUILD:-1}"
COMMIT="${COMMIT:-$(git rev-parse HEAD 2>/dev/null || echo sviluppo)}"
EDITION="${DISABLETON_EDITION:-standard}"
case "$EDITION" in
  standard) APP_NAME="Disableton"; DIST_DIR=dist; DEFAULT_VERSION=0.1.0 ;;
  x) APP_NAME="Disableton X"; DIST_DIR=dist-x; DEFAULT_VERSION=1.0.0 ;;
  *) echo "DISABLETON_EDITION deve essere standard oppure x" >&2; exit 1 ;;
esac
VERSION="${VERSION:-$DEFAULT_VERSION}"
ARCHS=(--arch arm64 --arch x86_64)

swift build -c release "${ARCHS[@]}" --product DisabletonApp
swift build -c release "${ARCHS[@]}" --product disableton
BIN_DIR="$(swift build -c release "${ARCHS[@]}" --show-bin-path)"

APP="$DIST_DIR/Disableton.app"
rm -rf "$DIST_DIR"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/en.lproj" "$APP/Contents/Resources/it.lproj"
# I menu di sistema seguono la lingua di macOS (italiano su un Mac in italiano, altrimenti inglese).
for l in en it; do
  printf '"CFBundleName" = "%s";\n"CFBundleDisplayName" = "%s";\n' "$APP_NAME" "$APP_NAME" > "$APP/Contents/Resources/$l.lproj/InfoPlist.strings"
done
if [[ "$EDITION" == x ]]; then
  cp -R "Resources/Intro brevi" "$APP/Contents/Resources/"
fi
cp "$BIN_DIR/DisabletonApp" "$APP/Contents/MacOS/Disableton"
cp "$BIN_DIR/disableton" "$DIST_DIR/disableton"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key><string>${APP_NAME}</string>
    <key>DisabletonEdition</key><string>${EDITION}</string>
    <key>CFBundleIdentifier</key><string>app.disableton.Disableton</string>
    <key>CFBundleExecutable</key><string>Disableton</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleLocalizations</key><array><string>en</string><string>it</string></array>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleVersion</key><string>${BUILD}</string>
    <key>LSMinimumSystemVersion</key><string>12.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.music</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHumanReadableCopyright</key><string>Disableton</string>
    <key>DisabletonCommit</key><string>${COMMIT}</string>
</dict>
</plist>
PLIST

# Firma locale (ad hoc): sufficiente per l'uso personale, non per la distribuzione.
codesign --force --sign - "$APP"
codesign --force --sign - "$DIST_DIR/disableton"

(cd "$DIST_DIR" && ditto -c -k --keepParent Disableton.app Disableton.zip && zip -q disableton-cli.zip disableton)

echo "Creati:"
lipo -info "$APP/Contents/MacOS/Disableton"
lipo -info "$DIST_DIR/disableton"
