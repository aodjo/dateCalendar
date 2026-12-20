#!/bin/bash
set -eu
cd "$(dirname "$0")"
# Persist the selected public signing identity outside the build directory.
# Changing the signing requirement invalidates macOS accessibility grants.
identity_file="$HOME/Library/Application Support/DateCalendar/signing-identity"
identity="${CODE_SIGN_IDENTITY:-}"
available="$(security find-identity -v -p codesigning)"
if [[ -z "$identity" && -f "$identity_file" ]]; then
    identity="$(cat "$identity_file")"
elif [[ -z "$identity" ]]; then
    identity="$(awk '/"Apple Development:/ {print $2; exit}' <<<"$available")"
fi
if [[ ! "$identity" =~ ^[[:xdigit:]]{40}$ ]] || ! grep -Fq " $identity " <<<"$available"; then
    echo "DateCalendar 서명 인증서를 사용할 수 없습니다. CODE_SIGN_IDENTITY에 유효한 인증서의 SHA-1 지문을 지정하세요." >&2
    exit 1
fi
swift build -c release
app="${1:-.build/DateCalendar.app}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/AppIcon.iconset
swift Tools/AppIcon.swift .build/AppIcon.iconset
iconutil -c icns .build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
cp "$(swift build -c release --show-bin-path)/DateCalendar" "$app/Contents/MacOS/"
cat >"$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.datecalendar.app</string>
<key>CFBundleExecutable</key><string>DateCalendar</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleName</key><string>DateCalendar</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>LSUIElement</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
codesign --force --sign "$identity" "$app"
codesign --verify --strict "$app"
mkdir -p "$(dirname "$identity_file")"
printf '%s\n' "$identity" > "$identity_file"
