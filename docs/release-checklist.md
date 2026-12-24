# Release checklist: Other Suns for iOS

Other Suns ships to TestFlight from this Mac with the same recipes as The Daily Blank.

## Before the first upload

- [ ] All agreements are signed at https://appstoreconnect.apple.com/agreements. Uploads and the App Store Connect API stop while one is pending.
- [ ] Register the explicit App ID `com.jordotech.othersuns` for team `WJQ29B32ZT` at https://developer.apple.com/account/resources/identifiers. It needs no capabilities. The local archive signs with the team's wildcard development profile, so nothing has registered it yet.
- [ ] Create the app record at https://appstoreconnect.apple.com/apps: iOS, name **Other Suns**, bundle ID `com.jordotech.othersuns`, any SKU.
- [ ] Copy `.env.example` to `.env` and fill in `APP_STORE_CONNECT_API_KEY` and `ISSUER_ID`. The team key that The Daily Blank uses works here too. Its `AuthKey_<key id>.p8` goes in `~/.appstoreconnect/private_keys/`. Never commit either file: this repository is public.
- [ ] Add internal testers to a TestFlight internal group and turn on automatic distribution, so each processed build reaches them.

## Already set

- Bundle ID `com.jordotech.othersuns`, display name **Other Suns**, automatic signing with team `WJQ29B32ZT`, in `project.yml`.
- `MARKETING_VERSION` 0.1.0 and the build-number floor `CURRENT_PROJECT_VERSION` 1, at the top of `project.yml`, where `just release` rewrites them.
- A 1024×1024 opaque app icon. It is a **placeholder** that `tools/make-icon.py` draws; replace it before the App Store.
- `ITSAppUsesNonExemptEncryption` is NO. The app's only network calls are Sentry's reports, over HTTPS, which is exempt.
- `OtherSuns/PrivacyInfo.xcprivacy` declares UserDefaults, which reads launch arguments, and what Sentry collects: crash, performance and diagnostic data.
- iPhone runs in portrait and landscape, iPad in all four orientations.

## Check before an upload

```sh
just generate
just test             # OrreryKit, then the UI tests on the iPhone 17e simulator
just build-release
just archive 1        # a signed Release archive in build/OtherSuns.xcarchive
python3 scripts/test-testflight-release.py
python3 scripts/test-local-testflight.py
```

## Upload

- `just testflight` uploads a clean branch that is pushed to origin. It keeps the configured version. On a branch other than main it records nothing.
- `just release` uploads clean main. A new `feat:` commit since the last recorded upload bumps the minor version; `fix:` or `perf:` bumps the patch. The build number is one above the highest that App Store Connect has for that version, and at least the floor plus one.
- After Apple accepts an upload from main, the recipe commits `chore: record TestFlight build N` with a `TestFlight-Source` trailer to `project.yml` and pushes it to main. Main is not protected, so the push needs no pull request. If recording fails, reconcile the version and build before you ship again: the upload already happened.
- The recipe then waits for Apple to process the build and writes the **What to Test** notes from `feat:`, `fix:` and `perf:` commit subjects. Name commits for testers, and use `chore:` or `docs:` for anything they cannot see.
- `just release-external` runs `just release`, then sends that exact build to the external TestFlight group. That group is `anyone` in App Store Connect, the one with the public link. Apple may hold the build for Beta App Review before testers get it.
- `just promote` sends the latest recorded build on main without uploading again; `just promote VERSION BUILD` picks another upload. Add `check` to either to see Apple's status without changing anything.
- To run the steps one at a time: `just archive BUILD VERSION`, `just export`, `just upload-testflight`.

With no recorded upload yet, the planner reads the last ten commits. Today those include `feat:` commits, so the first `just release` would ship 0.2.0 (2). To ship 0.1.0 (2) and record it, run `just testflight` on main instead.

## Before App Review, not TestFlight

- A real app icon, a privacy policy URL, the App Privacy answers (crash, performance and other diagnostic data, not linked to the user, for app functionality: Sentry), the age rating, a category, and screenshots for iPhone and iPad.
