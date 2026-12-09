#!/bin/sh
set -eu

case "$PLATFORM_NAME" in
    iphoneos|iphonesimulator) ;;
    *) exit 0 ;;
esac

settings_bundle="$SCRIPT_OUTPUT_FILE_0"
settings_plist="$SCRIPT_OUTPUT_FILE_1"
/bin/mkdir -p "$settings_bundle"

# Settings uses a static list of rows. Personal Team iPhone builds require a
# profile when signed. Simulator and unsigned builds have no profile.
if [ "$PLATFORM_NAME" = iphonesimulator ] || [ "${CODE_SIGNING_ALLOWED:-NO}" != YES ] ||
    [ "${PROVISIONING_PROFILE_REQUIRED:-NO}" != YES ]; then
    /usr/bin/plutil -remove PreferenceSpecifiers.3 -o - "$SCRIPT_INPUT_FILE_1" > "$settings_plist"
else
    /bin/cat "$SCRIPT_INPUT_FILE_1" > "$settings_plist"
fi
