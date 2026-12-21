#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
set -eu
cd "$(dirname "$0")"
# Persist the selected public signing identity outside the build directory.
# Changing the signing requirement invalidates macOS accessibility grants.
identity_file="$HOME/Library/Application Support/DateCalendar/signing-identity"
identity="${CODE_SIGN_IDENTITY:-}"
version="${APP_VERSION:-1.0.0}"
build_number="${BUILD_NUMBER:-1}"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$build_number" =~ ^[1-9][0-9]*$ ]] || {
    echo "Invalid APP_VERSION or BUILD_NUMBER" >&2
    exit 1
}
build_args=(-c release)
sign_args=(--force)
if [[ "${ARCHIVE_ONLY:-0}" == 1 ]]; then
    # This intermediate archive is never published as a release.
    [[ "${DISTRIBUTION:-0}" != 1 ]] || exit 1
    identity="-"
    build_args+=(--arch arm64 --arch x86_64)
else
    available="$(security find-identity -v -p codesigning)"
fi
if [[ "${DISTRIBUTION:-0}" == 1 ]]; then
    if [[ -z "$identity" ]]; then
        identity="$(awk '/"Developer ID Application:/ {print $2; exit}' <<<"$available")"
    fi
    if ! grep -Fq " $identity \"Developer ID Application:" <<<"$available"; then
        echo "배포 빌드에는 Developer ID Application 인증서가 필요합니다." >&2
        exit 1
    fi
    build_args+=(--arch arm64 --arch x86_64)
    sign_args+=(--options runtime --timestamp)
elif [[ -z "$identity" && -f "$identity_file" ]]; then
    identity="$(cat "$identity_file")"
elif [[ -z "$identity" ]]; then
    identity="$(awk '/"Apple Development:/ {print $2; exit}' <<<"$available")"
fi
if [[ "${ARCHIVE_ONLY:-0}" != 1 ]] && { [[ ! "$identity" =~ ^[[:xdigit:]]{40}$ ]] || ! grep -Fq " $identity " <<<"$available"; }; then
    echo "DateCalendar 서명 인증서를 사용할 수 없습니다. CODE_SIGN_IDENTITY에 유효한 인증서의 SHA-1 지문을 지정하세요." >&2
    exit 1
fi
swift build "${build_args[@]}"
app="${1:-.build/DateCalendar.app}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/AppIcon.iconset
swift Tools/AppIcon.swift .build/AppIcon.iconset
iconutil -c icns .build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
cp "$(swift build "${build_args[@]}" --show-bin-path)/DateCalendar" "$app/Contents/MacOS/"
cp LICENSE "$app/Contents/Resources/LICENSE.txt"
cat >"$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.datecalendar.app</string>
<key>CFBundleExecutable</key><string>DateCalendar</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleName</key><string>DateCalendar</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$build_number</string>
<key>NSHumanReadableCopyright</key><string>Copyright © 2026 aodjo</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>LSUIElement</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
if [[ "${ARCHIVE_ONLY:-0}" == 1 || "${DISTRIBUTION:-0}" == 1 ]]; then
    plutil -insert DateCalendarSourceURL -string "https://github.com/aodjo/dateCalendar/tree/v$version" "$app/Contents/Info.plist"
fi
codesign "${sign_args[@]}" --sign "$identity" "$app"
codesign --verify --strict "$app"
if [[ "${DISTRIBUTION:-0}" != 1 && "${ARCHIVE_ONLY:-0}" != 1 ]]; then
    mkdir -p "$(dirname "$identity_file")"
    printf '%s\n' "$identity" > "$identity_file"
fi
