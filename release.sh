#!/bin/bash
# Builds a universal, Developer ID signed DMG and notarizes it.
#
#   ./release.sh build      build and sign dist/MacPowerZones-<version>.dmg
#   ./release.sh notarize   submit the DMG to Apple and staple the ticket
#   ./release.sh all        both
#
# Needs a "Developer ID Application" certificate in the keychain (set
# DEVELOPER_ID_APPLICATION if there is more than one) and, for notarizing, a
# notarytool keychain profile named in NOTARY_PROFILE.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="MacPowerZones"
BUNDLE_NAME="Mac Power Zones"
BUNDLE_ID="com.wiz.macpowerzones"
DIST_DIR="${ROOT}/dist"
APP_PATH="${DIST_DIR}/${BUNDLE_NAME}.app"
STAGE_DIR="${DIST_DIR}/dmg-root"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "${ROOT}/Info.plist")"
DMG_PATH="${DIST_DIR}/${APP_NAME}-${VERSION}.dmg"
MIN_MACOS="14.0"

die() { echo "error: $*" >&2; exit 1; }

developer_identity() {
    if [[ -n "${DEVELOPER_ID_APPLICATION:-}" ]]; then
        printf '%s\n' "${DEVELOPER_ID_APPLICATION}"
        return
    fi
    local identities count
    identities="$(security find-identity -v -p codesigning 2>/dev/null \
        | awk -F'"' '/Developer ID Application/ { print $2 }')"
    count="$(printf '%s\n' "${identities}" | awk 'NF { count++ } END { print count+0 }')"
    [[ "${count}" -eq 1 ]] || die "Set DEVELOPER_ID_APPLICATION to your full 'Developer ID Application: ...' identity."
    printf '%s\n' "${identities}"
}

build_arch() {
    local arch="$1"
    local args=(--package-path "${ROOT}" --configuration release
                --scratch-path "${ROOT}/.build/distribution-${arch}"
                --triple "${arch}-apple-macosx${MIN_MACOS}")
    swift build "${args[@]}" >&2
    swift build "${args[@]}" --show-bin-path
}

build_release() {
    local identity
    identity="$(developer_identity)"
    echo "Using signing identity: ${identity}"

    rm -rf "${DIST_DIR}"
    mkdir -p "${APP_PATH}/Contents/MacOS"

    lipo -create \
        "$(build_arch arm64)/${APP_NAME}" \
        "$(build_arch x86_64)/${APP_NAME}" \
        -output "${APP_PATH}/Contents/MacOS/${APP_NAME}"
    cp "${ROOT}/Info.plist" "${APP_PATH}/Contents/Info.plist"
    mkdir -p "${APP_PATH}/Contents/Resources"
    cp "${ROOT}/Resources/AppIcon.icns" "${APP_PATH}/Contents/Resources/AppIcon.icns"

    codesign --force --timestamp --options runtime \
        --identifier "${BUNDLE_ID}" --sign "${identity}" "${APP_PATH}"
    codesign --verify --deep --strict --verbose=2 "${APP_PATH}"

    mkdir -p "${STAGE_DIR}"
    ditto "${APP_PATH}" "${STAGE_DIR}/${BUNDLE_NAME}.app"
    ln -s /Applications "${STAGE_DIR}/Applications"
    hdiutil create -volname "${BUNDLE_NAME}" -srcfolder "${STAGE_DIR}" -format UDZO -ov "${DMG_PATH}"
    codesign --force --timestamp --sign "${identity}" "${DMG_PATH}"
    rm -rf "${STAGE_DIR}"

    echo
    echo "Signed release: ${DMG_PATH}"
}

notarize_release() {
    [[ -f "${DMG_PATH}" ]] || die "Build the DMG first: ./release.sh build"
    [[ -n "${NOTARY_PROFILE:-}" ]] || die "Set NOTARY_PROFILE to a notarytool keychain profile."
    xcrun notarytool submit "${DMG_PATH}" --keychain-profile "${NOTARY_PROFILE}" --wait
    xcrun stapler staple "${DMG_PATH}"
    xcrun stapler validate "${DMG_PATH}"
    spctl --assess --type open --context context:primary-signature --verbose=2 "${DMG_PATH}"
    echo
    echo "Notarized release: ${DMG_PATH}"
}

case "${1:-}" in
    build) build_release ;;
    notarize) notarize_release ;;
    all) build_release; notarize_release ;;
    *) echo "Usage: $0 {build|notarize|all}"; exit 2 ;;
esac
