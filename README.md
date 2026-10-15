# MMI Studio for iPhone and Mac

A SwiftUI app that keeps MMI Studio's existing lessons, exercises, personal library, recording interface and protected test. A WKWebView displays the private studio, while native Swift handles the ChatGPT-plan connection and on-device transcription.

**Private studio:** https://studio.example.com

## Use the app

1. Open **MMI Studio** and sign into the private studio with its owner account. This retrieves the same progress and recordings as the website.
2. Open **ChatGPT → Connection**. If macOS asks for access to this app's saved connection, complete the system prompt yourself. Never share the password with a tutor or agent.
3. Choose **Continue with ChatGPT**, choose the account with your subscription, and review OpenAI's consent screen. The app discovers the models permitted for that account.
4. Enable AI tutoring in the studio's Settings when ready. The native app uses the ChatGPT plan; it does not fall back to an API key. Plan allowances and any separately authorized credits are controlled in ChatGPT's usage settings.
5. Practice normally. Saved progress, recordings and feedback sync through the same private backend. Recording and live transcription require device permission. Transcription is on-device only and fails clearly when the language/model or audio format is unavailable.

The studio login and the native tutor connection are separate. Sign into the same studio account on each device; connect the ChatGPT tutor separately on each device. An internet connection is required. This is not an offline course cache.

## Build

Open `MMI Studio.xcodeproj`. Select **MMI Studio iOS** or **MMI Studio Mac**. The project is configured for the owner's existing Apple development team; choose another team if building under another account. iPhone installation requires Xcode setup, a provisioning profile and a selected device. No App Store or TestFlight release has been made.

`project.yml` is the XcodeGen source. Regenerate the checked-in project with `xcodegen generate` after changing it.

For a local Mac development build using the installed command-line tools:

```sh
swift run MMICoreChecks
zsh scripts/build-mac.sh
```

The script signs with the owner's existing Apple Development identity and outputs `~/Library/Caches/MMIStudioBuild/MMI Studio.app`. `MMI_SIGN_IDENTITY` can select a different available development identity. This local build is not a notarized distribution build. The Xcode Mac target has an App Sandbox entitlement set; the command-line development packaging script does not enable App Sandbox and is tested separately.

## Implementation boundaries

- No personal ABS/essay documents, exit-test content or API keys are bundled in this repository.
- The website sends only permitted current context through the native bridge. The server authorizes each operation and validates returned results before saving.
- OAuth tokens stay in device Keychain. No token is supplied to JavaScript, the hosted backend, logs or GitHub.
- The bridge accepts only main-frame messages from the exact private studio origin. Recording downloads are restricted to the authenticated studio's audio endpoint.
- The ordinary website's existing API connection remains separate and can incur API charges. Native mode has no API fallback.
- Native result provenance is client-reported, not cryptographic proof of an OpenAI response. Scores are provisional coaching, not a school's actual rubric. A text-only model never rates vocal delivery.
- Baseline and exit-test gates, learner consent and revision checks remain enforced on the server. A test preparation request does not expose future prompts.

See [verification and remaining setup](docs/verification.md) and [architecture](docs/architecture.md).
