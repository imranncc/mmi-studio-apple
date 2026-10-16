# Personal TestFlight distribution

The iPhone build uses TestFlight internal testing for the existing App Store Connect owner. A USB connection and device registration are not required for this installation route.

## Identity and access

- App Store Connect app ID: `6823527021`
- App name: MMI Studio
- Bundle ID: `com.example.mmistudio`
- Team: `DUMMYTEAM1`
- Prepared release: 2.0.1 (4), iOS 17+, iPhone and iPad
- Distribution: TestFlight Internal Only; no public App Store release or external tester group

The app still loads the existing private studio. Sign in with the same studio owner account to see saved lessons, messages, recordings and progress. Keep the Mac awake and online for Codex tutoring and local transcription. The iPhone does not receive Codex credentials or an API key.

## Install when the invitation is available

1. Install Apple's **TestFlight** app from the iPhone App Store.
2. Open the MMI Studio TestFlight invitation on the iPhone and accept it.
3. Tap **Install**, then open MMI Studio and sign into the private studio.
4. In Settings, confirm the Mac host is **ready**. Use the Test room's device check before starting the 24-hour study clock.

TestFlight builds expire after 90 days. A new build must be uploaded before expiry for continued beta use. The hosted learner data is separate from the app binary.

## Repeat an upload

Increment `CURRENT_PROJECT_VERSION` in `project.yml`, then run `xcodegen generate`. Create a Release archive for the `MMI Studio iOS` scheme with destination `generic/platform=iOS`. Export the archive using `Resources/TestFlight-ExportOptions.plist` and Xcode's existing signed-in developer account. This export configuration uploads to Apple and marks the build internal-only. It does not add testers or create a public listing.

The native app uses system WebKit HTTPS/authentication and links no external crypto library. `ITSAppUsesNonExemptEncryption` is false for this implementation; reassess if the app's encryption or dependencies change.

## October 16 verification

- Release archive succeeded and passed strict signature verification.
- Archive metadata matches 2.0.1 (4), the expected bundle ID, iOS 17 minimum, and iPhone/iPad device families.
- Xcode created the App Store Connect app record. Its first immediate lookup failed while the record propagated; the subsequent upload located it successfully.
- Xcode confirmed **Upload succeeded** / **EXPORT SUCCEEDED** for 2.0.1 (4) at 03:56 Toronto time on October 16. Apple reported that the uploaded package was processing. This confirms upload acceptance, not completed processing or tester availability.
- Tester group setup is pending App Store Connect browser sign-in. Safari is open at the owner's Apple password screen. No invitation has been sent yet; physical iPhone installation remains unverified.

## Apple references

- [Add internal testers](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers)
- [Upload builds](https://developer.apple.com/help/app-store-connect/manage-builds/upload-builds/)
- [Encryption export declaration](https://developer.apple.com/documentation/bundleresources/information-property-list/itsappusesnonexemptencryption)
