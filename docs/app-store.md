# Mac App Store distribution

Magpie – Clipboard History is the macOS product for `com.goodfeels.magpie`. Use its [App Store Connect record](https://appstoreconnect.apple.com/apps/6849730368/distribution/macos/version/inflight) and the Good Feels Inc team. Keep GitHub and Sparkle releases on the [direct release runbook](../RELEASE.md).

## Archive and signing

With Xcode, XcodeGen and Python 3 installed, run the rehearsal with the intended marketing version and unused build number.

```sh
python3 scripts/prepare-app-store.py --version 1.0.23 --build-number 24
```

This example reproduces the initial submission. Build 24 has already been uploaded. Increment the build number before uploading another package. The script generates a local Store Info.plist without updater or analytics keys, locks GRDB and KeyboardShortcuts, creates MagpieStore.xcodeproj and checks an unsigned universal archive in `build/store`. The archive timeout is 15 minutes.

For distribution, open MagpieStore.xcodeproj in Xcode. Select the MagpieStore scheme and a generic Mac destination. Archive with the Good Feels team, then distribute through App Store Connect. Manual signing uses the Apple Distribution identity for the app, the Mac Installer Distribution identity for the installer and the Magpie Mac App Store profile. Match the profile to the distribution certificate on this Mac. Keep the version and build from the checked archive. Never install over the direct release in Applications.

**MAG-STORE-PACKAGE** checks a locally exported Store installer before upload. It verifies the installer, signed app, version, sandbox entitlements, embedded profile, architectures and privacy resources. It also rejects direct updater, analytics and recovery helper files. Each command has a 90-second bound. Temporary extraction is removed on exit. Receipts in `test-results/*-store` include package and script hashes and any failed check.

```sh
python3 scripts/test-store-package.py build/store/candidate-1.0.23/distribution/Magpie.pkg
```

## Store assets and review

**MAG-STORE-SCREENS** runs after the native regression suite with `--root-scratch .build/mcp-regression-root`. In a logged-in Mac session, run `python3 scripts/store-screenshots.py`. This compiles a temporary executable against the production SwiftUI history view and creates a unique home, database and pasteboard. It checks the 10 synthetic clips, six search matches and the pin editor, then writes three opaque 2560 × 1600 PNGs and a run log with source hashes in `build/store/screenshots/<UTC timestamp>`. Check the images visually. The fixture never starts monitoring, reads the user's clips or captures the desktop. A missing clipboard permission indicator blocks the run. Compilation and execution each have a 90-second timeout. The test app and home are removed on exit.

Use the [support page](https://good-feels.github.io/magpie/guide.html#help) and [Store privacy policy](https://good-feels.github.io/magpie/privacy.html). The Store app shows this policy in Settings → About. Review the privacy manifest, declarations, age rating and contact with each submission. Include steps for the menu bar, clipboard access, optional direct paste, manual title lookup and assistant controls. Use a separate test Mac for Store installation and upgrade checks. Preserve the installed direct copy for its Sparkle update.
