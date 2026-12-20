# Mac App Store preparation

The direct release continues to use the Sparkle flow in [RELEASE.md](../RELEASE.md). The Store project has its own XcodeGen specification. Generate and verify it with Xcode, XcodeGen and Python 3 installed.

```sh
python3 scripts/prepare-app-store.py --version 1.0.23 --build-number 24
```

The command derives a local Info.plist without the direct updater or analytics keys, uses the locked GRDB and KeyboardShortcuts dependencies, and generates MagpieStore.xcodeproj. It builds an unsigned archive in `build/store` with a 15-minute timeout. It checks both Apple silicon and Intel slices, version, category, icon, privacy manifest, absence of update and analytics libraries and absence of a bundled login agent. It does not install, sign, upload or submit the app.

The Store configuration uses the app sandbox, outbound connections and read-only access to user-selected files. The Store handles updates. Login starts off and uses the main app registration with consent. The direct version keeps its separate recovery helper. See [App Review Guidelines 2.4.5](https://developer.apple.com/app-store/review/guidelines/#hardware-compatibility).

## Remaining distribution work

- Confirm the team, App Store Connect record, bundle ID, next available build number and distribution provisioning. The rehearsal uses the existing production bundle identifier. Use a dedicated test Mac for signed Store testing and never install over the production copy.
- Review the app and dependency privacy manifests against the [required reason API list](https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api). Confirm App Privacy answers for optional remote page-title requests and explicitly enabled assistant access. Supply a public privacy policy, support URL, screenshots, availability, age rating and export compliance answers.
- Create a distribution-signed archive, validate it in Organizer, and verify a clean install and upgrade with synthetic clips. Check sandbox entitlements, Accessibility opt-in and copy fallback, login consent, MCP off by default, clearing history, and absence of Sparkle. Confirm that neither old nor new user data is sent as part of testing.
- For review notes, describe the menu bar icon, clipboard access prompt, optional Accessibility access for Return to paste, and the manual Fetch Page Title command. Include the [guide](https://good-feels.github.io/magpie/guide.html). Submit only after release approval.
