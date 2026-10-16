# Personal Codex architecture — version 2

The Swift Mac/iOS containers and the installable web app share the private Sites UI and the same account-owned D1/R2 data. Apple containers add normal native window, download and media-permission handling. They do not contain AI credentials or a separate AI conversation.

```
Phone / Mac UI → private authenticated Site → scoped job queue
                                               ↑ outbound HTTPS
Mac login service → local Codex app-server → existing MMI tutor
                 → offline Whisper → requested transcript
```

The host runs as a user LaunchAgent, from Application Support. Starting its subprocess directly in Desktop caused unattended initialization to stall, so its process directory is neutral while the resumed tutor retains the OMSAS project context. No public port, inbound tunnel, subscription service, or hosted ChatGPT credential is introduced.

Codex keeps its existing ChatGPT authentication. The host checks authoritative included-usage permission before each model turn and refuses paid-credit availability, explicit spending/rate-limit stops, and usage windows at 95% or more. Unknown availability fails closed. No API fallback, credit purchase or reset redemption exists.

The site constructs permitted context and enforces curriculum gates before queuing. The host resumes the actual tutor for teaching; feedback runs in an ephemeral fork. External plugins and MCP servers are disabled for these app turns, model instructions prohibit tool/file access, and the process sandbox is read-only with no network tool access. The model's own connection to OpenAI is handled by Codex. These controls do not mean a model is an infallible grader: content feedback remains provisional and exact-quote validation does not establish the correctness of every judgment.

Only the owner may enqueue a coaching operation. The Mac uses both the private Site service credential and a separate scoped secret. The server stores only the latter's SHA-256 digest. Browser origins are rejected on the host endpoint. OAuth tokens and these credentials never enter the web client. The site audience remains owner-private.

One active job per learner, unguessable job/lease IDs, request fingerprints, state-revision guards and transactional completion prevent duplicate app writes. Jobs expire after 15 minutes. A completed result is retained locally until delivery succeeds; retrying delivery does not repeat inference. An interrupted model call fails rather than automatically replaying. Protected stages suppress messages, transcripts, contracts and pending responses.

Whisper small.en is installed locally with pinned compatible dependencies. Audio is decoded locally (WAV, WebM/Opus and M4A/AAC checked), and temporary downloaded copies are removed. The original recording stays in private R2. Only the transcript is sent for content feedback; vocal delivery still needs a listener.

WKWebView permits the studio and the observed OpenAI authentication hosts, including the Sentinel frame required by normal sign-in. Native bridge operations require the exact studio origin and main frame. Authentication frames receive no tutoring or file capabilities. Unrecognized destinations are blocked with a visible explanation.

The native iOS target is generated but remains unbuilt while Xcode setup is blocked. The same web UI is installable through Safari on iPhone. A physical phone test is required before claiming native installation or hardware capture passed.
