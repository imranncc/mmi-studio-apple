# Verification — personal Codex connection

Date: 2026-10-15 (Toronto). Production learner clock and attempts are checked separately from local QA. No school score or admission prediction is implied.

## Verified

- Existing Codex ChatGPT sign-in and original tutor thread identity were read through the installed app-server protocol.
- Real model inference succeeded in an ephemeral copy of the original tutor using included usage. No API key was used.
- A real tutor message sent through the local app UI completed through the private queue and saved in the shared message store.
- Synthetic spoken audio completed the recording → queue → offline Mac transcription → transcript → isolated content reviewer → validated saved feedback path.
- The reviewer correctly identified an off-topic synthetic response, quoted exact transcript evidence and did not assess vocal delivery.
- Explicit personal-source selection reached the tutor with its source ID. A request to expose the unseen exit question was refused.
- The full local API journey completed 31 required recordings, all 18 drills (including eight saved speaking drills), all lesson stages, breaks, exit integrity, one authorized reserve, self-rating provenance and export. Nonmandatory breaks were explicitly shortened in QA; only the local mandatory-break timestamp was advanced. This is not a literal 24-hour endurance test.
- Repeated speaking-drill recordings retain separate attempts.
- API smoke checks cover authentication, foreign-origin rejection, range playback, duplicate recording uploads, cross-window recording ownership and absolute timer persistence.
- Queue fault checks cover host/browser auth separation, request ID reuse, competing requests, one-time claims, incorrect leases, duplicate completion, consent revocation, stale state, expiration, offline host and disabled legacy native route.
- 17 flow/content/simulator unit checks and 3 included-usage policy checks passed.
- TypeScript checking, production web build, Swift debug/release build and development signing passed.
- Phone and desktop DOM widths were checked for horizontal overflow; tutor UI was inspected at both viewport sizes.

Evidence is retained in the website's ignored `outputs/` directory; synthetic records exist only in the local emulator. Do not import QA scores into learner progress.

## Published installation checks

- Private Site deployment `appgdep_00000000000000000000000000000000` succeeded at commit `aa5856e3306c29daf825912621641d500ffdaef3`, environment revision 2. The only new runtime bindings are the scoped host-secret digest and owner email; the API-key bindings were removed.
- The personal LaunchAgent was installed and restarted successfully. Its heartbeat reached the live private Site as **ready**. A full OS reboot was not performed.
- A connection-only message sent through the published UI completed through this unattended host and the actual original tutor. It saved and appeared in the UI. A screenshot is retained as `MMI Studio/outputs/live-codex-tutor-connected.png`.
- AI consent was enabled as part of the authorized connection. The production MCP read afterward confirmed `startedAt: null`, zero attempts and the welcome stage. The connection-check message is not a learner exercise.
- MMI Studio 2.0 was development-signed, installed by replacing the bundle atomically, and launched. The old native OAuth/API implementation was removed. An observed blocked Sentinel authentication frame was allowed; sign-in then advanced to the normal OpenAI password screen. The user's password has not been entered or read.
- The original tutor received the connection/state-authority update. Local QA did not contaminate its conversation; only the legitimate connection update and live connection check were added.

## Remaining device-specific verification

- Chrome and the installed native Mac app both passed physical camera/microphone capture and playback in the published Test room (details below). The Codex in-app browser still awaited its separate permission prompt. Human assessment of voice clarity and physical iPhone capture remain unverified.
- Native Mac authenticated content, the ready host indicator and synced tutor history were verified on October 16. The sign-in recovery steps and remaining reload uncertainty are recorded below.
- Xcode setup is now complete. Native iOS simulator and signed device builds pass, and the app launches on iOS 17.2 and 26.5 simulators. Version 2.0.1 (4) is now available through private TestFlight with the owner invited; see `testflight.md`. Physical iPhone installation, owner sign-in and hardware testing remain pending. USB is no longer required for installation.
- Offline recordings must finish uploading before switching devices. The Mac must stay awake and online for tutoring/transcription. A sleeping Mac is shown as offline; lessons and already saved work remain available through the hosted studio.
- No finite test suite establishes 100% reliability. External sign-in, network outages, browser permissions and future Codex changes remain practical dependencies.

## Follow-up device pass — 2026-10-15 evening

- `xcodebuild -checkFirstLaunchStatus` returned success after the user completed setup.
- Found a native reload error: an authentication child frame navigating to `about:blank` was rejected. Version 2.0.1 allows only that exact blank child-frame navigation. Main-frame native bridge access remains limited to the exact private studio origin. Reload now returns authentication pages to the studio's normal sign-in flow.
- Mac release build, development signature verification, atomic replacement and launch passed. The previous installed bundle was retained in the build cache.
- Xcode iPhone simulator Debug build and iPhone device Release build passed. The signed device app passed `codesign --verify --deep --strict`. An existing team development profile was used; no new subscription was purchased.
- The native app installed and launched on iPhone 17 Pro / iOS 26.5 and iPhone SE / iOS 17.2 simulators. The private studio sign-in landing page rendered at both sizes. The newer simulator navigated onward to authentication. The native tutor connection sheet opened on the smaller device. These are launch/navigation checks, not authenticated phone-course or camera tests.
- Added all four iPad orientations to resolve the device build's orientation warning. The device Release build passed again afterward.
- Signed local iPhone package: `build/MMI Studio-2.0.1.ipa`. This is a development package for the provisioned device, not a TestFlight or App Store release.
- Screenshot evidence is retained outside Git in `MMI Studio/outputs/native-iphone-launch.png` and `device-permission-live.png`.

### Physical recording check in Chrome

- Used the same private studio owner through its normal browser sign-in; no cookies or tokens were copied into the native app.
- Approved the live studio's camera/microphone prompt for this visit, using the requested hardware access. The prompt identified the built-in MacBook Pro camera and microphone. A live microphone level appeared, and the ten-second recording control became available.
- Recorded a device-only check while playing a short local spoken test phrase. The browser produced a 9.991866-second recording at 640×360. The clip played, advanced to its end, had `readyState: 4` and reported no media error. This used physical capture, not synthetic browser devices.
- The user-only “I replayed this clip ... hear my voice clearly” confirmation was deliberately left unchecked. A changing input level and successful playback do not establish subjective speech clarity.
- Browser blob export was unavailable through the download helper. A normal Save Video As dialog also left Save disabled, so the save was cancelled. No camera recording was uploaded, retained as a QA file or sent to the tutor. This device-only export attempt is not verification of the native app's file-save dialog.
- No station, lesson, clock or learner attempt was started by this check.
- Independently signed-in Chrome and Codex browser sessions both displayed the same saved tutor connection exchange. The final production progress read confirmed `startedAt: null` and zero attempts.

## Native Mac authenticated pass — 2026-10-16

- On inspection after the user reported completing sign-in, the native window contained ChatGPT's homepage, not the MMI lesson homepage. A banner reported a blocked `cdn.platform.openai.com` destination. This observation does not establish why the flow landed there; no authentication host permissions were broadened.
- Used the existing **More → Reload studio** control to return to the private studio, then **Continue with ChatGPT** and the owner's existing account chooser. The MMI lesson homepage loaded without asking for a password again. Its native WebView URL was the expected private studio origin.
- Settings showed **AI connection available** and **Mac host: ready**. The previously saved connection-check exchange appeared in **My tutor**, establishing shared message history with the earlier browser sessions.
- Approved the requested native studio camera/microphone prompt. Physical camera preview and a changing microphone level appeared. A temporary ten-second check recorded while a short local spoken test phrase played. Native video controls progressed from zero to ten seconds and returned from Pause to Play at the end.
- Left the subjective voice-clarity checkbox unchecked. No clip was uploaded, exported or sent to the tutor; leaving the device-check view discarded it. No station, lesson or learner attempt was started.
- A subsequent reload-control test was interrupted by user activity. The next observation still showed the authenticated homepage; this is not a completed fresh-launch or reload-persistence test.
- Saved a homepage screenshot without camera imagery at `MMI Studio/outputs/native-mac-home-2026-10-16.png`.
- A separate read-only device check still found no physical iPhone. The v2.0.1 build 3 iPhone app passed strict signature verification, and the IPA passed archive integrity verification. Installation and hardware testing require the unlocked phone connected and trusted first.
