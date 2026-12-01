# Product Requirements Document (PRD)

**Product:** Jamify — Real-Time Chat with Synchronized Music
**Platform:** Flutter (Android, iOS)
**Backend:** Supabase (Auth, Postgres, Realtime, Storage, Edge Functions, pg_cron)
**Push:** Firebase Cloud Messaging (FCM) only
**Version:** 2.4 (zero-cost plan, multi-room behavior, edge case catalog, search usage cap, schema aligned with logic.md)
**Status:** Draft

---

## 1. Overview

Jamify is a mobile app where friends join a shared room, chat in real time, and listen to the same song at the same moment. One person picks or controls playback and everyone in the room follows automatically.

### 1.1 Problem
Friends who are apart want a shared listening moment tied to a conversation. Existing streaming apps offer no simple shared-listening experience that does not require everyone to use the same subscription.

### 1.2 Solution
A single room combining:
1. Real-time group chat with reliable offline handling.
2. A shared playback state (song, play/pause, position) that every member's player follows.
3. Privacy-friendly lifecycle: optional disappearing messages and automatic room deletion after inactivity.

### 1.3 Goals
- Install to chatting in a room in under 60 seconds.
- Playback drift between members under 1.5 seconds.
- No lost messages when the network drops or the device switches off.
- Rooms and expired messages are deleted automatically.

### 1.4 Non-Goals (MVP)
- Voice or video calls.
- Audio extraction, downloading, or offline playback.
- End-to-end encryption.
- Web or desktop clients.
- Monetization.

---

## 2. Target Users

| Persona | Description | Need |
|---|---|---|
| Friend group | 2–8 people who know each other | Chat while listening to the same song |
| Couple / long-distance pair | 2 people in different places | Shared listening and conversation |
| Study / hangout group | Small group, shared background music | Everyone hears the same thing |

---

## 3. User Stories

### Accounts and Rooms
- As a user, I can enter a display name and start without a password (anonymous auth).
- As a user, I can create a room and receive a 6-digit code, or join one with a code.
- As a user, I can see my joined rooms and reopen them.
- As a user, I can leave a room.
- As a user, I can optionally link an email or Google account so I do not lose my identity on reinstall.

### Chat
- As a member, I can send and receive messages in real time.
- As a member, my chat history stays on my device, like WhatsApp. I see only messages sent after I joined.
- As a member, I can send a message with no connection and have it delivered automatically later.
- As a member, I can see whether my message is sending, sent, or failed, and retry failed ones.
- As a member, I can set messages to disappear after a chosen time (any member can change it).
- As a member, I receive a push notification when a message arrives while I am not in the room.

### Music
- As a member, I can search for a song or paste a YouTube link.
- As a member, I can play, pause, seek, and change the song, and everyone follows.
- As a late joiner or returning member, I land at the correct live position.
- As a member, I can add songs to a shared queue.

### Lifecycle
- As a member, I understand that a room is deleted after 24 hours of inactivity, and I am warned before it happens.

---

## 4. Functional Requirements

### 4.1 Authentication
| ID | Requirement | Priority |
|---|---|---|
| AUTH-1 | Anonymous sign-in via Supabase Auth on first launch | P0 |
| AUTH-2 | Display name (2–24 characters) stored in `profiles` | P0 |
| AUTH-3 | Session persists across restarts | P0 |
| AUTH-4 | Optional upgrade of an anonymous account to email or Google | P2 |

### 4.2 Rooms
| ID | Requirement | Priority |
|---|---|---|
| ROOM-1 | Create a room with a unique 6-digit code | P0 |
| ROOM-2 | Join by code; clear error for invalid or expired code | P0 |
| ROOM-3 | Rooms list per user | P0 |
| ROOM-4 | Online member indicator using Supabase Presence | P1 |
| ROOM-5 | Leave room (removes membership) | P1 |
| ROOM-6 | Member cap of 8 | P1 |
| ROOM-7 | Rate-limit join attempts per user and per IP to prevent code guessing (default: 5 failed attempts in 10 minutes locks joining for 10 minutes) | P0 |
| ROOM-8 | Remove a member (deferred; there is no owner role in the MVP) | P2 |

### 4.3 Chat
| ID | Requirement | Priority |
|---|---|---|
| CHAT-1 | Send text messages (max 1000 characters) | P0 |
| CHAT-2 | Real-time delivery through Supabase Realtime | P0 |
| CHAT-3 | Sender name and timestamp on each message | P0 |
| CHAT-4 | Own messages visually distinct | P0 |
| CHAT-5 | Chat history is stored on the device; no server pagination in the MVP | P1 |
| CHAT-6 | Offline outbox (see section 6) | P0 |
| CHAT-7 | Catch-up on reconnect: fetch messages this device has not received yet, then acknowledge them | P0 |
| CHAT-8 | Message status: sending, sent, failed | P0 |
| CHAT-9 | Disappearing messages (see section 7) | P1 |
| CHAT-10 | New members see only messages sent after they joined | P0 |
| CHAT-11 | Chat history lives on the device (WhatsApp style); reinstall loses it in the MVP | P0 |

### 4.4 Music Sync
| ID | Requirement | Priority |
|---|---|---|
| MUS-1 | Embedded YouTube iframe player | P0 |
| MUS-2 | Set song by pasting a YouTube URL | P0 |
| MUS-3 | Play, pause, seek, and song change write the shared playback state | P0 |
| MUS-4 | All clients subscribe to playback state and match it | P0 |
| MUS-5 | Compute target position using measured server clock offset | P0 |
| MUS-6 | Re-seek only when drift exceeds 1.5 seconds | P0 |
| MUS-7 | Ignore echoes of own writes | P0 |
| MUS-8 | Late joiner or returning member syncs to the live position | P0 |
| MUS-9 | Song search (see section 8) | P1 |
| MUS-10 | Shared queue with add, remove, and auto-advance | P1 |
| MUS-11 | Empty room: do not auto-start; show last song with a Play button | P0 |
| MUS-12 | Handle song ended: advance queue or show ended state | P0 |
| MUS-13 | Tap-to-join prompt when autoplay is blocked | P0 |
| MUS-14 | One listening room per device; switching asks for confirmation | P0 |
| MUS-15 | Chatting in another room never changes playback; show a "Join music" button instead | P0 |
| MUS-16 | Global mini player always shows the room being listened to | P0 |
| MUS-17 | Rooms list shows a "listening" badge and each room's current song (single fetch, no live subscription) | P1 |
| MUS-18 | Subscribe to playback only for the listening room and the currently open room | P0 |
| MUS-19 | Same account on two devices: the newest device takes over listening, the older one stops | P1 |
| MUS-20 | "Listening along" toggle: pausing or muting locally does not change the room; controls change the room | P0 |
| MUS-21 | Song-end advance is atomic so simultaneous clients never skip extra songs | P0 |

### 4.5 Notifications
| ID | Requirement | Priority |
|---|---|---|
| PUSH-1 | Register FCM token per device and store in `device_tokens` | P0 |
| PUSH-2 | Database webhook on message insert triggers an Edge Function | P0 |
| PUSH-3 | Function skips the sender, muted members, and members currently present in the room (present = seen within the last 45 seconds) | P0 |
| PUSH-4 | Per-room mute setting | P1 |
| PUSH-5 | Remove invalid tokens when FCM reports them unregistered | P1 |
| PUSH-6 | "Room expires soon" notification before deletion | P2 |

---

## 5. Sync Design

### 5.1 Principle
Audio is never streamed between devices. Every client loads the same YouTube video and synchronizes **state**.

### 5.2 Playback State
```
room_playback
  room_id      uuid (pk, fk -> rooms)
  video_id     text
  duration_ms  integer
  is_playing   boolean
  position_ms  integer    -- position at the time of the update
  updated_at   timestamptz default now()   -- set by the database
  updated_by   uuid
  version      integer    -- incremented on every write; stale writes are rejected
  queue_item_id uuid      -- current queue item; null when the song was set by a pasted link
```
Clients receive changes through Supabase Realtime (Postgres Changes on this table).

### 5.3 Clock Offset
Supabase does not provide a built-in server clock offset, so the app measures it:
1. Call an RPC `get_server_time()` that returns `now()`.
2. Record local time before (`t0`) and after (`t1`) the call.
3. `offset = serverTime - (t0 + (t1 - t0) / 2)`.
4. Repeat on room join and every few minutes; keep the lowest-latency sample.

### 5.4 Algorithm
1. A control action writes a new row state; `updated_at` comes from the database.
2. On any change, each client computes:
   - `serverNow = localNow + offset`
   - `target = position_ms + (is_playing ? serverNow - updated_at : 0)`
3. Clamp `target` to `duration_ms`. If it has passed the end, treat the song as ended.
4. If `|currentPosition - target| > 1500 ms`, seek to `target`.
5. Apply play or pause.
6. If `updated_by` is the local user, skip applying to avoid feedback loops.

### 5.5 Member Leaves or Returns
| Case | Handling |
|---|---|
| Member leaves or closes the app | Their player stops; room playback is unaffected |
| Any member controls playback | No host dependency; last write wins |
| Member returns | Fetch playback row, compute target, seek and resume |
| Song ended while away | Advance the queue, or show the ended state |
| Everyone left | On the next join, do not auto-play; show last song with a Play button |
| Stale "playing" state from a killed app | Clamped by `duration_ms`; the empty-room rule prevents phantom playback |

### 5.6 Other Edge Cases
| Case | Handling |
|---|---|
| Client briefly offline | Re-read state and resync on reconnect |
| Video unavailable or not embeddable | Show an error and skip to the next queued song |
| Autoplay blocked | "Tap to join the music" button |
| Buffering on one device | Drift correction resyncs |


### 5.7 Multi-Room Behavior
A device has one audio player, so it can listen to only one room at a time. The room being chatted in and the room being listened to are tracked separately.

| Case | Handling |
|---|---|
| Open music in a second room while listening | Ask "Switch to this room's music?"; on confirm, stop the old player and sync to the new room |
| Open a second room only to chat | Current music keeps playing; second room shows a "Join music" button |
| Mini player | Always shows the listening room; pause or jump back from any screen |
| Rooms list | "Listening" badge on one room; others show current song (single fetch) |
| Realtime subscriptions | Only the listening room and the open room; keeps usage inside free limits |
| Listening room deleted | Player stops and shows "room ended" |
| Switching rooms | Presence changes from "listening" to "in room" for the old room |
| Same account, two devices | `listening_sessions` row is overwritten by the newest device; the older device sees the change and stops |
| Listening with the room closed | Counts as activity for room expiry (heartbeat) |

---

## 6. Offline and Delivery Design

Chat is local-first, in the WhatsApp style (decision 27). Each device keeps its own message history, and the server is a relay. The server holds a message only until every member who had joined when it was sent has received it, and never longer than 7 days.

### 6.1 Sending (Offline Outbox)
1. On send, create the message locally with a client-generated UUID and show it immediately with a clock icon.
2. Persist it in the local database (drift) with status `pending`.
3. Insert it on the server using the UUID as the primary key, with "on conflict do nothing" so retries never duplicate.
4. On success, mark `sent` and store the server `created_at`.
5. On failure, keep it in the outbox and retry with exponential backoff, and also when connectivity returns or the app launches.
6. After repeated failures, mark `failed` and show a retry action.

### 6.2 Receiving, Acknowledging, and Reading
1. Each message gets one receipt per member who had joined when it was sent. The sender's receipt is marked read at once.
2. A device stores each message it receives and acknowledges delivery to the server.
3. When a message is shown on screen, the device marks it read. Reads are batched.
4. The server removes a message when every member has acknowledged it (no timer), when its timer ends (timer messages), or after 7 days, whichever applies first.

### 6.3 Cases
| Case | Behavior |
|---|---|
| Internet lost mid-send | Message stays in the outbox, sent on reconnect |
| App killed before the send completes | Outbox is on disk; sends on next launch |
| Phone switched off | Same; sent when the app next opens with a connection |
| Member offline for a long time | Undelivered messages wait on the server for up to 7 days, then are gone for that member |
| Duplicate retries | Prevented by UUID primary key |
| Member joins a room later | Sees only messages sent after joining (decision B) |
| Reinstall or new phone | Local history is lost; no server copy in the MVP (decision C) |

### 6.4 Catch-Up
- Realtime does not replay missed events. On reconnect or app open, the device asks the server for messages it has not acknowledged yet, stores them, and acknowledges them.
- If the recipient's phone is off, FCM holds the push until the device is online; the app also catches up from the server.

---

## 7. Disappearing Messages and Room Lifecycle

### 7.1 Per-Message Expiry (Disappearing Messages)
- Room setting `message_ttl`: off, 1 hour, 24 hours, 7 days. Any member can change it. Changes apply to new messages only.
- Each message copies the room's `message_ttl` on insert, so clients cannot change it.
- The timer starts when **every member who received the message has read it** (decision A). A database trigger then sets `messages.expires_at = now() + ttl`.
- Clients hide a message once its `expires_at` has passed, and delete it from the local database on launch and while the room is open.
- A `pg_cron` job deletes expired messages every minute.
- A message that some member never reads has no `expires_at`. The server copy is removed after 7 days. Devices keep their copy until the room is deleted (24 hours after last activity).
- Uploaded media (later versions) must also be removed from Storage when its message is removed, because deleting a row does not delete the file.

**Limitations (disclosed to users):** screenshots cannot be prevented. A timer starts only after everyone has read a message, so a message that someone never opens is kept until the room is deleted.

### 7.2 Room Auto-Delete After 1 Day of Inactivity
- `rooms.last_activity_at` is updated by:
  - a new message,
  - a playback state change,
  - a member having the room open or listening to it: the app sends a presence ping every 30 seconds, and the database bumps `last_activity_at` at most once every 5 minutes.
- A `pg_cron` job (hourly) deletes rooms where `last_activity_at < now() - interval '24 hours'`.
- Cascading deletes remove members, messages, playback, and queue items; a storage cleanup removes media.
- Optional warning push roughly 4 hours before deletion (PUSH-6).
- Expired room codes show a clear "this room no longer exists" message.

---

## 8. Song Search Design

| Layer | Purpose | Cost |
|---|---|---|
| 1. Room history | "Recently played in this room" | Free |
| 2. `search_cache` table (Supabase) | Reuse results for repeated queries | Free |
| 3. YouTube Data API `search.list` | Primary search | 100 quota units per call (default 10,000 units per day) |
| 4. YouTube `videos.list` | Pasted links, trending music, embeddability check | About 1 unit |

Rules:
- Search on submit or with a long debounce, never per keystroke.
- Normalize queries (lowercase, trimmed) before the cache lookup.
- The cache is global: one user's search benefits every other user.
- Search runs through a server-side function so the YouTube API key never ships in the app.
- Each user has a daily search cap (for example 20, adjustable) tracked in `search_usage`, so one user cannot exhaust the shared quota. Cached results do not count toward the cap.
- When a user hits the cap, show a friendly message and keep paste-a-link and room history available.
- Optionally pre-seed the cache with popular songs and refresh "trending music" once a day (about 1 unit).
- If the daily quota runs out, search shows cached and room-history results only, and paste-a-link keeps working.
- Keep "paste a link" as a low-cost path (about 1 quota unit per link, from `videos.list`).

---

## 9. Data Model

```
profiles          (id uuid pk = auth.users.id, name, created_at)
rooms             (id uuid pk, code text unique, created_by, message_ttl, last_activity_at, expiry_warned, created_at)
room_members      (room_id, user_id, joined_at, muted, last_seen_at)   pk(room_id, user_id)
messages          (id uuid pk [client generated], room_id, user_id, text, media_path,
                   created_at default now(), ttl, expires_at)
message_receipts  (message_id, user_id, delivered_at, read_at)   pk(message_id, user_id)
room_playback     (see section 5.2)
room_queue        (id, room_id, video_id, title, thumbnail, added_by, position)
device_tokens     (user_id, token, platform, updated_at)
listening_sessions (user_id pk, room_id, device_id, updated_at)   -- which room/device is currently listening
search_cache      (query_key text pk, results jsonb, fetched_at)
search_usage      (user_id, day, count)     pk(user_id, day)   -- per-user daily search cap
join_attempts     (user_id, at, success)                      -- join rate limiting
```

### Security (Row Level Security)
- All tables require an authenticated user.
- Room data (messages, playback, queue, members) is readable and writable only by members of that room.
- Users can insert messages only as themselves.
- Message length validated by a check constraint.
- Join goes through an RPC that enforces the member cap and rate limit.

---

## 10. Screens and Navigation

| Screen | Purpose |
|---|---|
| Welcome / Name | Enter display name, anonymous sign-in |
| Rooms List | Create room, join by code, list joined rooms |
| Room | Chat list, message input, mini player bar, online indicators |
| Full Player | Now playing, timeline slider, play/pause, search, queue |
| Room Settings | Disappearing messages, mute, members, leave |

**Flow:** Welcome → Rooms List → Room → (expand) Full Player

### UI Direction
- Modern look with translucent glass-style surfaces on the mini player bar and input area.
- Mini player docked above the message input; tapping expands to the full player.
- Dark and light themes.
- Message status icons (clock, tick, retry) and a clear "disappearing messages on" indicator.

---

## 11. Technical Architecture

| Layer | Choice |
|---|---|
| Framework | Flutter (stable) |
| State management | Riverpod |
| Backend | `supabase_flutter` (Auth, Postgres, Realtime, Storage) |
| Server logic | Supabase Edge Functions and database functions |
| Scheduling | `pg_cron` (message expiry, room deletion) |
| Push | `firebase_core`, `firebase_messaging`, `flutter_local_notifications` |
| Player | `youtube_player_iframe` |
| Local storage | drift or sqflite (outbox and message cache) |
| Connectivity | `connectivity_plus` |
| Routing | `go_router` |

### Zero-Cost Plan
The whole project is designed to run on free tiers.

| Component | Free allowance used | Notes |
|---|---|---|
| Flutter and packages | Free | Open source |
| Supabase (Auth, Postgres, Realtime, Edge Functions, pg_cron) | Free plan | See limits in the risks table; keep-alive request prevents the 7-day pause |
| FCM (push) | Free | Only Firebase product used |
| YouTube Data API | Default daily quota | Protected by the global cache |
| YouTube iframe player | Free | Official embed only |
| Keep-alive scheduler | Free CI cron (for example a scheduled GitHub Actions workflow) | Pings the API once a day |

Not free, and outside the zero-cost scope: Google Play registration (one-time fee) and the Apple Developer Program (annual fee). iOS distribution and iOS push (APNs) require the Apple program; Android can be tested and shared free via APK.

Usage rules to stay within free limits:
- No media uploads in the MVP (1 GB storage cap); text chat only.
- Playback state is written only on control actions, never on a timer.
- Presence and heartbeat updates are throttled.
- Room auto-delete and message expiry keep the database small.

### Push Flow
Message insert → database webhook → Edge Function → look up recipients' tokens (exclude sender and present members, respect mute) → FCM HTTP v1 → device.
iOS requires an APNs key configured in Firebase.

### Project Structure
```
lib/
  main.dart
  core/            // theme, constants, utils
  features/
    auth/
    rooms/
    chat/          // outbox, repository, UI
    music/         // player, sync, search, queue
    notifications/
  services/        // supabase, clock offset, local db
  models/
supabase/
  migrations/
  functions/       // send-push, cleanup
```

---

## 12. Non-Functional Requirements

| Category | Requirement |
|---|---|
| Latency | Message delivery under 1 second on a normal connection |
| Sync accuracy | Playback drift under 1.5 seconds |
| Reliability | No lost messages; automatic recovery after reconnect |
| Performance | 60 fps chat scrolling with 500+ messages |
| Privacy | Anonymous accounts; minimal personal data; automatic data deletion |
| Compliance | Official YouTube player only; no audio extraction |
| Compatibility | Android 8+, iOS 14+ |

---

## 13. Success Metrics

| Metric | Target |
|---|---|
| Install to first message | Under 60 seconds |
| Median sync drift | Under 1 second |
| Message delivery success (including retries) | Above 99.5% |
| Rooms with music played | Above 50% |
| Day-7 retention | Above 20% |
| Crash-free sessions | Above 99% |

---

## 14. Milestones

| Phase | Scope | Estimate |
|---|---|---|
| 0 | Project setup, Supabase schema, theme | 3 days |
| 1 | Anonymous auth, name entry, create and join rooms | 3 days |
| 2 | Real-time chat, offline outbox, catch-up and acknowledgements | 5 days |
| 3 | YouTube player, playback state writes | 3 days |
| 4 | Clock offset, sync listener, return and empty-room handling | 4 days |
| 5 | FCM push through Edge Function | 3 days |
| 6 | Search with cache, queue | 4 days |
| 7 | Disappearing messages, room auto-delete, storage cleanup | 3 days |
| 8 | Security rules, rate limits, polish, testing | 5 days |
| 9 | Beta release | — |

---

## 15. Risks and Mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Background audio: YouTube iframe generally stops when the app is backgrounded or the screen locks | Core listening experience breaks | Validate early in a prototype; communicate the limitation; evaluate alternatives (licensed SDKs need premium accounts) |
| Clock differences between devices | Out-of-sync playback | Measured server offset with periodic refresh |
| YouTube quota exhausted | New searches stop | Global cache, room history, paste-link fallback, request a free quota extension from Google |
| Supabase free project pauses after 7 days of inactivity | Whole backend goes offline | Scheduled daily keep-alive request; upgrade before real launch |
| Free-tier limits (200 realtime connections, 2M realtime messages per month, 500 MB database, 1 GB storage) | Throttling if usage grows | Room auto-delete keeps data small; write playback only on control actions; no media uploads in MVP; monitor usage |
| 6-digit code guessing | Unauthorized room access | Rate limiting, member cap, optionally longer codes |
| Anonymous accounts lost on reinstall | Lost rooms and identity | Optional account linking (AUTH-4) |
| Realtime missed events | Missing messages | Catch-up on reconnect, with acknowledged delivery |
| Storage orphan files | Cost, privacy | Cleanup job removes media with messages and rooms |
| Abuse or spam in rooms | Poor experience | Member cap, report and block; member removal deferred (no owner role in MVP) |
| Supabase plan limits (connections, messages) | Throttling at scale | Monitor usage; review plan limits before launch |

---

## 16. Future Scope

- Typing indicators and active status
- Reply to messages and emoji reactions
- Image and media sharing, voice messages
- Wallpapers and profile photos
- Read receipts shown in the UI (receipts are already stored for disappearing messages)
- Host-only control mode
- End-to-end encryption

---

## 17. Open Questions

1. **Resolved:** any member can control playback. No host-only mode in the MVP.
2. **Resolved:** disappearing timers start when every member has read the message (decision A).
3. **Resolved:** a 6-digit code is sufficient for the MVP.
4. **Resolved:** losing background audio is acceptable and not a launch blocker. The room keeps playing for other members, and a returning member resyncs to the live position.

---

## 18. Edge Case Catalog

### 18.1 Music
| Case | Handling | Priority |
|---|---|---|
| Two members control at the same moment | `version` counter; a write succeeds only against the latest version, otherwise re-read and re-apply | P1 |
| Dragging the seek slider | Write only on release, never during the drag | P0 |
| Phone call or another app takes audio focus | Pause locally without changing room state; resync on return | P0 |
| Member wants to pause for themselves | "Listening along" toggle (MUS-20) | P0 |
| Several clients detect the song ending | Atomic advance RPC with the expected queue item; others ignore a duplicate | P0 |
| Video unavailable for one member only (region or age restriction) | That member sees "unavailable for you"; the room is not skipped; embeddability checked up front | P0 |
| Live streams | Rejected when picking a song (no fixed duration) | P1 |
| Ads in the embedded player for some members | Drift correction resyncs after the ad | P1 |
| Bluetooth or speaker output latency | Accepted; optional manual offset slider | P2 |
| Poor clock-offset sample (high round-trip time) | Discard samples above 1 second; keep the best | P1 |
| App returns from background | Resubscribe, re-measure offset, resync | P0 |

### 18.2 Chat and Outbox
| Case | Handling | Priority |
|---|---|---|
| Permanent send error (room deleted or expired, removed from room, permission denied) | Stop retrying, mark failed with the reason, offer delete; retry only for network and server errors | P0 |
| Session expired while offline | Refresh the token on reconnect before flushing the outbox | P0 |
| Realtime subscription dropped in the background | Resubscribe and catch up on resume | P0 |
| Member never reads a disappearing message | Timer never starts; server copy removed after 7 days; device keeps it until the room is deleted (disclosed) | P1 |
| Member joins after a message was sent | Does not receive it (no-history rule) | P0 |
| Reinstall or new phone | Local history is lost; no server copy in the MVP (disclosed) | P1 |
| Member offline for more than 7 days | Undelivered messages are gone for that member | P1 |
| Disappearing-message setting changed | Applies to new messages only; a system message announces the change | P1 |
| Push preview stays on the lock screen after the message expires | Option to hide previews; generic text in disappearing-message rooms | P1 |
| Notification tapped while the app is closed | Deep link to the correct room | P1 |
| Some Android phones delay pushes with aggressive battery managers | In-app prompt to exempt the app; catch-up on open | P2 |
| Spam or rapid sending | Client throttle plus server rate limit | P1 |

### 18.3 Rooms
| Case | Handling | Priority |
|---|---|---|
| Two people take the last seat at once | Atomic join RPC with a row lock | P0 |
| Room code collision on creation | Regenerate on unique violation | P0 |
| Owner leaves | No owner role in the MVP (decision D). Leaving removes membership; the last member leaving deletes the room | P1 |
| Same user on two devices | One membership; presence counts unique users | P1 |
| Removed member tries to rejoin with the code | Per-room block list | P2 |
| Reinstall as anonymous user | New identity; prompt account linking | P2 |
| Display name changes | Messages show the current profile name (joined by user id) | P2 |
| Room deleted while a member is viewing it | "Room ended" screen; local cache purged | P0 |

### 18.4 System
| Case | Handling | Priority |
|---|---|---|
| Free backend project paused | "Service unavailable" banner instead of an endless spinner; outbox keeps messages | P0 |
| Old app version after a schema change | Minimum supported version check with an update prompt | P2 |
| Different time zones | Timestamps displayed in the viewer's local time | P2 |
