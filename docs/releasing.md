# Releasing to your Mac and iPhone

Use a clean checkout of the current `main` commit. Until the app can import music at runtime, keep the local audio files in `AnimenzPlayer/Music/` and include that folder in each replacement build. Run the [verification commands](../CONTRIBUTING.md#running-tests) before building a release.

## Build and identify a release

Use full Xcode and keep the existing bundle identifier and signing identity. For iPhone, use the same Personal Team as the current installation. The following commands use the first-parent commit count as the build number. Keep the resulting build number and full commit hash together for future lookup.

```sh
git status --short
release_commit=$(git rev-parse --verify HEAD)
release_build=$(git rev-list --first-parent --count "$release_commit")
release_output=$(mktemp -d)
printf 'Commit %s\nBuild %s\nBuild output %s\n' "$release_commit" "$release_build" "$release_output"

xcodebuild -project AnimenzPlayer.xcodeproj -scheme AnimenzPlayer \
  -configuration Release -destination 'platform=macOS' \
  -derivedDataPath "$release_output/Mac" CURRENT_PROJECT_VERSION="$release_build" build

xcodebuild -project AnimenzPlayer.xcodeproj -scheme AnimenzPlayer \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath "$release_output/iPhone" CURRENT_PROJECT_VERSION="$release_build" build
```

The Mac bundle is in `$release_output/Mac/Build/Products/Release/`. The iPhone bundle is in `$release_output/iPhone/Build/Products/Release-iphoneos/`. Inspect `CFBundleIdentifier`, `CFBundleShortVersionString`, and `CFBundleVersion` in `Contents/Info.plist` on Mac and `Info.plist` on iPhone. Check that the bundle still contains your audio before replacing an installation.

## Check the iPhone expiration date

Read the exact profile date from the signed iPhone app and keep it with the release record. A Personal Team profile can predate installation, so adding seven days to the install date can give the wrong deadline.

```sh
release_iphone_app="$release_output/iPhone/Build/Products/Release-iphoneos/AnimenzPlayer.app"
/usr/bin/security cms -D -i "$release_iphone_app/embedded.mobileprovision" |
  /usr/bin/plutil -extract ExpirationDate raw -o - -
```

Check the signed app's `application-identifier` against the existing installation or its previous signed artifact. If either identifier differs or signing fails, resolve the signing issue before installing. Personal Team expiry is described in the [Apple developer account overview](https://developer.apple.com/help/account/basics/about-your-developer-account).

## Verify the replacement

Wait for F5's preservation checks before the first upgrade of the Maintainer's installation. Record a known favorite, recent history order, and a saved playback position on each device. Quit the Mac app and replace it at its existing install location. Install the signed iPhone build over the current one through Xcode's Devices and Simulators window. Keep the existing iPhone app installed throughout. Deleting it erases its library and saved state.

On each device, check the installed build, library, favorite, history, and resume position, then play a track. To verify the weekly routine, repeat the iPhone check after its current provisioning profile expires. Keep the new release's actual expiry date. The Maintainer confirms the first successful replacement on both devices.
