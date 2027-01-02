#!/bin/bash
set -eu
cd "$(dirname "$0")"
export PATH="$HOME/.cargo/bin:$PATH"
export CARGO_TARGET_DIR="$PWD/target"
cargo test --offline --locked
cargo build --offline --release --locked
lib=target/release/libsaykey.a
clang -O2 -c passport_link.c -o target/passport_link.o
for name in TestBar TestKeys TestSession TestDraft TestVoice; do
 clang -O2 -fobjc-arc -framework Cocoa -framework Carbon -framework Speech -framework CoreBluetooth "$name.m" passport_ble.m target/passport_link.o "$lib" -o "target/$name"
 "target/$name"
done
clang -O2 -fobjc-arc -framework Foundation TestPassport.m passport_link.c -o target/TestPassport
target/TestPassport
app="$PWD/target/SayKey.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" target/Pad.iconset
clang -O2 -fobjc-arc -framework Cocoa Icon.m -o target/Icon
target/Icon
iconutil -c icns target/Pad.iconset -o "$app/Contents/Resources/Pad.icns"
clang -O2 -fobjc-arc -framework Cocoa -framework Carbon -framework Speech -framework CoreBluetooth Pad.m passport_ble.m target/passport_link.o "$lib" -Wl,-dead_strip -o "$app/Contents/MacOS/SayKey"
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
<key>NSSpeechRecognitionUsageDescription</key><string>SayKey 用本机语音识别把 Passport 麦克风录入的声音转成文字。</string>
<key>NSBluetoothAlwaysUsageDescription</key><string>SayKey 通过蓝牙连接 AI Passport，以便切换到这台 Mac。</string>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign -v "$app"
