# MMI Studio — personal Mac and phone app

MMI Studio is the personal client for one private studio: a hosted service that serves only its owner's account and is not open to the public. The address `https://studio.example.com` is a placeholder for that private instance, so the site link below is illustrative rather than a public signup. This repository holds the Mac and iPhone clients and the local tutor host; the hosted studio service itself is private.

MMI Studio uses the existing **24-hour MMI tutor** in local Codex. The private hosted studio stores lessons, recordings, messages and progress for the same signed-in owner on Mac and phone. There is no MMI subscription and no OpenAI API-key fallback.

## Everyday use

1. Keep this Mac awake, online and signed into Codex. The personal tutor host starts at Mac login.
2. Open the installed MMI Studio Mac app, or the private studio website. Sign into the studio using the owner's account.
3. On iPhone, install the native app through the private TestFlight invitation sent to the owner's Apple account. No USB connection is needed. Version 2.0.1 (4) is **Ready to Test** in the **Personal Testing** group; see [TestFlight status and installation](docs/testflight.md). The same private website is also available in Safari. Saved account data syncs with the Mac.
4. In the studio's Settings, check that the Mac host says **ready** and enable AI tutoring. The 24-hour clock only starts when you explicitly press its start button.
5. Finish saving a recording before switching devices. Keep the recording screen open during an answer.

Site: https://studio.example.com

## How tutoring works

The Mac runs Codex app-server over local standard input/output using Codex's existing ChatGPT sign-in. It resumes tutor thread `00000000-0000-4000-8000-000000000001`. A private outbound HTTPS queue carries permitted requests from the studio to this Mac. No Codex network listener is opened and no ChatGPT token is copied to the phone or hosted backend.

Each request includes current permitted app state, lesson and selected personal source material. The original tutor conversation is retained. App turns do not read arbitrary project files, use external tools or write progress files. App state is authoritative; old Markdown progress logs can be stale. Feedback uses an ephemeral copy of the tutor so scoring contracts do not enter the main tutoring conversation. QA uses separate ephemeral copies and the local emulator.

The host checks included usage before each model turn. It pauses if included usage is unavailable, credits are present, or a reported usage window is at least 95% consumed. It never buys credits, redeems resets or calls a paid API fallback. This is conservative: if credits are added elsewhere, the host stops rather than risk using them. Existing ChatGPT plan limits still apply.

Recordings requested for transcription are downloaded privately to the Mac and transcribed with local Whisper (`small.en`). Temporary audio copies are deleted after transcription. The local model is installed once; runtime transcription is offline. Machine transcripts still need comparison with the recording.

## Host maintenance

Runtime and private configuration: `~/Library/Application Support/MMI Studio/host/` (directory 0700, configuration/results 0600). The config contains a Site service credential and a separate scoped host credential. Never commit or paste it into chat.

- LaunchAgent: `~/Library/LaunchAgents/com.example.mmistudio.tutor.plist`
- Status: `host/status.json`; diagnostic events: `host/host.log`.
- Reinstall updated runtime: `node Host/install-service.mjs`.
- Stop: `launchctl bootout gui/$(id -u)/com.example.mmistudio.tutor`.
- Start again: `launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.example.mmistudio.tutor.plist`.

Do not run a second host process or use the original tutor concurrently for a separate lesson. The host is private personal software, not a multiuser or public AI service. Codex app-server interfaces can change with Codex updates; rerun verification after an update.

## Builds and verification

`scripts/build-mac.sh` creates a development-signed Mac application without requiring full Xcode setup. It is not an App Store/notarized distribution build. `project.yml` contains both Apple targets. See `docs/verification-2026-10-15.md` for actual test coverage and device limitations.

Version 2.0.1 also permits the empty child frame used during sign-in and makes **Reload studio** return to the private studio when an authentication page is open. The native app's ordinary studio sign-in has its own cookies; being signed into a browser does not sign into this window automatically.

If sign-in leaves ChatGPT's homepage inside the MMI Studio window, choose **More (•••) → Reload studio → Continue with ChatGPT**, then select your existing account. This recovery was verified on October 16; the native lesson homepage, shared tutor history and camera recording/playback then worked.

The older direct Sign in with ChatGPT implementation remains in Git history. The current UI uses only the local Codex host; the former hosted API route and direct native coaching route are disabled.
