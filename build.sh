#!/bin/bash
set -eu
cd "$(dirname "$0")"
export PATH="$HOME/.cargo/bin:$PATH"
export CARGO_TARGET_DIR="$PWD/target"
cargo test --offline --locked
cargo build --offline --release --locked
lib=target/release/libsaykey.a
for name in TestBar TestKeys TestSession TestDraft TestVoice; do
 clang -O2 -fobjc-arc -framework Cocoa -framework Carbon "$name.m" "$lib" -o "target/$name"
 "target/$name"
done
app="$PWD/target/SayKey.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" target/Pad.iconset
clang -O2 -fobjc-arc -framework Cocoa Icon.m -o target/Icon
target/Icon
iconutil -c icns target/Pad.iconset -o "$app/Contents/Resources/Pad.icns"
clang -O2 -fobjc-arc -framework Cocoa -framework Carbon Pad.m "$lib" -Wl,-dead_strip -o "$app/Contents/MacOS/SayKey"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>org.saykey.keyboard</string>
<key>CFBundleIconFile</key><string>Pad.icns</string>
<key>CFBundleName</key><string>SayKey</string>
<key>CFBundleExecutable</key><string>SayKey</string>
<key>CFBundleVersion</key><string>10</string>
<key>CFBundleShortVersionString</key><string>1.9</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign -v "$app"
