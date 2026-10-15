# Native connection architecture

## Existing course and sync

The native window hosts the existing private website. It uses the same identity, D1 records and private R2 recordings. The native app does not copy or reinterpret the course, inferred rubric, personal evidence bank or protected exit questions. Server-side session revisions and recording ownership continue to resolve competing windows/devices. The native wrapper is deliberately small so lesson improvements arrive on both platforms together.

## Native AI request

1. The web UI detects `window.mmiNative`. In that mode `/api/coach` requests are routed to a native workflow, with no fallback to the billed web API.
2. `/api/native-coach` prepares a short-lived job after checking identity, consent, current state and protected-attempt gates. It records the user, session revision, permitted request and original transcript when applicable.
3. Swift receives the permitted instructions/input through a main-frame, exact-origin WKWebView bridge. It calls OpenAI's public Responses endpoint directly using the selected local ChatGPT account. Only a complete stream produces an answer.
4. The client submits the text to complete the prepared job. The server rechecks its authorization, revision and expiration. The job claim and saved result are transactional. Replays cannot duplicate a chat; competing transcript/feedback jobs cannot both overwrite an attempt.
5. The resulting transcript, tutor exchange or provisional feedback syncs through normal private storage. The backend never receives the native access or refresh token.

## Sign-in and account storage

The implementation follows the current Sign in with ChatGPT token-sharing documentation: fresh state/nonce/PKCE, a stable per-installation host ID, an issued client ID, and an HTTP `127.0.0.1:<port>/auth/callback` listener. ID-token signatures and issuer/audience/nonce/subject/expiry are verified with OpenAI's JWKS. Redirects are refused on credential-bearing API requests.

Accounts retain separate issued-client/subject identities. Refresh is serialized, rotating tokens are saved in Keychain, and sign-out attempts remote refresh-token revocation before clearing local credentials. Tokens are device-only Keychain items and do not sync through iCloud or the website.

The app fetches eligible model names from `/v1/models`; it does not hard-code a model for subscription use. Responses use `store: false` and streaming. Plan limits produce an explicit message, never an automatic API fallback.

## Recording and transcription

The existing web recorder captures and uploads the learner's answer to the private studio. For native transcription, Swift downloads only an authorized recording with the matching studio cookies, converts it locally, and requests Apple's on-device speech recognizer in short segments. Temporary audio files are removed afterwards. Devices without the required on-device recognizer, or recordings in an unsupported local codec, get a clear failure and can use manual transcript review.

This is separate from the website's API-based transcription. An AI text review sees the transcript and cannot assess voice, gaze or delivery; listener review stays separate.

## Platform limits requiring device verification

The desktop flow uses the system browser. The iPhone implementation uses ASWebAuthenticationSession around the loopback listener, without inventing a custom callback URI. OpenAI's documented local flow does not itself establish that this works across every iOS version. Successful physical-device sign-in, recording, speech-model availability and cross-device playback must be verified before claiming a complete iPhone release.

OpenAI's preview eligibility for local clients must not be generalized into permission for a paid or remotely hosted token-sharing service. This implementation keeps inference and OAuth credentials on the device. The website's conventional API route is unchanged.

## Primary references checked 2026-10-15

- [OpenAI: open-source and locally hosted token sharing](https://developers.openai.com/siwc/token-sharing-open-source)
- [OpenAI: sign-in](https://developers.openai.com/siwc/sign-in)
- [OpenAI: profiles and sessions](https://developers.openai.com/siwc/profiles-and-sessions)
- [OpenAI: models and inference](https://developers.openai.com/siwc/models-and-inference)
- [OpenAI: preview limitations](https://developers.openai.com/siwc/preview-limitations)
- [Apple: WKWebView](https://developer.apple.com/documentation/webkit/wkwebview)
- [Apple: ASWebAuthenticationSession](https://developer.apple.com/documentation/authenticationservices/aswebauthenticationsession)
- [Apple: Speech](https://developer.apple.com/documentation/speech)
