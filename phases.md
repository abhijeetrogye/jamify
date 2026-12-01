# Development Phases — Jamify

**Companion to:** `prd.md` (v2.4), `architecture.md`, and `logic.md`
**Assumptions:** one developer, Android first (free to test and share), iOS added once an Apple Developer account exists, free-tier services only.
**Total estimate:** about 36 working days including prototypes (details in section 3).

---

## 1. How to Use This Plan

- Work through the phases in order. Each phase ends with a working, testable app, never a half-built layer.
- A phase is done only when every item in its **Exit criteria** passes and the **Definition of done** (section 2) is met.
- Requirement IDs (CHAT-6, MUS-14, and so on) refer to `prd.md`; section names refer to `architecture.md`; exact rules, constants, and worked examples are in `logic.md`.
- Edge case IDs (for example 18.2) refer to the Edge Case Catalog in `prd.md`.

---

## 2. Definition of Done (every phase)

- [ ] Code merged with `flutter analyze` clean and tests passing in CI
- [ ] New database changes captured as migrations in `supabase/migrations`
- [ ] RLS policies written and tested for every new table or function
- [ ] Manual test on at least one real Android device (two devices from Phase 3 onward)
- [ ] `brain.md` updated: what is implemented, what is left, known issues
- [ ] `common development problems and fixes.md` updated with any problem solved during the phase

---

## 3. Overview

| Phase | Name | Focus | Est. days | Depends on |
|---|---|---|---|---|
| S | Spikes | Retire the biggest technical risks | 3 | none |
| 0 | Foundation | Project, Supabase, CI, theme | 3 | S |
| 1 | Auth and Rooms | Anonymous sign-in, create, join, rooms list | 3 | 0 |
| 2 | Chat | Realtime chat, offline outbox, catch-up, acknowledgements | 5 | 1 |
| 3 | Player | YouTube player and playback writes | 3 | 1 |
| 4 | Sync | Clock offset, follow the room, return and multi-room | 5 | 3 |
| 5 | Push | FCM notifications | 3 | 2 |
| 6 | Search and Queue | Cached search, shared queue | 4 | 4 |
| 7 | Lifecycle | Disappearing messages, room auto-delete | 3 | 2, 4 |
| 8 | Hardening | Security, edge cases, polish, testing | 5 | all |
| 9 | Beta | Release to a small group | 2 | 8 |

Phases 2 and 3 are independent after Phase 1 and can be reordered. Phase 5 can start any time after Phase 2.

---

## Phase S — Spikes (Prototypes)

**Goal:** answer the questions that could change the whole design, before building features on top. Each spike is a throwaway project.

**Tasks**
- [ ] **Background audio:** bare Flutter app with the YouTube iframe player. Test screen lock and app backgrounding on Android (and iOS if available). Record exactly what happens.
- [ ] **Sync accuracy:** two phones, same video, a simple shared state, and the measured clock offset. Listen side by side and measure drift; try the 1.5-second threshold.
- [ ] **Supabase Realtime:** table with a filtered Postgres Changes subscription; check insert and update delivery, reconnect behavior, and how DELETE events behave.
- [ ] **Embedded player behavior:** try a few videos (normal, age-restricted, region-blocked, live, with ads) and note which fail or desync.
- [ ] **FCM basics:** send one push from a script to a test device, including with the app closed.

**Deliverables:** a short findings note for each spike, added to `brain.md`.

**Exit criteria**
- The background audio result is known and a decision is recorded: accept the limitation, adjust the product, or choose a different player approach.
- Drift is measured and the sync threshold is confirmed or changed.
- Any surprise in Realtime filtering or DELETE events is written into `architecture.md` section 7.

**Decision gate:** if background audio fails on both platforms, discuss product changes before Phase 0 (for example, positioning as an "active listening" experience).

---

## Phase 0 — Foundation

**Goal:** a clean project that builds, runs, and deploys to a device with a working backend connection.

**Tasks**
- [ ] Create the Flutter project with the folder structure from `architecture.md` section 5.2
- [ ] Add core packages: Riverpod, go_router, supabase_flutter, drift, connectivity_plus
- [ ] Create two free Supabase projects (dev and prod); install the Supabase CLI and link the dev project
- [ ] Set up `--dart-define` configuration for the Supabase URL and anon key
- [ ] Initial migration: `profiles` table with RLS
- [ ] Theme: light and dark, glass-style surface components (mini player bar, input area)
- [ ] Error handling scaffolding: result type, global error handler, logger
- [ ] GitHub repository and CI: analyze and test on every pull request
- [ ] Scheduled keep-alive workflow so the free project does not pause

**Deliverables:** app launches on a device and reads from Supabase; CI green.

**Exit criteria**
- A test call to Supabase succeeds from the app on a real device.
- CI runs and passes.
- Keep-alive workflow has run at least once.

---

## Phase 1 — Auth and Rooms

**Goal:** a user can sign in, create a room, join one by code, and see their rooms.

**Requirements:** AUTH-1 to AUTH-3, ROOM-1 to ROOM-3, ROOM-5 to ROOM-7.

**Tasks**
- [ ] Anonymous sign-in and session persistence
- [ ] Welcome screen with display name entry; save to `profiles`
- [ ] Migrations: `rooms` (with `expiry_warned`), `room_members` (with `last_seen_at`), `room_playback` (with `queue_item_id`), `join_attempts`, `is_member()` helper, RLS policies
- [ ] RPCs: `create_room()` (unique code, retry on collision), `join_room(code)` (member cap with row lock, rate limit), `leave_room(room)` (remove membership; delete the room if empty; no owner role)
- [ ] Rooms list screen: create, join by code, list joined rooms
- [ ] Error states: invalid code, room full, room no longer exists
- [ ] Room settings screen skeleton (leave room)

**Edge cases covered:** room code collision, last-seat race, leaving with no owner, room deleted while viewing (18.3).

**Deliverables:** two devices can create and join the same room.

**Exit criteria**
- Create room on device A, join with the code on device B; both list the room.
- Ten rapid join attempts on the same room never exceed the member cap (SQL test).
- A user outside a room cannot read any of its data (RLS test).

---

## Phase 2 — Chat

**Goal:** reliable real-time chat that works offline.

**Requirements:** CHAT-1 to CHAT-8, ROOM-4 (presence).

**Tasks**
- [ ] Migration: `messages` (with `ttl`), `message_receipts`, indexes, RLS, message length check, receipt-creation trigger
- [ ] drift database: `local_messages`, `sync_state`
- [ ] Chat repository: live subscription, upsert into the local database
- [ ] Chat screen reading from the local database (stream)
- [ ] Offline outbox: client-generated UUID, status (pending, sent, failed), insert with `on conflict do nothing`
- [ ] Outbox worker with exponential backoff and triggers (app start, reconnect, resume, new message)
- [ ] Error classification: retry network and server errors only; permanent errors marked failed with a reason
- [ ] Token refresh before flushing the outbox after a long offline period
- [ ] Catch-up: `undelivered_messages`, acknowledgements (`ack_messages`), and read marks (`mark_read`) on reconnect and resume
- [ ] Message status icons (clock, tick, retry) and own-message styling
- [ ] Local history only: show what the device stores; no server pagination
- [ ] Presence: online members indicator in the room header

**Edge cases covered:** 18.2 permanent send errors, session expiry, dropped subscription, ordering by server time.

**Deliverables:** two phones chatting, including through offline periods.

**Exit criteria**
- Airplane-mode test: send three messages offline, reconnect, all three arrive once, in order.
- Kill the app with pending messages, reopen with a connection; they send.
- Retrying never creates duplicates.
- A message to a deleted room becomes a clear failed state and stops retrying.
- Background the app for a few minutes; on resume, missed messages appear.
- A new member does not see messages sent before they joined.

---

## Phase 3 — Player

**Goal:** a working in-room YouTube player that writes shared playback state.

**Requirements:** MUS-1 to MUS-3, MUS-13.

**Tasks**
- [ ] Wrap `youtube_player_iframe` in a `PlayerController` with load, play, pause, seek, position
- [ ] Mini player bar docked above the message input; expand to full player screen
- [ ] Migration: `set_playback` RPC with compare-and-set `version`
- [ ] Paste-a-link flow: parse YouTube URLs, validate the video ID
- [ ] Write playback state on play, pause, song change; seek writes only on slider release
- [ ] Autoplay-blocked "Tap to join the music" button
- [ ] Handle errors: unavailable, not embeddable, live stream rejected

**Edge cases covered:** slider scrubbing, live streams, unavailable video (18.1).

**Deliverables:** one device controls playback and writes state; the row updates in the database.

**Exit criteria**
- Playing, pausing, and changing songs updates `room_playback` with an increasing `version`.
- A stale `version` write returns the current state instead of overwriting (SQL test).
- Pasted links of several formats (full URL, short URL, with timestamp) resolve correctly.

---

## Phase 4 — Sync

**Goal:** everyone in a room hears the same thing at the same time, including late joiners and members who come back.

**Requirements:** MUS-4 to MUS-8, MUS-11 to MUS-16, MUS-18 to MUS-20.

**Tasks**
- [ ] `ClockSyncService`: `get_server_time()` RPC, midpoint offset, discard high-RTT samples, keep best, refresh periodically
- [ ] `PlaybackSyncController`: apply incoming state (version check, ignore own echo, load video, seek when drift exceeds 1.5 seconds, play or pause)
- [ ] Periodic drift check while playing so buffering and ad breaks self-heal
- [ ] Late join and return: read the row, compute the target position, clamp to duration, handle "ended"
- [ ] Empty-room rule: do not auto-start; show last song with a Play button
- [ ] Player state machine from `architecture.md` section 8.5, including `localPaused` and `unavailable`
- [ ] "Listening along" toggle; audio focus loss (phone call) pauses locally only
- [ ] Resume from background: resubscribe, re-measure offset, resync
- [ ] Multi-room: `listening_sessions`, `set_listening`, one listening room per device, switch confirmation, "Join music" button in other rooms, global mini player
- [ ] Newest-device takeover for the same account
- [ ] Subscribe only to the listening room and the open room; rooms list "now playing" by single fetch and "listening" badge

**Edge cases covered:** return after leaving, everyone left, same account on two devices, local pause versus room pause, app returns from background, poor clock samples (5.5, 5.7, 18.1).

**Deliverables:** two phones in one room playing in sync; multi-room switching works.

**Exit criteria**
- Two phones side by side stay within about 1.5 seconds for a full song (measured by ear and logged).
- Join a room mid-song: lands at the live position within a couple of seconds.
- Leave and return after the song has ended: shows ended or advances correctly.
- Pausing for a phone call does not pause the other person; returning resyncs.
- With two rooms, switching listening stops the first and syncs the second; the first never plays over it.
- Rejoining an empty room does not autoplay.

---

## Phase 5 — Push Notifications

**Goal:** members are notified of new messages when they are not in the room.

**Requirements:** PUSH-1 to PUSH-5.

**Tasks**
- [ ] Firebase project (FCM only); add Android configuration (iOS later)
- [ ] `PushService`: permission request, token upload to `device_tokens`, refresh on change
- [ ] Foreground notifications with `flutter_local_notifications`
- [ ] Edge Function `send-push`: load members, exclude sender, muted members, and members currently present; send via FCM HTTP v1; remove unregistered tokens
- [ ] Database webhook on `messages` insert calling the function
- [ ] Store the FCM service account as an Edge Function secret
- [ ] Deep link: notification tap opens the correct room, including from a closed app
- [ ] Per-room mute toggle
- [ ] In-app prompt to exempt the app from aggressive battery optimization

**Edge cases covered:** notification tap with app closed, delayed pushes on aggressive battery managers (18.2).

**Deliverables:** a message from device A produces a notification on device B.

**Exit criteria**
- Notification arrives with the app backgrounded and with the app closed.
- No notification for the sender, for muted members, or for someone currently viewing the room.
- Tapping a notification opens the right room.
- Invalid tokens are removed after a failed send.

---

## Phase 6 — Search and Queue

**Goal:** find songs without pasting links, within the free quota, and share a queue.

**Requirements:** MUS-9, MUS-10, MUS-21.

**Tasks**
- [ ] Migrations: `search_cache`, `search_usage`, `room_queue`
- [ ] Edge Function `search`: normalize query, cache lookup, per-user daily cap, YouTube `search.list` on miss, `videos.list` for duration and embeddable flag, store and return
- [ ] YouTube API key stored as an Edge Function secret; restrict the key in Google Cloud
- [ ] Search UI: search on submit (no per-keystroke calls), results with thumbnail, title, duration
- [ ] Friendly messages for the daily cap and for quota exhaustion; paste-a-link and room history keep working
- [ ] "Recently played in this room" list
- [ ] Optional "trending music" list: one cached `videos.list` call per day
- [ ] Queue: add, remove, reorder (optional), shared in real time
- [ ] `advance_queue(room, expected_queue_id)` RPC; auto-advance when the song ends
- [ ] Skip action

**Edge cases covered:** simultaneous song-end detection, unavailable video for one member, cache hit behavior (18.1).

**Deliverables:** search, add to queue, and songs play back to back.

**Exit criteria**
- Searching the same text twice makes only one YouTube call (check the logs).
- Five clients detecting the end of a song cause exactly one queue advance (SQL test plus device test).
- A user who reaches the daily cap sees the friendly message and can still paste links.
- Live and non-embeddable videos never appear in results.

---

## Phase 7 — Lifecycle (Disappearing Messages and Room Auto-Delete)

**Goal:** privacy and cleanup run automatically.

**Requirements:** CHAT-9, section 7 of `prd.md`, ROOM lifecycle rules.

**Tasks**
- [ ] Room setting `message_ttl` (off, 1 hour, 24 hours, 7 days) and settings UI
- [ ] Read-tracking trigger: set `messages.expires_at` when every member has read the message (decision A)
- [ ] pg_cron: purge messages every minute (expired, older than 7 days, or delivered to every member with no timer)
- [ ] Client hides expired messages by `expires_at`, purges the local database on launch and room open, and removes messages with a per-room timer
- [ ] System message announcing a TTL change; applies to new messages only
- [ ] Generic push text in rooms with disappearing messages
- [ ] `mark_present` ping every 30 seconds while a room is open or listened to (database throttles activity updates to once every 5 minutes)
- [ ] Update `last_activity_at` from messages, playback changes, and room opens
- [ ] pg_cron: hourly deletion of rooms idle for more than 24 hours; cascade deletes
- [ ] Client handling of a deleted room: "room ended" screen, cleared local cache, stop player
- [ ] Optional: expiry warning push before deletion
- [ ] pg_cron: prune `search_cache` and `search_usage`

**Edge cases covered:** disappearing setting changed, push preview after expiry, room deleted while viewing (18.2, 18.3).

**Deliverables:** messages and rooms clean themselves up.

**Exit criteria**
- A message with a 1-hour TTL disappears on all devices at the right time (test with a short TTL, after everyone has read it).
- An idle room (shortened interval for testing) is deleted; a room with someone listening is not.
- A device offline during expiry purges the message when it reconnects.
- Deleting a room removes members, messages, playback, and queue rows.

---

## Phase 8 — Hardening and Polish

**Goal:** make it safe, resilient, and pleasant before inviting others.

**Tasks**
- [ ] Security review: RLS on every table, no direct writes to protected tables, secrets only in Edge Functions
- [ ] Rate limits: join attempts, message sending (client throttle and server), search
- [ ] Walk through the Edge Case Catalog in `prd.md` section 18 and test every P0 and P1 item
- [ ] Backend paused or unreachable: "Service unavailable" banner; outbox keeps messages
- [ ] Minimum supported version check and update prompt
- [ ] Crash reporting integrated; basic usage logging for sync corrections and outbox failures
- [ ] Performance: 500+ messages scrolling smoothly; check battery and data use during a long listening session
- [ ] UI polish: animations, empty states, loading states, accessibility (font scaling, contrast, tap targets)
- [ ] Optional account linking (email or Google) from anonymous accounts
- [ ] Check Supabase usage dashboard against the free-tier budget (`architecture.md` section 14)
- [ ] Full test pass: unit, SQL, integration, and the manual device checklist

**Deliverables:** release candidate build.

**Exit criteria**
- All P0 edge cases from the catalog pass; P1 items pass or have documented workarounds.
- No known data-loss or security issues.
- A test group session of at least 30 minutes with 3 or more members completes without sync complaints or lost messages.
- Free-tier usage projected to stay within limits for the planned beta size.

---

## Phase 9 — Beta

**Goal:** real users, real feedback.

**Tasks**
- [ ] Build a release APK or AAB (Android); iOS when the Apple Developer account is ready
- [ ] Distribute to a small group (for example 10 to 20 people) as friend groups
- [ ] In-app feedback link
- [ ] Monitor crash reports, Realtime usage, YouTube quota, and Edge Function usage during the first week
- [ ] Collect answers to the open questions in `prd.md` section 17 (host-only mode, timer start, code length, background audio)
- [ ] Triage feedback into fixes, small improvements, and Future Scope

**Exit criteria**
- Crash-free sessions above 99%.
- Median sync drift below 1 second in logs.
- Message delivery success above 99.5%.
- A prioritized backlog for the next version.

---

## 4. Requirement Coverage Map

| Requirement group | Phase |
|---|---|
| AUTH-1 to AUTH-3 | 1 |
| AUTH-4 (account linking) | 8 (optional) |
| ROOM-1 to ROOM-3, ROOM-5 to ROOM-7 | 1 |
| ROOM-4 (presence) | 2 |
| ROOM-8 (remove member) | Future / 8 if time allows |
| CHAT-1 to CHAT-8 | 2 |
| CHAT-9 | 7 |
| MUS-1 to MUS-3, MUS-13 | 3 |
| MUS-4 to MUS-8, MUS-11, MUS-12, MUS-14 to MUS-16, MUS-18 to MUS-20 | 4 |
| MUS-9, MUS-10, MUS-21 | 6 |
| MUS-17 (rooms list "now playing") | 4 |
| PUSH-1 to PUSH-5 | 5 |
| PUSH-6 (expiry warning) | 7 (optional) |
| Section 7 lifecycle | 7 |
| Edge Case Catalog | Covered progressively; full review in 8 |

---

## 5. Scope Cut Line

If time runs short, ship in this order of value and cut from the bottom:

1. **Must ship:** Phases 0 to 4 (rooms, chat with outbox, synced music)
2. **Strongly recommended:** Phase 7 lifecycle (auto-delete keeps the free database small) and Phase 8 hardening
3. **Cut or defer if needed:** Phase 5 push (can follow in a point release), Phase 6 queue and reorder, trending music, account linking, expiry warning push, remove-member and block list
4. Search itself can fall back to paste-a-link only if the YouTube quota or time becomes a problem

---

## 6. Risks to Watch Per Phase

| Phase | Main risk | Mitigation |
|---|---|---|
| S | Background audio stops when the screen locks | Decide product direction at the gate |
| 2 | Duplicate or lost messages under flaky networks | UUID idempotency, error classification, airplane-mode tests |
| 4 | Audible drift or stutter from over-correction | Threshold tuning, version checks, ignore own echoes |
| 5 | Delayed pushes on some Android phones | Battery prompt, catch-up on open |
| 6 | YouTube quota exhausted | Global cache, per-user cap, paste-a-link fallback |
| 7 | Cron and client disagree on expiry | Client filters by `expires_at`; cron is the cleanup, not the source of truth |
| 8 | Free-tier limits reached in beta | Monitor usage; upgrade triggers in `architecture.md` section 14 |

---

## 7. Suggested Weekly Rhythm

| Week | Phases |
|---|---|
| 1 | S, start of 0 |
| 2 | 0, 1 |
| 3 | 2 |
| 4 | 3, start of 4 |
| 5 | 4 |
| 6 | 5, start of 6 |
| 7 | 6, 7 |
| 8 | 8 |
| 9 | 8 (finish), 9 |

Treat the dates as a guide, not a promise: the sync phase and the hardening phase are the most likely to take longer than planned.
