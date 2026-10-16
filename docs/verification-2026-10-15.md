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

- Actual camera/microphone capture in the Codex in-app browser reached a permission prompt that computer-use tools cannot operate. The temporary preview was closed afterward; physical capture still needs a check in the signed-in live app. Synthetic upload/transcription tests do not establish physical microphone or camera behavior.
- The installed Mac window still needs the user to finish its ordinary private-studio sign-in. The published web app is signed in and verified.
- Native iOS build/install and physical iPhone testing are blocked by unfinished Xcode setup requiring the user's administrator authentication. A responsive web/Home Screen app is available separately.
- Offline recordings must finish uploading before switching devices. The Mac must stay awake and online for tutoring/transcription. A sleeping Mac is shown as offline; lessons and already saved work remain available through the hosted studio.
- No finite test suite establishes 100% reliability. External sign-in, network outages, browser permissions and future Codex changes remain practical dependencies.
