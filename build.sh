#!/bin/zsh
# Builds build/Trackheart.app for Apple silicon and Intel. With --dmg, also packs it into
# build/Trackheart.dmg. Needs Xcode.
set -euo pipefail
cd "$(dirname "$0")"

version=0.4.2
flags=(-c release --product Trackheart --arch arm64 --arch x86_64)
swift build $flags

app=build/Trackheart.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build $flags --show-bin-path)/Trackheart" "$app/Contents/MacOS/Trackheart"
# Debug information would carry this Mac's folder names into the finished app.
strip -S -x "$app/Contents/MacOS/Trackheart"
cp -R Resources/*.lproj "$app/Contents/Resources/"
# Writes both the layered icon (Assets.car) and the flat one for older macOS (Trackheart.icns).
# actool needs full paths.
xcrun actool "$PWD/Design/Trackheart.icon" --compile "$PWD/$app/Contents/Resources" --app-icon Trackheart \
    --platform macosx --minimum-deployment-target 15.0 \
    --output-partial-info-plist "$(mktemp)" > /dev/null
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleExecutable</key><string>Trackheart</string>
    <key>CFBundleIconFile</key><string>Trackheart</string>
    <key>CFBundleIconName</key><string>Trackheart</string>
    <key>CFBundleIdentifier</key><string>local.trackheart</string>
    <key>CFBundleName</key><string>Trackheart</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.healthcare-fitness</string>
    <key>LSMinimumSystemVersion</key><string>15.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>Created by Omar Hamama, OmarHamamax@gmail.com</string>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
echo "Built $app"

if [[ "${1:-}" == --dmg ]]; then
    staging=$(mktemp -d)
    art=$(mktemp -d)
    trap 'rm -rf "$staging" "$art"' EXIT
    cp -R "$app" "$staging/"
    ln -s /Applications "$staging/Applications"
    # The window's background, sharp on both normal and Retina screens, and where the icons sit on it.
    mkdir "$staging/.background"
    sips -s format png -z 400 640 Design/installer/background.svg --out "$art/1x.png" > /dev/null
    sips -s format png -z 800 1280 Design/installer/background.svg --out "$art/2x.png" > /dev/null
    tiffutil -cathidpicheck "$art/1x.png" "$art/2x.png" -out "$staging/.background/background.tiff" 2> /dev/null
    python3 Design/installer/layout.py Trackheart "$staging/.DS_Store"
    cp "$app/Contents/Resources/Trackheart.icns" "$staging/.VolumeIcon.icns"
    hdiutil create -quiet -volname Trackheart -srcfolder "$staging" -format UDRW "$art/disk.dmg"
    # Marks the disk as having its own icon. The mark has to be made on the disk: copying loses it.
    hdiutil attach -quiet -nobrowse -noautoopen -mountpoint "$art/disk" "$art/disk.dmg"
    xattr -wx com.apple.FinderInfo "$(printf '0%.0s' {1..16})04$(printf '0%.0s' {1..46})" "$art/disk"
    hdiutil detach -quiet "$art/disk"
    rm -f build/Trackheart.dmg
    hdiutil convert -quiet "$art/disk.dmg" -format UDZO -o build/Trackheart.dmg
    echo "Built build/Trackheart.dmg"
fi
