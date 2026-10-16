# Historical verification — superseded transport

The checks below describe the earlier direct-auth prototype. The current personal Codex connection and remaining limits are documented in [verification-2026-10-15.md](verification-2026-10-15.md).

# Verification — 2026-10-15

## Completed

- Mac Swift debug/release compilation with the installed command-line tools.
- Signed local Mac application; signature checked with `codesign --verify --deep --strict`.
- Launched the Mac window and inspected the private-studio login and native Connection sheet. Startup now loads Keychain asynchronously so a system prompt does not freeze the window.
- Twelve compiled security/stream checks: trusted origin, recording URL restriction, PKCE and callback state, account client binding, declined consent, identity claims, unsigned identity rejection, valid RSA identity versus tampered signature, UTF-8 SSE framing, interrupted response rejection, usage-limit failure and completed response.
- Website TypeScript check and seventeen policy/flow tests.
- Local native API checks for consent, orientation-only context, protected baseline/exit targets, stale context, duplicate completion and simultaneous transcript/feedback results. These use synthetic text/audio and never contact an AI model.
- Existing local recording/flow checks cover private identity, cross-origin rejection, private audio storage/range playback, retry safety, protected review, personal-library gating, recording ownership, timing and return to the course after rehearsal.

## Still required before claiming end-to-end completion

- Finish Xcode's administrator authentication. Agree was clicked with the user's explicit permission, but macOS's protected authentication dialog requires the user.
- Build and run the iOS target with a simulator, then an actual iPhone; configure provisioning when a device is available.
- Finish native Keychain access and ChatGPT consent. No native subscription model response has been verified yet.
- Complete the studio login inside WKWebView and verify the authenticated course in the native window.
- Record and transcribe a real practice clip on Mac and iPhone; verify cross-device playback and progress.
- Exercise sandboxed Xcode distribution builds separately from the local command-line Mac build. No App Store/TestFlight upload or notarization has been performed.

Synthetic checks establish transport and gating behavior, not interview performance or a guaranteed admissions score. Native sign-in, iPhone operation and speech recognition remain unverified until the steps above succeed.
