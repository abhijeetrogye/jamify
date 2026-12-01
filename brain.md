# brain.md — Jamify Project Brain

**What this file is:** the living status of the project. It answers three questions at any moment: what is built, what is left, and what we decided and learned along the way. Update it at the end of every phase (and whenever a major decision or discovery happens), as required by the Definition of Done in `phases.md`.

**Last updated:** 2026-11-30
**Current phase:** Phases 0 to 9 code written (feature-complete for the MVP build). Testing is deferred to the end by owner request: device tests, the Phase S spikes (need physical phones), the edge-case catalog, and the full test pass are still to run. Owner-only setup is listed in section 11.
**Overall progress:** 0 of 11 phases signed off. All code for Phases 0 to 9 is written. Phase S (spikes) not run.

---

## 1. Project Snapshot

| Item | Value |
|---|---|
| Product | Jamify: real-time group chat with synchronized YouTube music |
| Platform | Flutter, Android first (iOS after an Apple Developer account exists) |
| Backend | Supabase (Auth, Postgres, Realtime, Edge Functions, pg_cron) |
| Push | Firebase Cloud Messaging only |
| Music | YouTube iframe player; sync of state, never audio streaming |
| Search | YouTube Data API through an Edge Function with a global cache (Brave dropped) |
| Cost target | Entirely free tiers |
| Room lifecycle | Rooms auto-delete after 24 hours of inactivity; optional disappearing messages |

---

## 2. Documents

| Document | Version / state | Purpose |
|---|---|---|
| `prd.md` | v2.4, complete draft | What we are building and why; requirements, edge cases, risks |
| `architecture.md` | Complete draft | How it is built: client layers, schema, RLS, functions, realtime, sync engine, free-tier budget |
| `logic.md` | Complete draft | Exact rules, constants, algorithms, worked scenarios, invariants |
| `phases.md` | Complete draft | Build order, tasks, exit criteria per phase |
| `brain.md` | This file | Live status and decisions |
| `common development problems and fixes.md` | Not created yet | Problems hit during development and their fixes |

**Rule:** if code and a document disagree, fix one of them the same day.

---

## 3. Phase Tracker

Legend: Not started · In progress · Done · Blocked

| Phase | Name | Status | Est. days | Started | Finished | Notes |
|---|---|---|---|---|---|---|
| S | Spikes (prototypes) | Not started | 3 | | | Decision gate on background audio |
| 0 | Foundation | In progress | 3 | 2026-11-28 | | Code and migrations done. Left: Android device test, CI run, keep-alive run (see section 4) |
| 1 | Auth and Rooms | Code done, live-tested once | 3 | 2026-11-28 | | Live test passed (create, join, lockout, visibility, leave). Two-device test pending |
| 2 | Chat | Code done, testing deferred | 5 | 2026-11-28 | | Local-first chat, outbox, catch-up, read marks |
| 3 | Player | Code done, testing deferred | 3 | 2026-11-28 | | Single player host and overlay (mini and full) |
| 4 | Sync | Code done, testing deferred | 5 | 2026-11-28 | | Version rule, drift seek, clock offset, takeover |
| 5 | Push Notifications | Code done, needs Firebase config | 3 | 2026-11-28 | | Push is off until Firebase defines and the FCM secret are set |
| 6 | Search and Queue | Code done, needs YouTube key | 4 | 2026-11-28 | | `search` Edge Function deployed; needs `YOUTUBE_API_KEY` secret |
| 7 | Lifecycle | Code done, testing deferred | 3 | 2026-11-28 | | TTL setting, cron cleanup, idle rooms |
| 8 | Hardening and Polish | Partly done | 5 | 2026-11-28 | | Min version gate, offline banner, advisor fixes. Crash reporting and account linking not done |
| 9 | Beta | Build config done | 2 | 2026-11-28 | | Release signing hook, R8, desugaring. Distribution is an owner step |

---

## 4. Implemented So Far

Update this list at the end of each phase using the format:
`Phase N: short list of what now works, and how it was verified`

**Phase 0 (in progress, 2026-11-28)**
- Works: Flutter app (Android and iOS scaffolds; Windows scaffold also present but cannot build until Developer Mode is on). Riverpod, go_router, supabase_flutter 2.18.3, drift and drift_dev (unused until Phase 2), connectivity_plus, http.
- Works: light and dark themes from `style.md` (palette, type scale, Inter variable font, `AppTokens` extension). `GlassSurface` widget with solid fallback.
- Works: `Env` build-time config (`--dart-define-from-file=config/local.json`, gitignored), `Result` type, `AppFailure` with kinds, error mapper, global error handlers, logger.
- Works: Supabase migrations applied to the `jamify` project. `profiles` table with owner-only RLS. `get_server_time()` RPC, which also serves Phase 4 clock sync. Security advisor is clean.
- Works: the Phase 0 connection-check screen was removed in Phase 1. `backend_check.dart` and `backendPingProvider` remain as a diagnostic.
- Verified: `flutter analyze` clean; `flutter test` 21 of 21 passing; `dart format` clean; RPC answers with the publishable key; anon read of `profiles` is refused (401).
- Not verified yet: the app running on a real Android phone (no Android cmdline-tools on this machine), the GitHub CI run, and the first keep-alive run.

**Phase 1 (in progress, 2026-11-28)**
- Works (database, migration `phase1_rooms`): `rooms`, `room_members`, `room_playback`, `join_attempts`; `private.is_member()` and `private.new_room_code()`; RLS on rooms, members, playback (members only), no client access to `join_attempts`; profiles co-member read policy; RPCs `create_room()`, `join_room(p_code)`, `leave_room(p_room)` (security definer, each checks `auth.uid()`, explicit grants).
- Works (client): anonymous sign-in on the entry screen; welcome screen with name validation (2 to 24, trimmed); rooms list; create room; join by code with messages for invalid, full, and locked-out; room screen with code; room settings with leave. Repositories are interfaces with Supabase implementations; screens are tested with fakes.
- Verified: SQL tests run as the `authenticated` and `anon` roles with real RLS (7 groups: create, join twice, visibility for members and non-members, lockout after 5 failures, fill to 8 and refuse the 9th, leave and delete-on-last-leave, anon refused). The test ran in one transaction and was rolled back.
- Verified: `flutter analyze` clean; `flutter test` 42 passing (Phase 0 unit tests plus new domain and widget flow tests; the Phase 0 home-screen test was removed with its screen); `dart format` clean.
- Security advisor: `join_attempts` INFO (intentional: no client policies). Three WARN for `create_room`, `join_room`, `leave_room` as SECURITY DEFINER callable by `authenticated`: accepted by design, since they write tables clients cannot write and each checks `auth.uid()`.
- Verified (second pass): `flutter build apk --debug` succeeds (Android toolchain fixed, see common problems); app runs in Chrome and shows the sign-in-not-available screen; anon calls to `create_room`, `join_room`, `leave_room`, `rooms`, and `join_attempts` through the REST API return 401 permission denied; `is_member` is not exposed (404).
- Verified live (2026-11-28, owner enabled Anonymous sign-in): three anonymous users signed in and set names; create_room, join, duplicate join (already_member), 5 wrong codes then lockout (too_many_attempts), visibility for member, non-member, and profile co-members, leave, and delete-on-last-leave all returned the expected results. Test users, profiles, and rooms were deleted afterwards (verified empty).
- Not verified yet: two-device app test (needs phones), true concurrent join race (the SQL test is sequential; the `for update` row lock is the protection), and the Android device run.

**Phase 2 (code done, 2026-11-28; testing deferred)**
- Works (migration `phase2_chat`): `messages` and `message_receipts`; 1000-char limit; 30 messages per minute per user (PT429); receipts on insert; `undelivered_messages`, `ack_messages`, `mark_read`, `mark_present`; the disappearing timer starts when all members have read; realtime publication for messages.
- Works (client): drift store (`LocalMessages`), `ChatService` (queue, apply remote, catch-up loop, ack and read flushes, expiry purge), `Outbox` (head-of-line per room, backoff with jitter, permanent failures shown with reason and retry, session refresh, connectivity kick), room chat UI with pending, failed, and system messages, offline banner.

**Phase 3 (code done, 2026-11-28; testing deferred)**
- Works: one app-wide `PlayerHost` owns the only YouTube controller. `PlayerOverlay` shows the video once, as a mini bar or full player, in the same tree position in both modes. Play, pause, seek on release, next, listening-along switch, stop listening, tap-to-join for autoplay blocks, skip for unavailable songs. Pasted link parsing for youtu.be, watch, shorts, embed, live, and start times; playlists refused with a message.

**Phase 4 (code done, 2026-11-28; testing deferred)**
- Works (migration `phase3_4_playback_listening`): `set_playback` compare-and-set on `version` (stale writes return the current row); `listening_sessions`, `set_listening`, `stop_listening`; `leave_room` clears the session.
- Works (client): one realtime channel per room (messages, playback, queue, presence), ref-counted by `RoomSessions` with a 30-second `mark_present` heartbeat in the foreground. Sync follows logic 7.4: skip versions at or below the last applied, skip own echo, load then recompute, seek over 1500 ms (playing) or 1000 ms (paused) with a 3-second cooldown, drift check every 3 seconds. Late join with nobody listening shows paused at the stored position with Play. Listening on another device takes over and stops here (MUS-19). Clock offset from `get_server_time` sampled every 5 minutes.

**Phase 5 (code done, 2026-11-28; needs Firebase config)**
- Works (migrations `phase5_push`, `phase5_mute`): `device_tokens`, `register_device_token`, `unregister_device_token`; `set_room_muted` (security definer, own row only); trigger on new user messages calls `send-push` through `pg_net` with a Vault secret.
- Works (Edge Function `send-push`, deployed, `verify_jwt` off, guarded by the `x-push-secret` header): recipients exclude the sender, muted members, and anyone present in the last 45 seconds; sends HTTP v1 FCM with a generic body when a timer is set; removes dead tokens.
- Works (client): `PushService` (Firebase init from `FIREBASE_*` defines, token registration, foreground notifications, tap opens the room). Off until the Firebase defines are present. Mute toggle in room settings.

**Phase 6 (code done, 2026-11-28; needs YouTube key)**
- Works (migration `phase6_search_queue`): `room_queue`, `enqueue_song`, `remove_queue_item`, `advance_queue` (compare-and-set on the current queue item, so five devices cause one advance); search cache and usage tables with no client grants.
- Works (Edge Function `search`, deployed, `verify_jwt` on): cache lookup (30 days), 20 uncached searches per user per UTC day, quota flag until 08:00 UTC, playable filter (embeddable, not live, 30 seconds to 240 minutes), pasted link lookup. Needs the `YOUTUBE_API_KEY` secret before it returns results.
- Works (client): search sheet with friendly messages for each error code, add to queue, play now (starts listening here if needed), queue sheet with play now and remove.

**Phase 7 (code done, 2026-11-28; testing deferred)**
- Works (migration `phase7_lifecycle`): `set_room_ttl` (1 hour, 24 hours, 7 days, or off; any member; posts a system notice into the chat), `app_config`, pg_cron jobs (purge messages every minute, delete idle rooms hourly except rooms someone is listening to, prune search cache and usage daily).
- Works (client): timer picker in room settings with the current value read from the room; expiry purge when the screen opens and when the earliest expiry passes.

**Phase 8 (partly done, 2026-11-28)**
- Works: minimum version gate for Android from `app_config` (fails open; update screen); offline banner on the room screen while the outbox waits.
- Works (migration `phase8_hardening`): covering indexes on foreign keys flagged by the advisor; primary key on `join_attempts`; one merged `profiles` SELECT policy with the same rules.
- Advisors after this migration: no ERROR. WARN for SECURITY DEFINER RPCs callable by `authenticated` (accepted by design, each checks `auth.uid()` and membership). WARN for anonymous-role policies (expected with anonymous sign-in; policies scope to room members). Leaked-password protection WARN matters only once email or password accounts exist.
- Not done: crash reporting (needs a provider chosen by the owner), optional account linking, client-side join and send throttles beyond the server limits, accessibility audit, 500-message scroll test, battery and data test.

**Phase 9 (build config done, 2026-11-28)**
- Works: release build uses `android/key.properties` (gitignored) when present, debug signing otherwise; R8 shrinking with keep rules; `minSdk` 23; core library desugaring; INTERNET and POST_NOTIFICATIONS permissions; app label "Jamify".
- Not done (owner): upload keystore, distribution to 10 to 20 testers, feedback link, monitoring, and the open questions in `prd.md` section 17.

---

## 5. What Is Left

Testing was deferred to the end by owner request. Everything below is still open, in order:

1. Owner setup: Edge Function secrets `YOUTUBE_API_KEY`, `FCM_SERVICE_ACCOUNT`, and `PUSH_WEBHOOK_SECRET` (must equal the Vault value of `push_webhook_secret`). Firebase project and Android app, then `FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_PROJECT_ID`, and `FIREBASE_SENDER_ID` in `config/local.json`. Windows Developer Mode for desktop runs.
2. Run the spikes (Phase S), starting with background audio on a real Android phone. Record findings in section 8.
3. Testing pass: analyze, unit and widget tests, SQL checks for phases 2 to 8, two-phone sync run (3 or more members, 30 minutes), edge-case catalog (P0 and P1), manual device checklist.
4. Crash reporting provider decision, then wire it through `AppLog`.
5. Decide on account linking (Phase 8 optional) for the beta.
6. Release: upload keystore and `android/key.properties`, build the AAB, distribute to testers.

---

## 6. Decision Gates

| Gate | Question | Decision | Date |
|---|---|---|---|
| After Phase S | Does the YouTube iframe player keep playing when the screen locks or the app is backgrounded? If not, accept the limitation, change the product positioning, or change the player approach | Accepted the limitation: the room keeps playing for others, and returning members resync (owner, 2026-11-28). The spike still records the observed behavior. | 2026-11-28 |
| After Phase 4 | Is sync within about 1.5 seconds on two real phones for a full song? | Pending | |
| Before Phase 9 | Are all P0 edge cases passing and free-tier usage within limits? | Pending | |

---

## 7. Decisions Made

| # | Decision | Reason | Source |
|---|---|---|---|
| 1 | Flutter, stable and non-deprecated packages only | Stability | Project brief |
| 2 | Supabase for the database and realtime (instead of Firebase) | Postgres, SQL-based security rules, scheduled jobs, free plan | Discussion |
| 3 | FCM for push notifications | Free, standard | Discussion |
| 4 | YouTube iframe player; sync state, not audio | Allowed by the platform and far cheaper than streaming audio | `architecture.md` |
| 5 | Drop the Brave Search API; use a global cache plus the YouTube API | Brave has no free tier now; cache cuts calls | Discussion |
| 6 | Whole project on free tiers | Cost target | Discussion |
| 7 | Rooms auto-delete after 24 hours of inactivity | Privacy and keeps the free database small | Discussion |
| 8 | Optional disappearing messages (off, 1 h, 24 h, 7 d) | Privacy | Discussion |
| 9 | Offline outbox with client-generated message IDs | No lost messages, no duplicates | `logic.md` |
| 10 | Playback writes use compare-and-set `version` | Prevents stale writes and double song advances | `architecture.md` |
| 11 | One listening room per device; chatting does not change what you hear | One audio output | `prd.md` |
| 12 | Anonymous sign-in first, account linking later | Fastest onboarding | `prd.md` |
| 13 | Search runs through an Edge Function with a per-user daily cap | Keeps the API key secret and protects shared quota | `architecture.md` |
| 14 | Android first | iOS push and distribution need a paid Apple account | `phases.md` |
| 15 | No media uploads in the MVP | Free storage is small; keeps scope simple | `prd.md` |
| 16 | The app is named Jamify (working name was SyncTalk) | Owner's choice | Discussion |
| 17 | Start Phase 0 before Phase S finishes | Phase 0 does not depend on spike results; the spikes need physical phones. Phase S still gates Phase 3 and later. | Session 2026-11-28 (needs owner confirmation) |
| 18 | Stay on `supabase_flutter` 2.18.3 (stable) for now | v3 changelog says stable 3.0.0 on 2026-11-11, but pub.dev has only 3.0.0-dev prereleases. Revisit when 3.0.0 is published (`anonKey` becomes `publishableKey`). | Supabase changelog, pub.dev |
| 19 | Drop `drift_flutter` | Its 0.3.1 release pulls `sqlite3_flutter_libs` and `sqlcipher_flutter_libs`, both marked EOL on pub.dev. Phase 2 uses `drift` with `NativeDatabase` directly. | `flutter pub deps` |
| 20 | Grant table access explicitly in migrations | Supabase no longer exposes new `public` tables to the Data API automatically (changelog 2026-04-28). | Supabase changelog |
| 29 | Disappearing timer starts when all members have read the message | Owner's answer; needs per-member read state | 2026-11-28 owner answer |
| 30 | No history for new members; history lost on reinstall (no backup in MVP) | Owner's answer | 2026-11-28 owner answer |
| 31 | No room owner in MVP; member removal deferred; ownership transfer dropped | Owner's answer | 2026-11-28 owner answer |
| 22 | Any member can control playback; no host-only mode in MVP | Owner's answer | 2026-11-28 owner answer |
| 23 | Background audio loss accepted, not a launch blocker | Room keeps playing for others; returning members resync | 2026-11-28 owner answer |
| 24 | 6-digit room codes for MVP | Rate limiting covers guessing | 2026-11-28 owner answer |
| 25 | Drift for local database | Already in Phase 0 packages | 2026-11-28 owner answer |
| 26 | Any member can change the disappearing-message setting | Owner's answer | 2026-11-28 owner answer |
| 27 | Chat is WhatsApp-style local-first | Messages live on device; server relays until delivered. Sub-rules decided (section 9, item 10) and applied to the docs on 2026-11-28 | 2026-11-28 owner answer |
| 28 | Keep 20 uncached searches per user per day | Owner's answer; cost noted in section 9 | 2026-11-28 owner answer |
| 21 | Pull `get_server_time()` into Phase 0 | Used for the connection check now and by ClockSyncService later. | `architecture.md` 6.3 |

---

## 8. Spike Findings (fill during Phase S)

| Spike | Result | Impact on design |
|---|---|---|
| Background audio (screen lock, app backgrounded) | _Not run_ | |
| Sync accuracy with measured clock offset | _Not run_ | Confirm or tune the 1.5 s threshold |
| Supabase Realtime filters, reconnects, DELETE events | _Not run_ | Update `architecture.md` section 7 if needed |
| Embedded player behavior (ads, restricted, blocked, live) | _Not run_ | |
| FCM push to a closed app | _Not run_ | |

---

## 9. Open Questions

**Product (from `prd.md`)**
1. **Resolved (2026-11-28):** any member can control playback. No host-only mode in the MVP.
2. **Resolved:** timers start when all members have read the message (decision A).
3. **Resolved (2026-11-28):** a 6-digit code is enough for the MVP. Rate limiting (ROOM-7) stays in place.
4. **Resolved (2026-11-28):** losing audio in the background is acceptable, so it is not a launch blocker. When a member closes or backgrounds the app, their player stops. The room keeps playing for members who are still listening. When the member returns, they resync to the live position (logic.md 7.9). The Phase S spike still records what actually happens, for the docs and for users.

**Technical (from `architecture.md`)**
5. **Resolved (2026-11-28, by the planner):** Postgres Changes only for the MVP, because `room_playback` is durable state and late joiners read it directly. Broadcast stays a later option if latency needs it.
6. **Resolved:** no owner role in the MVP (decision D).
7. **Resolved (2026-11-28):** drift. It is already in the Phase 0 packages.

**Tuning (from `logic.md`)**
8. **Resolved (2026-11-28):** keep 20 uncached searches per user per day. Each uncached search costs a YouTube `search.list` (100 units) plus an Edge Function call. Cache hits cost neither. Pasted links cost about 1 unit each (`videos.list`), so they are not zero-quota; the docs said they were, and the next doc update corrects that. Check the cache hit rate in beta.
9. **Resolved (2026-11-28):** any member may change the disappearing-message setting.
10. **Resolved in principle (2026-11-28):** WhatsApp-style local-first chat. Messages live on each device. The server only relays messages until they are delivered. The documents are not yet rewritten, because the sub-rules below are still open.

**Owner decisions (answered 2026-11-28):**
- **A. Disappearing timer (question 2): starts when all members have read the message.** Implication: the server needs per-member read state (a `message_reads` table or receipts), which conflicts with the read-receipts item in prd section 16 and adds writes against the Realtime budget. A message in a room where someone never opens the app will not expire until the room auto-deletes after 24 hours idle. Those costs need checking in Phase 7.
- **B. New-member history: none.** A new member sees only messages sent after they join. This keeps the server window small.
- **C. Reinstall or new phone: history is lost.** This is the user's responsibility, so there is no server copy and no backup in the MVP.
- **D. Owner role (question 6): no owner in the MVP.** Everyone is equal. Member removal (ROOM-8) is deferred. Ownership transfer on leave (logic 4.3) is no longer needed and is dropped.

**Applied to the docs on 2026-11-28:** the local-first rules above (server deletes once all members have acknowledged, or after 7 days, as a proposed default that the owner has not yet rejected). Applied in prd sections 3, 4.3, 6, 7.1, 9, and 18; architecture sections 6, 7, 9, and 19; logic sections 2, 4.3, 5, 10, 12, 13, and 16. Phases.md Phase 1, 2, and 7 tasks updated.

---

## 10. Known Issues and Risks

| Issue | Severity | Status |
|---|---|---|
| Background audio may stop when the screen locks (iframe player) | High | Unverified; first spike |
| Ads in the embedded player may desync some members | Medium | Unverified |
| Android device testing blocked on this machine: no Android cmdline-tools, so no APK build | Medium | Install cmdline-tools (`flutter doctor --android-licenses`) before Phase 0 exit |
| Windows desktop run blocked: plugin symlinks need Developer Mode | Low | Only needed for desktop runs; `windows/` scaffold left in place |
| `.env` holds a database password and a YouTube API key in a non-standard format (not `KEY=value`) | High | Gitignored. Move the YouTube key to an Edge Function secret in Phase 6. Rotate the DB password if it was shared outside this machine |
| `supabase_flutter` v3 not yet on stable pub.dev | Low | Staying on 2.18.3 (decision 18) |
| Local-first chat storage (open question 10) not confirmed; Phase 2 depends on it | Medium | Needs owner decision before Phase 2 |
| Free Supabase project pauses after about 7 days of inactivity | Medium | Planned: daily keep-alive in Phase 0 |
| YouTube daily quota can run out | Medium | Mitigated by cache, per-user cap, paste-a-link |
| Some Android phones delay pushes (battery managers) | Low to medium | Planned: in-app prompt in Phase 5 |
| iOS push and distribution need a paid Apple Developer account | Info | Deferred until after the Android release |

---

## 11. Setup Checklist

Tick these off as accounts and configuration are created.

- [ ] GitHub repository
- [ ] Supabase dev project (free)
- [ ] Supabase prod project (free)
- [ ] Supabase CLI installed and linked
- [ ] Firebase project (FCM only) with Android app registered
- [ ] Google Cloud project with YouTube Data API enabled; API key restricted
- [ ] Edge Function secrets set: YouTube API key, FCM service account
- [ ] Keep-alive workflow scheduled
- [ ] Android test devices: two phones available for sync testing
- [ ] Apple Developer account (later, for iOS)

---

## 12. Free-Tier Usage Log

Record a reading at the end of each phase from the Supabase and Google Cloud dashboards. Limits to verify before launch are in `architecture.md` section 14.

| Date | Phase | DB size | Realtime peak connections | Realtime messages (month) | Edge Function calls | YouTube quota used (day) | Notes |
|---|---|---|---|---|---|---|---|
| | | | | | | | |

---

## 13. Per-Phase Log

Copy this template for each phase when it finishes. Newest phase first.

```
### Phase N: Name — finished YYYY-MM-DD
Implemented:
- ...
Verified by:
- (tests run, devices used, exit criteria passed)
Left over / deferred:
- ...
Problems hit (also added to "common development problems and fixes.md"):
- ...
Decisions or doc changes:
- ...
Next:
- ...
```

(No phases finished yet.)

---

## 14. Changelog

| Date | Change |
|---|---|
| 2026-11-27 | App renamed from SyncTalk to Jamify across all documents. `style.md` added (palette, glass, typography, components). Local-first chat storage proposed (open question 10). |
| 2026-11-28 | Owner answered open questions 1, 3, 4, 7, 8, 9, and 10 (see section 9). Background audio loss accepted. Local-first chat approved in principle. Owner decisions A to D answered (timer after all members read, no history for new members, history lost on reinstall, no owner). Docs not yet rewritten for these. |
| 2026-11-28 | Phase 0 started: Flutter scaffold, packages, theme, Supabase `profiles` and `get_server_time()` migrations (plus grant hardening), connection check screen, CI and keep-alive workflows, 21 tests. |
| 2026-11-28 | Phase 1 started: migration `phase1_rooms` (rooms, members, playback, join attempts, RPCs, RLS, grants), SQL tests passed as authenticated and anon roles (rolled back), client screens (entry, welcome, rooms, join, room, settings), 42 tests. Anonymous sign-in still disabled on the project, so live sign-in is pending. |
| 2026-11-28 | Glass and notifications pass: liquid glass refraction shader (`shaders/liquid_glass.frag`, blur fallback) on all chrome surfaces (top bars, composer, mini island, full-player controls and ambient artwork, sheets, rooms bottom bar); Settings screen with notification status and "Reduce glass effects"; push card fixed (saved "Not now", denied state with "Open settings", Android "not asked" detection); send-push uses the messages channel and per-room tag, redeployed as version 5. Tests pass and analyzer is clean; the shader compiles for GLES, Vulkan, Metal, and SkSL, but has not been seen on a device yet. |
| 2026-11-28 | Player and media pass: fixed release-only grey boxes (app-level Overlay, Material under the player); mini player docked at the top under the app bar (MiniPlayerSpacer); Spotify-style full player; redesigned room screen (glass bar, member strip, grouped bubbles, date pills, composer with attach and hold-to-record), room cards; photos, files, and voice notes (private chat-media bucket, drift schema v2, upload-first outbox, save and open through a native channel); voice or recording pauses music locally and resyncs. Not yet on a device. Storage cleanup, view-once photos, notification mute, and F-118 and F-201 to F-206 remain. |
| 2026-11-28 | Notification extras: `send-push` counts each recipient's unread messages in the room and shows "N new messages" (redeployed as version 6); the room opens at the oldest unread message with a "New messages" divider and a jump chip; battery-optimization tip in settings (only when alerts are on). Release keystore created at `C:\Users\BDIL\.jamify\jamify-upload.jks` (outside the repo, back it up) with `android/key.properties` (gitignored); release APK signed by `CN=Jamify`. Not done: the mute action inside the notification (needs data-only FCM and a background isolate that can write to Supabase, untested without a phone), and F-118, F-201 to F-206, F-301 to F-305. |
| 2026-11-28 | Design and fixes pass, tested on the Pixel 9 emulator: midnight dark theme (dark `primary` is Navy Light so Material text and outlined buttons are readable; filled actions use `navyBright` #3358B5; canvas `midnight` #0A0E1A); Spotify-style player (artwork-color gradient from the thumbnail, mini bar under the app bar with progress, play and close; full player with scrubber, controls, inline Up next, and an in-layer menu for stop song, clear all, stop listening); sheets capped below the mini player (`showAppSheet`); instant play, pause, and song start (local player first, then the compare-and-set write); clear song and queue (`clear_music` RPC); voice notes: tap the mic for hands-free recording, hold to record and release to send, a short hold switches to hands-free instead of being discarded, music pause no longer delays the microphone; replies (F-201: `messages.reply_to_id`, swipe right or long press, quote in composer and bubble, tap to jump) and reactions (F-202: `message_reactions` with RPC `react`, realtime, catch-up, long-press bar with 6 quick and 24 more emoji, double tap for a heart on text, pills with a who-reacted sheet); long-press context menu over a blurred chat; drift schema v3; migration `phase10_replies_reactions`. |
| 2026-11-28 | Typing indicators (F-401, pulled forward on owner request): ephemeral Realtime broadcast `typing` on the existing room channel (nothing stored). Sender re-sends "typing" every 3 s, and "stopped" when the box is empty, after 4 s idle, or on send. Receivers expire a typing flag after 5 s. Shown as a "Name is typing" row with three pulsing dots at the bottom of the chat (style.md). Verified on the Pixel 9 emulator with a second client sending the broadcast and a listener confirming the sent events. |
| 2026-11-28 | Redesign from references (Apple Music living artwork, Spotify Jam and listening activity, Linear/Arc-style midnight UI): Space Grotesk (OFL, bundled) for display and headline text, Inter for body; `Aurora` living glow tinted by the song's artwork (about 20 fps, still in chat because glass blurs sit on top, off with reduced motion); new home (greeting, "Live now" carousel with artwork, song title and channel from YouTube oEmbed (no API key), member avatars, room rows with artwork covers, glass dock with Join and New room); room header "Jam" pill (Jam / Music / Live with equalizer); full player over the Aurora; logo in the home bar. Fixes: Back on the full player collapses it (child back button dispatcher on go_router), play button no longer shows pause while the song waits for a tap (`playingHere`). Verified on the Pixel 9 emulator; analyzer clean, 57 tests pass. Second round: welcome screen (glow, "Music is better together.", feature chips, rounded name field), join dialog (gradient icon, large spaced code field, error state), settings and room settings as grouped cards with a profile card (shared `settings_group.dart`), destructive Leave styling, menus and dialogs kept below the mini bar, music resumes at once when a sheet or screen briefly pauses the video. `style.md` updated to v2 with owner approval. |
| 2026-11-30 | Split release APKs rebuilt after brand recolor (no data wipe): `app-armeabi-v7a-release.apk` 22.2MB, `app-arm64-v8a-release.apk` 24.4MB (phones), `app-x86_64-release.apk` 25.9MB under `build/app/outputs/flutter-apk/`; x86_64 installed on emulator-5554 (`install -r`).
| 2026-11-30 | Brand monogram recolored to the paper/ink + night/chalk palette with navy accent (`AppColors`): light mark navy `#1F3B6E` + inkSoft dots, dark mark chalk `#EDEBE5` + chalkSoft dots; Android launcher/splash use paper `#F7F6F2` / night `#111110`. In-app paths unchanged (rooms home, sign-in, settings). Helper `tools/recolor_brand.py`. No auth/sign-in code changes. |
| 2026-11-30 | Fresh cleanup + split APKs again: removed agent UI dumps/`flrun` junk; analyzer clean; wiped all auth users and app tables (0 rows); emulator cleared. Split release APKs rebuilt: `app-armeabi-v7a-release.apk` 22.5MB, `app-arm64-v8a-release.apk` 24.8MB (phones), `app-x86_64-release.apk` 26.2MB under `build/app/outputs/flutter-apk/`. |
| 2026-11-30 | Chat polish: reaction menu clears the mini player; real ticks (sent / delivered / seen) via `message_receipts` realtime; send-push presence window 25s (v8); tap avatar opens full-screen viewer. |
| 2026-11-30 | Brand mark: monogram/launcher/splash no longer use navy blue — light is ink `#1A1917` + inkSoft dots, dark is chalk + chalkSoft (`tools/recolor_brand.py`). |
| 2026-11-30 | Bugfix pass: Open Sans replaces Inter + Instrument Serif; view-once bubble no longer stretches full width; avatars hydrate on home/settings and clear on sign-out; friends can read friend profiles (migration `profiles_read_friends`); members sheet from room title + settings always lists `room_members`; AutoJoin `catchUp` on join/open so leave→rejoin resyncs playing music; PlayerHost syncs when `is_playing` even if presence is late; Google sign-in passes access token when available and clearer errors. Fresh wipe of auth users and app tables; emulator `pm clear`. Disappearing + idle-room purge remain hard DELETE (keep_chat exempt). Chat is local-first (Drift + on-device media cache) with Supabase relay/storage. |
| 2026-11-30 | Cleanup + split-per-ABI: deleted root duplicate monograms (`monogram_*mode.png`), agent screenshots/dumps under `build/` (kept `build/flrun.ps1`); `flutter clean`; analyzer clean (no unused imports). Kept `test/` (does not ship). Split release APKs: `app-armeabi-v7a-release.apk` 22.7MB, `app-arm64-v8a-release.apk` 24.8MB (use on phones), `app-x86_64-release.apk` 26.4MB under `build/app/outputs/flutter-apk/` (was one 67.7MB fat APK). |
| 2026-11-30 | Phase 13 continued: header matches body (no glass app-bar tint on home or room); Settings Appearance has Theme (System / Light / Dark) via `themeModeProvider`; security pass kept intentional guest RLS + SECURITY DEFINER RPCs (they check auth.uid), noted HaveIBeenPwned leaked-password toggle still off in Auth dashboard; wiped all users and app data (auth.users, profiles, rooms, messages, friends, tokens, etc. now 0 rows; storage object rows may remain as orphans because SQL delete is blocked by Storage API); cleared emulator app data (`pm clear com.jamify.jamify`); fat release APK was 67.7MB (replaced by split-per-ABI next). Analyzer clean, 77 tests pass. LEFT: optional storage orphan cleanup via Storage API; enable leaked-password protection in Auth dashboard; release Android OAuth SHA-1; ask before `style.md` update. |
| 2026-11-30 | Phase 12 (owner request): account sign-in. Sign-in screen with Google (native account picker through `google_sign_in` + `signInWithIdToken`; hidden until `GOOGLE_WEB_CLIENT_ID` is set), email and password (create account, sign in, forgot password), and guest (anonymous). No more automatic anonymous sign-in at start. After any sign-in the setup screen asks for a display name and a unique username (`profiles.username`, lowercase letters, digits, underscore, 3 to 20, unique index; RPCs `set_username`, `username_available`, `search_users`; `friend_overview`, `profile_card` and `find_user_by_code` also return it). Friends screen searches by username (live) with the friend code kept under 'Have a friend code?'. Settings has an Account section: who you are signed in as, 'Keep your account safe' for guests (`updateUser` adds email and password to the same account), and Sign out (removes the push token, wipes the local database, restarts the app state through `AppRestart`). Existing users without a username are asked for one on next launch. Migration `phase12_usernames`. 77 tests pass. Verified on the emulator: sign-in screen, guest sign-in, setup with live 'taken' check, username search, friend request. Not verified: Google and email sign-in against the real server (needs the dashboard steps below). Owner steps: Supabase Auth > Providers > Email on (turn off Confirm email for instant sign-up, or keep it on and users confirm by link); Google on with the web client id and secret and 'Skip nonce checks' on; add the Android SHA-1 of the debug and release keys to the Google Cloud Android OAuth client; put `GOOGLE_WEB_CLIENT_ID` in `config/local.json`. |
| 2026-11-28 | Phase 11 (owner request): push fix (client now calls `mark_away` when the app goes to the background or the last room screen closes, heartbeat every 20 s only for open rooms, `send-push` v7 skips only members seen within 40 s and logs sent counts); accurate online status (global foreground-only realtime presence `PresenceService`) and typing (TTL 4 s, cleared on message, filtered by online); delete for everyone (`delete_message` RPC + `message_events` table, tombstones, also unpins), view-once photos (`open_view_once` RPC, bytes held in memory), clear chat (this phone), search in chat, pin for everyone, shared chat wallpaper (presets or photo), keep chat (no timers, room not purged); profiles with pictures (`avatars` bucket), bio, friend codes, friend requests and accept, invite friends to a room (`friendships`, `room_invites` tables, push for requests and invites); auto-join music (`AutoJoin` listens to `room_playback` and starts playing here when someone else plays; Settings toggle, default on, 'Stop music on this phone' is respected until that room pauses). Migrations `phase11_social_chat`, `profiles_upsert_grant`, `delete_clears_pin`. drift schema v4. 65 tests pass, analyzer clean. Verified on the emulator: onboarding, friends and profile screens, room menu, room settings, wallpaper, keep chat, pin, delete for everyone, search. Not yet verified with two devices: push while backgrounded, online and typing accuracy, auto-join, view once, friend request flow. |
| 2026-11-17 | Planning documents created: `prd.md`, `architecture.md`, `phases.md`, `logic.md`, `brain.md`. Documents aligned on schema additions (`queue_item_id`, `last_seen_at`, `mark_present`, `join_attempts`, `expiry_warned`). |

---

## 15. How to Update This File

At the end of every phase:
1. Set the phase status and dates in section 3.
2. Add an entry to the per-phase log (section 13) and refresh section 4.
3. Update section 5 with what is left and the next actions.
4. Record any decision (section 7), spike finding (section 8), or resolved question (section 9).
5. Add a free-tier usage reading (section 12) and any new risks (section 10).
6. Add a changelog line (section 14) and bump `Last updated` and `Current phase` at the top.
