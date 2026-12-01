# Logic Reference — Jamify

**Companion to:** `prd.md` (v2.4), `architecture.md`, `phases.md`
**Purpose:** the exact rules the app and backend follow: decision tables, algorithms, constants, and invariants. When code and this document disagree, fix one of them immediately; do not let them drift.

Values marked **(default)** are proposed starting points to be tuned during testing.

---

## 1. Constants

| Name | Value | Used for |
|---|---|---|
| `DRIFT_SEEK_MS` | 1500 | Seek when playing position differs from target by more than this |
| `PAUSED_TOLERANCE_MS` | 1000 | Seek when paused and displayed position differs by more than this |
| `SEEK_COOLDOWN_MS` | 3000 | Ignore drift checks after a correction, so buffering cannot cause seek loops |
| `DRIFT_CHECK_INTERVAL_S` | 3 | Periodic drift check while playing |
| `END_MARGIN_MS` | 500 | Treat the song as ended when target is within this of the duration |
| `RTT_MAX_MS` | 1000 | Discard clock samples with a round trip longer than this |
| `OFFSET_REFRESH_MIN` | 5 | Re-measure server clock offset while listening |
| `OFFSET_SAMPLES_KEPT` | 5 | Recent samples considered for the best offset |
| `OFFSET_SAMPLE_MAX_AGE_MIN` | 10 | Older samples are dropped |
| `PRESENCE_PING_S` | 30 | `mark_present` frequency while a room is open or listened to |
| `PRESENCE_FRESH_S` | 45 | A member counts as present if `last_seen_at` is newer than this |
| `ACTIVITY_THROTTLE_MIN` | 5 | Database only bumps `last_activity_at` if it is older than this |
| `ROOM_IDLE_HOURS` | 24 | Rooms idle longer than this are deleted |
| `MEMBER_CAP` | 8 | Maximum members per room |
| `MESSAGE_MAX_CHARS` | 1000 | Maximum message length |
| `NAME_MIN` / `NAME_MAX` | 2 / 24 | Display name length |
| `CHAT_PAGE` | 50 | Messages shown per page from the local database |
| `CATCHUP_PAGE` | 200 | Messages per catch-up request |
| `BACKOFF_STEPS_S` | 2, 4, 8, 16, 32, 60 | Outbox retry delays; 60 s is the cap, with about 20% random jitter |
| `CLIENT_SEND_RATE` | 5 messages per 5 s | Client-side send throttle |
| `SERVER_SEND_RATE` | 30 messages per minute per user **(default)** | Server-side limit |
| `JOIN_FAIL_LIMIT` | 5 failed joins per 10 min, then 10 min lock **(default)** | Code-guessing protection |
| `SEARCH_DAILY_CAP` | 20 uncached searches per user per day **(default)** | Protects shared YouTube quota |
| `SEARCH_CACHE_TTL_DAYS` | 30 | Cached search lifetime |
| `SEARCH_RESULTS` | 10 | Results returned per search |
| `SONG_MAX_MIN` | 240 **(default)** | Longest allowed song |
| `TTL_OPTIONS` | off, 1 h, 24 h, 7 d | Disappearing message choices |

---

## 2. Schema Additions Required by This Document

The rules below need the following fields and tables. They are now reflected in `architecture.md` section 6 and the `prd.md` data model, and must be included in the migrations:

| Addition | Why |
|---|---|
| `room_playback.queue_item_id uuid null` | Identifies the current queue item so `advance_queue` can compare-and-set |
| `room_members.last_seen_at timestamptz` | Presence freshness for push suppression and "is anyone else here" |
| RPC `mark_present(room)` | Updates `last_seen_at`; also throttled bump of `rooms.last_activity_at` |
| `join_attempts(user_id, at, success)` | Join rate limiting |
| Optional `rooms.expiry_warned boolean` | Send the expiry warning push once |
| `messages.ttl` and `message_receipts` table | Read-based disappearing timers, delivery acknowledgements, and server purge (decisions 27 and A) |

---

## 3. Identity and Session Logic

1. On first launch: sign in anonymously. If offline, show "Connect to the internet to get started" with a retry; nothing else is possible yet.
2. After sign-in, if no `profiles` row exists, show the name screen. Validation:
   - Trim whitespace; collapse internal runs of spaces.
   - Length between `NAME_MIN` and `NAME_MAX` characters; no control characters.
   - Duplicate names are allowed; identity is the user id.
3. Names shown in the UI come from `profiles` joined by `user_id` (cached locally in a `profiles_cache` table), so a rename updates old messages too.
4. The session persists across restarts. Before flushing the outbox or making any write after a long offline period, ensure the access token is valid; refresh it first if it has expired.
5. If the refresh fails with an auth error that cannot be recovered, keep local data, show "Please sign in again", and do not delete the outbox.

---

## 4. Room Logic

### 4.1 Creating a Room (`create_room`)
1. Generate a random 6-digit code using a secure random source; leading zeros are allowed.
2. Insert the room. On unique violation, regenerate and retry up to 5 times, then return an error.
3. In one transaction: insert the creator into `room_members`, create the `room_playback` row (version 0, no video, not playing), set `last_activity_at = now()`.
4. Codes of deleted rooms may be reused. With short-lived rooms and a small number of active codes, collisions with stale codes are rare and accepted.

### 4.2 Joining a Room (`join_room(code)`)
Order of checks:
1. If the user is locked out (`JOIN_FAIL_LIMIT` exceeded), reject with a "try again later" message and do not look up the code.
2. Look up the room by code. If none, record a failed attempt and return "Invalid or expired code".
3. Lock the room row (`select ... for update`).
4. If the user is already a member, return success (idempotent).
5. If member count is at `MEMBER_CAP`, return "Room is full".
6. Insert the member, bump `last_activity_at`, record a successful attempt, return the room.

The row lock guarantees two simultaneous joins cannot both take the last seat.

### 4.3 Leaving a Room (`leave_room`)
1. Remove the member row. If this device's listening session points to the room, clear it.
2. If the leaver was the last member, delete the room immediately (do not wait 24 hours).
3. There is no owner role in the MVP (decision D). `rooms.created_by` is kept for display only.
4. Rejoining later with the code is allowed and creates a new membership. It is a new join, so the member sees only messages sent after the rejoin (decision B).

### 4.4 Room Activity and Deletion
Events that count as activity (set `last_activity_at = now()`):

| Event | Where it happens |
|---|---|
| New message | Insert trigger |
| Playback change | Inside `set_playback`, `advance_queue` |
| Join | Inside `join_room` |
| Queue add | Inside `enqueue_song` |
| A member has the room open or is listening | `mark_present`, throttled by the database to one bump per `ACTIVITY_THROTTLE_MIN` |

An hourly job deletes rooms where `last_activity_at < now() - ROOM_IDLE_HOURS`. Deleting a room cascades to members, messages, playback, and queue rows.

Optional warning: when a room's `last_activity_at` is older than 20 hours and `expiry_warned` is false, send one push ("This room will be deleted in about 4 hours") and set the flag. Any new activity resets the flag to false.

### 4.5 When a Room Is Deleted While Open
Detected by: a failed fetch, a failed membership check on resume, or a failed write.
1. Stop the player if the room is the listening room.
2. Show the "Room ended" screen.
3. Delete the room's local messages and cached data.
4. Remove it from the rooms list.
5. Pending outbox messages for that room are marked failed with reason "room ended" and are not retried.

---

## 5. Chat Logic

### 5.1 Validation (before creating a message)
- Trim leading and trailing whitespace; normalize line breaks.
- Reject if empty after trimming.
- Reject if longer than `MESSAGE_MAX_CHARS` (counted in characters, not bytes).
- Client throttle: at most `CLIENT_SEND_RATE`; the send button is disabled briefly when exceeded.

### 5.2 Message States
```
pending  ──(worker picks up)──▶ sending ──(success)──▶ sent
   ▲                               │
   └──(retryable failure)──────────┤
                                   └──(permanent failure)──▶ failed
failed ──(user taps retry)──▶ pending
```

### 5.3 Outbox Rules
1. Creating a message: generate a UUID, insert into `local_messages` as `pending` with `created_local_at`. It appears in the chat immediately.
2. One worker processes pending messages. **Within a room, messages are sent in the order they were created.** If the oldest pending message fails with a retryable error, later messages in that room wait (head-of-line blocking) so order is preserved. Other rooms are unaffected.
3. A message that fails permanently is marked `failed` and the worker moves on to the next message; it does not block the queue.
4. The worker runs on: app start, resume, connectivity regained, a message added, a retry timer firing, and a user tapping retry.
5. Sending uses an insert with `on conflict (id) do nothing`, so a retry after an unknown outcome (for example, the response was lost) cannot create a duplicate.
6. After a successful insert, store `server_created_at` from the returned row. `expires_at` is set later by the server and arrives through sync.

### 5.4 Error Classification
| Error | Class | Action |
|---|---|---|
| No connection, timeout, DNS failure | Retryable | Keep `pending`; backoff |
| HTTP 5xx | Retryable | Backoff |
| HTTP 429 (rate limited) | Retryable | Wait at least the server-provided delay, otherwise the next backoff step |
| HTTP 401 or expired token | Recoverable | Refresh the session once, then retry; if refresh fails, keep `pending` and show "Please sign in again" |
| HTTP 403 (not a member, removed from room) | Permanent | `failed`, reason "You are no longer in this room" |
| HTTP 404 or foreign-key violation (room gone) | Permanent | `failed`, reason "This room no longer exists" |
| Check-constraint violation (length) | Permanent | `failed`, reason "Message could not be sent" |
| Unknown 4xx | Permanent | `failed` with a generic reason |

### 5.5 Backoff
- Delay for attempt `n` = `BACKOFF_STEPS_S[min(n, last)]` plus or minus 20% jitter.
- A connectivity change resets the delay and triggers an immediate attempt.
- After 5 consecutive retryable failures, show the retry icon on the message, but keep retrying on the triggers above. The message stays `pending` (not `failed`) until a permanent error or the user deletes it.

### 5.6 Ordering
Display order for a room:
1. Sent messages, by `server_created_at` ascending (ties broken by `id`).
2. Pending and failed messages after the last sent message, by `created_local_at`.

Device clocks never affect the order of sent messages. A message that was pending may jump to its server position when it is sent; that is accepted behavior.

### 5.7 Receiving, Acknowledging, and Catch-Up
- **Live:** a Realtime insert is upserted into `local_messages` by `id`. If it matches a local pending message (ours), it becomes `sent`. The device then acknowledges delivery (`ack_messages`).
- **Catch-up** runs on: room open, app resume, connectivity regained, and after a Realtime re-subscribe.
  1. Call `undelivered_messages(room)`: messages with a receipt for this user whose `delivered_at` is empty.
  2. Upsert the results by `id`, acknowledge them, and repeat until the server returns nothing.
  3. Messages sent before this member joined are never returned (decision B).
- **Read marks:** when a message is shown, its id is queued. The queue flushes through `mark_read` in batches, at most once every few seconds, and again when the app goes to the background.
- Realtime is a speed-up only; catch-up guarantees completeness. A message leaves the server only after every member has acknowledged it, its timer has ended, or 7 days have passed, so a device that was offline can still receive it.
- **History is local.** Opening a room shows what the device has stored. There is no server pagination in the MVP.

### 5.8 Expiry on the Client
- A message is visible only if `expires_at` is null or `expires_at > serverNow` (using the clock offset). `expires_at` stays null until every member has read the message.
- On app start and room open, delete local rows with `expires_at <= serverNow`.
- While a room is open, schedule a timer for the next soonest expiry among visible messages and remove it when it fires.
- Messages with no timer (`ttl` null) stay on the device until the room is deleted.
- Pending messages have no `expires_at` until sent; they never expire locally.

---

## 6. Clock Offset Logic

1. Measure: record local time `t0`, call `get_server_time()`, record `t1`. `rtt = t1 - t0`. Server time is assumed to correspond to the midpoint: `sample = serverMs - (t0 + rtt / 2)`.
2. Discard the sample if `rtt > RTT_MAX_MS`.
3. Keep up to `OFFSET_SAMPLES_KEPT` recent samples, dropping any older than `OFFSET_SAMPLE_MAX_AGE_MIN`.
4. The current offset is the sample with the **lowest rtt** among those kept.
5. Measure on: entering a listening room, app resume, and every `OFFSET_REFRESH_MIN` while listening.
6. If measurement fails repeatedly, keep using the last good offset. If no sample has ever succeeded, use offset 0 and rely on drift checks; do not block playback.
7. `serverNowMs = localNowMs + offset`.

**Worked example:** `t0 = 1000`, `t1 = 1160`, `serverMs = 51090`. `rtt = 160`, midpoint `= 1080`, `offset = 51090 - 1080 = 50010`. At local time 2000, `serverNowMs = 52010`.

---

## 7. Playback Logic

### 7.1 State Fields
`video_id`, `queue_item_id`, `duration_ms`, `is_playing`, `position_ms` (position at the moment of the write), `updated_at` (server time of the write), `updated_by`, `version`.

### 7.2 Target Position
```
target(p):
  elapsed = p.is_playing ? serverNowMs - p.updated_at_ms : 0
  return min(p.position_ms + elapsed, p.duration_ms)
```
Worked example: `position_ms = 60000`, `updated_at = 1000000`, `serverNowMs = 1012500` → `elapsed = 12500`, `target = 72500`. If the local player is at 70800, drift is 1700 ms, which is more than 1500, so seek to 72500. If the local player is at 72000, drift is 500 ms, so do nothing.

### 7.3 Writing Playback (Control Actions)
Control actions: play, pause, change song, skip, seek (on slider release only).

```
write(action):
  expected = lastKnownVersion(room)
  result = rpc.set_playback(room, video, isPlaying, positionMs, expected)
  applyState(result)          // either our write, or the current state if ours was stale
```
- `position_ms` sent is the player's current position (for play, pause, seek) or 0 (for a new song).
- If the server returns a state with a different `version` than `expected + 1`, our write lost. Apply the returned state and do not retry. The user sees the room's actual state.
- Control buttons act on the room. Local-only changes are the "Listening along" switch and audio focus (section 7.7).

### 7.4 Applying Incoming State
```
applyState(p):
  if p.version <= lastAppliedVersion: return          // stale or duplicate
  lastAppliedVersion = p.version
  if p.updated_by == me and p.version == myLastWrittenVersion: return   // own echo

  if not following: remember p; return                 // local pause (7.7)

  if p.video_id != currentVideo:
      load(p.video_id)
      when player is ready: recompute target(p) NOW (loading takes time), then seek/play
      return

  t = target(p)
  if t >= p.duration_ms - END_MARGIN_MS: handleEnded(p); return

  if p.is_playing:
      if |player.position - t| > DRIFT_SEEK_MS and not inCooldown: seek(t); startCooldown()
      ensure playing
  else:
      if |player.position - p.position_ms| > PAUSED_TOLERANCE_MS: seek(p.position_ms)
      ensure paused
```

### 7.5 Periodic Drift Check
While playing and following, every `DRIFT_CHECK_INTERVAL_S` recompute `target` from the latest known state and apply the same seek rule. This heals buffering stalls and ad breaks. After any correction, `SEEK_COOLDOWN_MS` suppresses further corrections so the player has time to settle. Do not adjust playback speed; seeking only.

### 7.6 Song End and Queue Advance
```
handleEnded(p):
  if queue has a next item after p.queue_item_id:
      rpc.advance_queue(room, expected_queue_id = p.queue_item_id)
  else:
      rpc.set_playback(room, p.video_id, is_playing=false, position=p.duration_ms, expected = p.version)
```
Every client that detects the end calls this. The expected id or version makes it a compare-and-set, so exactly one call wins and the others receive the new state and apply it. `advance_queue` sets the next item as current, `position_ms = 0`, `is_playing = true`, increments `version`, and updates `updated_at = now()`.

### 7.7 Following vs Not Following (Local Pause)
The player has a local flag `following`.

| Event | Effect |
|---|---|
| User turns "Listening along" off | `following = false`; local player pauses; room is unaffected |
| User turns it back on | `following = true`; resync using the latest remembered state |
| Transient audio focus loss (phone call, notification sound) | Pause locally, remember `autoResume`; on focus regained: resync, and play only if the room `is_playing` |
| Permanent audio focus loss (another music app took over) | `following = false` until the user rejoins |
| App goes to background and the OS pauses the player | Treated as local pause; on resume, resync |
| User taps the main play/pause button while `following = true` | Control action; writes to the room |
| User taps play while `following = false` | Rejoins (sets `following = true`, resyncs); does not write |

Device volume and mute are always local.

### 7.8 Video Errors
| Player error | Meaning | Handling |
|---|---|---|
| Invalid parameter | Bad video id | Reject when the user picks it; never reaches the room |
| 100 | Not found or private | State `unavailable` for this user |
| 101, 150 | Embedding not allowed | State `unavailable` for this user |
| Other playback error | | Retry load once, then `unavailable` |

`unavailable` is local: the room is not skipped, and other members keep playing. The user sees "Unavailable for you" with a "Skip for me" option that only affects their device until the next room state change. Embeddability is checked server-side before a song can be selected, so this should be rare.

### 7.9 Late Join, Return, and Empty Room
When a member starts listening to a room (join, return, or switch):
1. Fetch the playback row and measure the clock offset (in parallel).
2. Determine whether anyone else is listening: other members whose presence payload says `listening = true` and who are fresh (`last_seen_at` within `PRESENCE_FRESH_S`).
3. **Someone else is listening:** apply the state normally, following section 7.4; the member lands at the live position.
4. **Nobody else is listening:** do not start playback. Show the current song paused at the stored `position_ms`, with a Play button. Pressing Play writes `is_playing = true` at that position.
5. If the song has already ended per the target calculation, show it as ended (or advance the queue if there is a next item and someone else is listening).

When a member stops listening cleanly (leaves the room, switches rooms, or turns off sharing) and is the last listener, they write a pause at the player's current position first (best effort). If the app is killed, no write happens; rule 4 covers it, and the stored position may be a little behind the true position.

---

## 8. Listening Session and Multi-Room Logic

A device has one player, so it listens to at most one room at a time. The listening room and the open room are tracked separately.

| Situation | Rule |
|---|---|
| Not listening anywhere, user opens a room's music | Start listening to that room (section 7.9) |
| Listening in A, user opens room B only to chat | Music in A continues; B shows "Join music" |
| Listening in A, user taps "Join music" in B | Confirm "Switch to this room's music?" |
| Switch confirmed | 1) If last listener of A, write a pause (7.9). 2) Stop the player. 3) Call `set_listening(B, deviceId)`. 4) Update presence: A `listening=false`, B `listening=true`. 5) Load B per 7.9. |
| Same account listening on another device | That device's `listening_sessions` row is overwritten by this device; the other device sees the change and stops its player and clears its listening state |
| Listening device stops listening | Best effort: clear the session row if `device_id` still matches this device |
| A stale session row remains (device died) | Harmless: it only matters when another device starts listening, and that overwrites it. The "listening" badge in the rooms list comes from local state, not from this table |

Subscriptions: only the listening room and the open room have Realtime subscriptions. The rooms list shows each room's "now playing" from one query when the list loads.

---

## 9. Presence and Activity Logic

- **Presence channel** per subscribed room, with payload `{ user_id, device_id, listening }`. The "online" count is the number of **unique `user_id`s**, so one person on two devices counts once.
- **`mark_present(room)`** is called every `PRESENCE_PING_S` while the room is open in the foreground or is the listening room. It sets `room_members.last_seen_at = now()` and, in the same call, bumps `rooms.last_activity_at` only if it is older than `ACTIVITY_THROTTLE_MIN`.
- A member is considered **present** if `now() - last_seen_at < PRESENCE_FRESH_S`.
- App in background: stop pings; the member becomes not present after `PRESENCE_FRESH_S`.
- On leaving the room screen (but still listening), pings continue because the listening room counts as present.

---

## 10. Push Notification Logic

### 10.1 Who Receives a Push for a New Message
For each member of the room, send unless any of these is true:

| Condition | Result |
|---|---|
| The member is the sender | No push |
| The member muted the room (`muted = true`) | No push |
| The member is present (`last_seen_at` fresh) | No push |
| The member has no device tokens | No push |
| Otherwise | Push to every token of that member |

The client adds a backstop: if a push arrives while the app is in the foreground with that room open, show nothing.

### 10.2 Payload
- Title: room name or code and sender name; body: message text.
- In rooms with a message TTL, the body is generic ("New message") by default.
- Data fields: `room_id`, `message_id`. A tap opens `/room/{room_id}` and triggers catch-up.

### 10.3 Tokens
- Upload the token after sign-in and whenever it changes; upsert by `(user_id, token)`.
- Delete tokens that FCM reports as unregistered or invalid.
- Remove a user's tokens for this device when they sign out or the account is deleted.

### 10.4 Delivery Guarantees
Pushes are best effort. Chat correctness never depends on them, because catch-up (section 5.7) runs when the app opens.

---

## 11. Search Logic

### 11.1 Query Normalization
Trim, lowercase, collapse repeated spaces, and strip leading and trailing punctuation. The normalized string is the cache key. Queries shorter than 2 characters are rejected client-side.

### 11.2 Search Flow (Edge Function)
```
search(query, user):
  key = normalize(query)
  cached = search_cache[key] where fetched_at > now - SEARCH_CACHE_TTL_DAYS
  if cached: return cached.results                         // free, no cap

  if user's search_usage count today >= SEARCH_DAILY_CAP:
      return {error: "daily_cap"}                          // client shows a friendly message

  if quota flag says YouTube quota is exhausted:
      return {error: "quota_exhausted"}                    // cached and history still work

  results = youtube.search(key, maxResults ~ SEARCH_RESULTS, type=video)
  details = youtube.videos(ids)                            // duration, embeddable, live status
  keep only: embeddable, not live or upcoming, duration between 30 s and SONG_MAX_MIN
  store search_cache[key] = results; increment search_usage
  return results
```
- A quota error from YouTube sets a flag that remembers the exhaustion until the quota resets (YouTube's daily quota resets at midnight Pacific Time).
- The per-user cap counts UTC days and only counts cache misses.

### 11.3 Pasted Links
Accepted forms: standard watch URLs, short `youtu.be` URLs, URLs with extra parameters or timestamps, and mobile and music subdomain variants. Extract the 11-character video id, call `videos.list` once (about 1 quota unit), and apply the same filters. Playlist-only links are rejected with a friendly message.

### 11.4 Fallback Order When Search Is Unavailable
1. Room history ("recently played here")
2. Cached trending list (refreshed at most once per day)
3. Paste a link

---

## 12. Disappearing Messages Logic

- Room setting `message_ttl`: off, 1 hour, 24 hours, 7 days. Any member may change it (decision 26).
- On insert, the trigger copies the room's TTL into `messages.ttl`. Clients cannot set it.
- Changing the TTL affects **new messages only**. A system message announces the change ("Messages now disappear after 24 hours").
- The timer starts when every member who received the message has read it (decision A). The read-tracking trigger then sets `expires_at = now() + ttl`.
- A message that not every member reads never gets an `expires_at`. The server removes its copy after 7 days, and devices keep it until the room is deleted by the 24-hour inactivity rule. This is disclosed to users.
- A cleanup job runs every minute and deletes rows where `expires_at < now()`, as well as messages older than 7 days.
- Clients hide messages by `expires_at` (section 5.8). The server cleanup only frees space.
- Realtime DELETE events are treated as hints, never as the source of truth.
- Limits shown to users: screenshots and copies cannot be prevented, and a timer does not start until everyone has read the message.
- Media (later versions): deleting a message must also delete its Storage object.

---

## 13. Scheduled Jobs (Summary)

| Job | Schedule | Rule |
|---|---|---|
| Purge messages | Every minute | Delete messages that expired, are older than 7 days, or are delivered to every member and have no timer |
| Delete idle rooms | Hourly | Delete rooms with `last_activity_at < now() - 24 h` |
| Expiry warning (optional) | Hourly | Warn rooms idle more than 20 h once |
| Prune search cache | Daily | Delete cache entries older than 30 days |
| Prune search usage | Daily | Delete usage rows older than 7 days |
| Keep-alive (external) | Daily | Ping the backend so the free project does not pause |

---

## 14. User-Facing Messages

| Situation | Message |
|---|---|
| Invalid or expired room code | "That code isn't valid, or the room has ended." |
| Room full | "This room is full." |
| Too many failed join attempts | "Too many attempts. Try again in a few minutes." |
| Room deleted | "This room has ended." |
| Message pending offline | Clock icon; no text |
| Message failed permanently | "Couldn't send. You're no longer in this room." (or the matching reason) |
| Daily search cap | "You've used today's searches. Paste a link or pick from recent songs." |
| YouTube quota exhausted | "Search is resting for today. Paste a link or pick from recent songs." |
| Video unavailable for this user | "This song isn't available for you." with a "Skip for me" action |
| Joining an empty room | The last song, paused, with a Play button |
| Autoplay blocked | "Tap to join the music" |
| Backend unreachable or paused | "Can't reach the server. Your messages are saved and will send when it's back." |
| Disappearing messages on | A visible indicator in the room header |

---

## 15. Worked Scenarios

### 15.1 Offline Send
1. Ana is offline and sends "hello". It appears with a clock; row is `pending`.
2. She sends "are you there?". It is queued behind the first.
3. Connectivity returns: the worker sends message 1; success marks it `sent` with its server time. Message 2 then sends.
4. Realtime delivers both to Ben. If Ben was offline, his device fetches both with `undelivered_messages` on reconnect and acknowledges them. IDs prevent duplicates.

### 15.2 Simultaneous Controls
Both Ana and Ben press pause and seek at nearly the same moment, both with `expected = 7`.
1. Ana's write reaches the server first: `version` becomes 8.
2. Ben's write finds `version = 8`, not 7: no update; the server returns the current row (Ana's).
3. Ben applies Ana's state. No retry. Ben's seek is effectively overwritten, which matches "last write that arrives first wins".

### 15.3 Song Ends on Three Phones
1. All three compute `target >= duration - 500` within the same second and call `advance_queue(room, expected_queue_id = Q1)`.
2. The first call changes current item to Q2 (`version` increments).
3. The other two calls find the current item is no longer Q1 and change nothing; they receive Q2's state and load it.
4. Result: exactly one song advance.

### 15.4 Returning to a Room
1. Cara listened for 10 minutes, then left (closed the app). Ben keeps listening.
2. Cara returns 5 minutes later: fetches the row, measures offset, sees Ben is listening, computes the target from `position_ms`, `updated_at`, and the elapsed server time, loads the video if needed, seeks, and plays.
3. If the song ended while she was away and there is a next queue item, she receives the new current song from the room state.

### 15.5 Everyone Leaves
1. Ben, the last listener, closes the room cleanly. His client writes a pause at its current position.
2. Next day Ana opens the room (within 24 hours of activity): nobody else is listening, so she sees the song paused with a Play button.
3. If Ben's app was killed instead, the stored state may still say playing; rule 7.9(4) ignores that, and Ana still sees a paused Play button.

### 15.6 Switching Rooms
1. Dev listens in room A. He opens room B to chat; music continues.
2. He taps "Join music" in B and confirms.
3. If he was the last listener in A, a pause is written there; his player stops; `listening_sessions` is updated; presence flips; B's state is loaded and followed.
4. His other phone (same account) sees the session change and stops.

---

## 16. Invariants (Must Always Hold)

1. A message id is globally unique and is never reused; a retried insert never creates a second row.
2. Sent messages are ordered by server time only.
3. The server decides time, expiry, membership, ordering, and room deletion; clients cannot override them.
4. `room_playback.version` strictly increases, and a write succeeds only against the latest version.
5. A device never plays more than one room at once.
6. A client never writes playback state because of its own local pause, audio focus loss, or background state.
7. A client never writes in response to a state it only just applied (no echo loops).
8. A member can read or write a room's data only if they are a member of that room.
9. No room ever holds more than `MEMBER_CAP` members.
10. Realtime events can be lost without data loss, because catch-up and state re-reads recover everything.
11. A room with an active listener or open member is not deleted for inactivity.
12. Secrets (YouTube key, FCM credentials, service-role key) never exist in the app.
13. A server message is removed only after every member has acknowledged it, its timer has ended, or 7 days have passed.
14. A member never receives history from before they joined the room.

---

## 17. Open Logic Decisions

| # | Question | Proposed default |
|---|---|---|
| 1 | Who can change the disappearing-message setting? | Any member (decision 26) |
| 2 | Should song change by a member require confirmation from others? | No; any member can change the song |
| 3 | Is the 20-search daily cap enough or too tight? | Start at 20; tune using the cache hit rate in beta |
| 4 | Should the last listener's clean-exit pause be skipped to save writes? | Keep it; it is one write per listening session end |
| 5 | Should presence pings be lowered in battery saver mode? | Yes, double the interval if the OS reports low-power mode |
| 6 | Maximum song length of 4 hours? | Keep; long mixes are allowed, multi-hour streams excluded |
