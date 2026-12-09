# Releasing to your Mac and iPhone

Use a clean checkout of the current `main` commit with its full Git history. Include the local audio files from `AnimenzPlayer/Music/` in the first migration-capable replacement build for each installation. Keep the source library until the copied library and listening state have been verified on both devices. Include `AnimenzPlayer/lectures/` in each build that should play those bundled courses. Run the [verification commands](../CONTRIBUTING.md#running-tests) before building a release.

## Build and identify a release

Use full Xcode and keep the existing bundle identifier and signing identity. For iPhone, use the same Personal Team as the current installation. The following commands embed the first-parent commit count as the build number and the full Git commit as `AnimenzReleaseCommit` in each signed app's Info.plist.

```sh
git status --short
release_commit=$(git rev-parse --verify HEAD)
release_build=$(git rev-list --first-parent --count "$release_commit")
release_output=$(mktemp -d)
printf 'Commit %s\nBuild %s\nBuild output %s\n' "$release_commit" "$release_build" "$release_output"

xcodebuild -project AnimenzPlayer.xcodeproj -scheme AnimenzPlayer \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath "$release_output/Mac" CURRENT_PROJECT_VERSION="$release_build" \
  ANIMENZ_RELEASE_COMMIT="$release_commit" build

xcodebuild -project AnimenzPlayer.xcodeproj -scheme AnimenzPlayer \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$release_output/iPhone" CURRENT_PROJECT_VERSION="$release_build" \
  ANIMENZ_RELEASE_COMMIT="$release_commit" build
```

Check both bundles before replacing either installation. The commit and build number should match the values printed above. The bundle identifier should match the existing installation. A first migration-capable build for a device should also contain its bundled Music. Check for the lecture packages in `Contents/Resources/lectures` on Mac and `lectures` at the iPhone bundle root.

```sh
release_mac_app="$release_output/Mac/Build/Products/Release/AnimenzPlayer.app"
release_iphone_app="$release_output/iPhone/Build/Products/Release-iphoneos/AnimenzPlayer.app"
for release_plist in "$release_mac_app/Contents/Info.plist" "$release_iphone_app/Info.plist"; do
  for release_key in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion AnimenzReleaseCommit; do
    printf '%s ' "$release_key"
    /usr/bin/plutil -extract "$release_key" raw -o - "$release_plist"
  done
done
```

## Find the installed build and deadline

On Mac, choose **About AnimenzPlayer** from the app menu to see the version, build number, and short commit. On iPhone, launch the app once after installing it, then open **Settings → Apps → AnimenzPlayer** and look under **About**. The **Install expires** row shows the provisioning profile's deadline in local time. Builds without an embedded commit show **Development build**.

The iPhone app shows a reinstall reminder when you launch it or return to it during the last 48 hours. Dismiss the reminder to hide it until the next local calendar day. Use the same in-place reinstall routine when the reminder appears.

## Check the iPhone expiration date

Read the exact profile date from the signed iPhone app and keep it with the release record. A Personal Team profile can predate installation, so adding seven days to the install date can give the wrong deadline.

```sh
/usr/bin/security cms -D -i "$release_iphone_app/embedded.mobileprovision" |
  /usr/bin/plutil -extract ExpirationDate raw -o - -
```

Check the signed app's `application-identifier` against the existing installation or its previous signed artifact. If either identifier differs or signing fails, resolve the signing issue before installing. Personal Team expiry is described in the [Apple developer account overview](https://developer.apple.com/help/account/basics/about-your-developer-account).

## Verify the replacement

Obtain the Maintainer's approval before the first C1 migration on the personal installations. Record a known favorite, recent history order, and a saved playback position on each device. Quit the Mac app and replace it at its existing install location. Install the signed iPhone build over the current one through Xcode's Devices and Simulators window. Keep the existing iPhone app installed throughout. Deleting it erases its library and saved state.

On each device, check the installed build, library, favorite, history, and resume position, then play a track. To verify the weekly routine, repeat the iPhone check after its current provisioning profile expires. After installing the replacement, record its commit, build number, and profile expiry together. Record the Mac, iPhone, and expired iPhone replacement results separately. See the [Maintainer's F7 verification waiver](handoffs/0005-foundation-decisions.md#f7-device-verification-waiver) for the initial release checks.
