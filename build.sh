#!/bin/zsh
# Tests, then builds "Whack-a-Hamster.app" for Apple and Intel Macs into build/.
# NOTARY="login name" as well sends it to Apple to be checked, staples the answer on and zips it for a release.
# SIGN="Developer ID Application: ..." signs it properly. Without that it's signed for this Mac only, which is all you need to play.
# OUT=/somewhere/else builds there instead. Wanted when this folder is synced (iCloud, Seafile): syncing tags the files and codesign
# turns a tagged app away as "detritus". Rude, but it has a point.
set -e
cd "${0:A:h}"
version=$(<VERSION) scratch=${SCRATCH:-.build} out=${OUT:-build}
app=$out/Whack-a-Hamster.app

if (( $+commands[swiftlint] )); then swiftlint lint --quiet --strict; fi
swift test --scratch-path $scratch
for arch in arm64 x86_64; do swift build -c release --arch $arch --scratch-path $scratch/$arch; done

rm -rf $app && mkdir -p $app/Contents/{MacOS,Resources}
lipo -create -output $app/Contents/MacOS/Whack-a-Hamster $scratch/{arm64,x86_64}/release/WhackAHamster

icons=$scratch/hamster.iconset && mkdir -p $icons
for n in 16 32 128 256 512; do
    $app/Contents/MacOS/Whack-a-Hamster icon $n $icons/icon_${n}x$n.png
    $app/Contents/MacOS/Whack-a-Hamster icon $((n * 2)) $icons/icon_${n}x$n@2x.png
done
iconutil -c icns -o $app/Contents/Resources/hamster.icns $icons

cat > $app/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.andybateman.whack-a-hamster</string>
<key>CFBundleName</key><string>Whack-a-Hamster</string>
<key>CFBundleExecutable</key><string>Whack-a-Hamster</string>
<key>CFBundleIconFile</key><string>hamster</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSApplicationCategoryType</key><string>public.app-category.arcade-games</string>
<key>NSHighResolutionCapable</key><true/>
<key>LSMultipleInstancesProhibited</key><true/>
<key>NSHumanReadableCopyright</key><string>Made by Andy Bateman. MIT licence.</string>
</dict></plist>
PLIST

if [[ -n $SIGN ]]; then codesign --force --options runtime --timestamp --sign "$SIGN" $app
else codesign --force --sign - $app; fi
codesign --verify --strict $app
if [[ -n $NOTARY ]]; then
    zip=$out/Whack-a-Hamster-$version.zip
    ditto -c -k --keepParent $app $zip
    xcrun notarytool submit $zip --keychain-profile "$NOTARY" --wait
    xcrun stapler staple $app
    spctl --assess --type execute --verbose $app
    ditto -c -k --keepParent $app $zip # again, now it's got its ticket
fi
echo "built: $app ($version)"
