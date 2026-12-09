#!/bin/sh
set -eu

case "$PLATFORM_NAME" in
    iphoneos|iphonesimulator) ;;
    *) exit 0 ;;
esac

settings_bundle="$SCRIPT_OUTPUT_FILE_0"
settings_plist="$settings_bundle/Root.plist"
/bin/mkdir -p "$settings_bundle"
/bin/cp "$SCRIPT_INPUT_FILE_1" "$settings_plist"

# Settings uses a static list of rows. Personal Team iPhone builds require a
# profile when signed. Simulator and unsigned builds have no profile.
if [ "$PLATFORM_NAME" = iphonesimulator ] || [ "${CODE_SIGNING_ALLOWED:-NO}" != YES ] ||
    [ "${PROVISIONING_PROFILE_REQUIRED:-NO}" != YES ]; then
    /usr/libexec/PlistBuddy -c 'Delete :PreferenceSpecifiers:3' "$settings_plist"
fi
