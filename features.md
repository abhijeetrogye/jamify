# Features — Jamify

**Companion to:** `prd.md`, `architecture.md`, `logic.md`, `phases.md`, `ux.md`, `style.md`
**Last updated:** 2026-11-28
**Status:** Draft v1

This is the master list of what Jamify does and may do: what is already planned, what is proposed, and what is only an idea. It also holds the detailed specs for the WhatsApp and Instagram-style chat features (reply, reactions, pin, unsend, media, voice notes, view once).

**Important:** the proposed features and the local-first chat model below are **not yet reflected** in `prd.md`, `architecture.md`, `logic.md`, `phases.md`, or `ux.md`. They need your approval first (see section 12). When approved, those documents are updated in one pass.

---

## 1. Status Legend

| Status | Meaning |
|---|---|
| **Planned** | In the current documents and `phases.md` |
| **Proposed** | Described here, awaiting your approval |
| **Idea** | A suggestion worth considering; no spec yet |
| **Later** | Acknowledged future scope; no plan yet |

| Release | Meaning |
|---|---|
| **MVP** | The core product (Phases S, 0 to 9 in `phases.md`) |
| **MVP+** | Chat extras proposed to join the MVP as a short extra phase ("Chat+") |
| **v1.1** | The first update after beta: media features |
| **Later** | Not scheduled |

---

## 2. Release Plan at a Glance

| Release | Contents | Extra effort (solo) |
|---|---|---|
| **MVP (planned)** | Rooms, chat with offline outbox, synchronized music, search and queue, push, multi-room, disappearing messages, room auto-delete | About 36 days (as in `phases.md`) |
| **MVP+ (proposed)** | Reply, reactions, unsend, pin | About 6 days |
| **v1.1 (proposed)** | Photos and files, voice notes, view-once photos | About 10 to 11 days |
| **Later** | Typing indicators, read receipts, wallpapers, profile photos, host-only mode, end-to-end encryption, video, and ideas in section 9 | Not estimated |

---

## 3. Feature Catalog

### 3.1 Core (Planned, MVP)

| ID | Feature | Priority | Status | Source |
|---|---|---|---|---|
| F-101 | Anonymous sign-in with display name | P0 | Planned | `prd.md` AUTH |
| F-102 | Create and join rooms with a 6-digit code | P0 | Planned | `prd.md` ROOM |
| F-103 | Rooms list with last message, unread count, listening badge | P0 | Planned | `ux.md` |
| F-104 | Real-time text chat | P0 | Planned | `prd.md` CHAT |
| F-105 | Offline outbox (no lost or duplicated messages) | P0 | Planned | `logic.md` section 5 |
| F-106 | Synchronized YouTube music (play, pause, seek, song change) | P0 | Planned | `logic.md` section 7 |
| F-107 | Late join and return to the live position | P0 | Planned | `logic.md` section 7.9 |
| F-108 | Multi-room: one listening room per device | P0 | Planned | `prd.md` MUS-14 to MUS-20 |
| F-109 | Song search with global cache and per-user cap | P1 | Planned | `logic.md` section 11 |
| F-110 | Paste a YouTube link | P0 | Planned | `prd.md` MUS-2 |
| F-111 | Shared queue with atomic auto-advance | P1 | Planned | `prd.md` MUS-10, MUS-21 |
| F-112 | Push notifications (FCM) | P1 | Planned | `prd.md` PUSH |
| F-113 | Disappearing messages (off, 1 h, 24 h, 7 d) | P1 | Planned | `logic.md` section 12 |
| F-114 | Room auto-delete after 24 h idle | P1 | Planned | `logic.md` section 4.4 |
| F-115 | Presence (online members) | P1 | Planned | `logic.md` section 9 |
| F-116 | Per-room mute | P1 | Planned | `prd.md` PUSH-4 |
| F-117 | Light and dark themes with glass surfaces | P0 | Planned | `style.md` |
| F-118 | Optional account linking (email or Google) | P2 | Planned | `prd.md` AUTH-4 |

### 3.2 Chat Extras (Proposed, MVP+)

| ID | Feature | Priority | Effort | Status |
|---|---|---|---|---|
| F-201 | Reply to a message | P1 | 1 day | Proposed |
| F-202 | React to a message | P1 | 1.5 days | Proposed |
| F-203 | Unsend (delete for everyone) and delete for me | P1 | 1.5 days | Proposed |
| F-204 | Pin message | P2 | 2 days | Proposed |
| F-205 | Delivered ticks (sent, delivered) | P2 | 0.5 day | Proposed (comes with local-first acknowledgements) |
| F-206 | Search within chats (on the phone) | P2 | 1 day | Proposed (comes with local-first storage) |

### 3.3 Media Features (Proposed, v1.1)

| ID | Feature | Priority | Effort | Status |
|---|---|---|---|---|
| F-301 | Send photos (compressed) | P1 | 4 days | Proposed |
| F-302 | Send files and documents | P2 | 1.5 days | Proposed |
| F-303 | Voice notes (record, send, play) | P1 | 3 days | Proposed |
| F-304 | View-once photos | P2 | 2 days | Proposed |
| F-305 | Media viewer (zoom, swipe, save to gallery) | P1 | Included in F-301 | Proposed |

### 3.3b Later

| ID | Feature | Status |
|---|---|---|
| F-401 | Typing indicators | Later |
| F-402 | Read receipts (blue ticks) | Later |
| F-403 | Chat wallpapers and profile photos | Later |
| F-404 | Host-only control mode | Later |
| F-405 | End-to-end encryption | Later |
| F-406 | Video messages | Later |
| F-407 | Edit message (short window) | Later |
| F-408 | Forward message | Later |

---

## 4. Shared Foundation for the Chat Extras

All of the chat extras (reply, reactions, unsend, pin, view-once opened state) are small **events** attached to messages. If local-first chat is approved, they should travel through the same relay as messages: the server holds each event until every current member's phone has acknowledged it, then deletes it.

### 4.1 Event Types
| Event | Payload | Effect on each phone |
|---|---|---|
| `message` | text, optional reply target, optional media reference | Add to local history |
| `reaction_set` | target message id, emoji (or none to remove) | Update that user's reaction on the message |
| `unsend` | target message id | Replace content with a tombstone; delete local media |
| `pin_set`, `pin_clear` | target message id, expiry | Update the room's pinned list |
| `opened` | target message id (view once) | Mark as opened by that user |

### 4.2 Data Model Sketch
The sketches below assume local-first chat. Without it, the same ideas become ordinary tables that clients read directly.

```sql
-- messages: add optional reply and media columns
alter table messages
  add column reply_to_id uuid,            -- client-generated id of the quoted message
  add column kind text not null default 'text'
      check (kind in ('text','photo','file','voice')),
  add column media_path text,             -- Storage path (v1.1)
  add column media_meta jsonb,            -- size, mime, width, height, duration, waveform, blurhash
  add column view_once boolean not null default false;

-- small events attached to messages (relayed, then deleted after all acks)
create table message_events (
  id uuid primary key,                    -- client-generated (idempotent retries)
  room_id uuid not null references rooms(id) on delete cascade,
  user_id uuid not null references profiles(id),
  type text not null check (type in ('reaction_set','unsend','opened')),
  target_message_id uuid not null,
  payload jsonb,                          -- for example {"emoji":"❤️"}
  created_at timestamptz not null default now()
);

-- room-level state that new members must be able to see
create table room_pins (
  room_id uuid references rooms(id) on delete cascade,
  message_id uuid not null,
  pinned_by uuid not null,
  snapshot text,                          -- first 200 characters, or a label for media
  pinned_at timestamptz not null default now(),
  expires_at timestamptz not null,
  primary key (room_id, message_id)
);

-- acknowledgements for local-first relay
create table event_acks (
  event_id uuid not null,                 -- a message id or a message_events id
  user_id uuid not null,
  acked_at timestamptz not null default now(),
  primary key (event_id, user_id)
);
```
Row-level security follows the rule that already protects `messages`: only members of the room can read or insert, and users insert only as themselves.

### 4.3 Rules That Apply to All Events
- Events are idempotent: a retried event with the same id changes nothing the second time.
- Events can arrive out of order. The phone keeps a small "pending events" list for targets it has not received yet (for example, an unsend that arrives before its message), and applies them when the target arrives.
- Events for expired or unknown targets are ignored.
- Events go through the same offline outbox, with the same retry and error rules as messages.
- Free-tier cost: each event is delivered to each online member, so a reaction in a room of 4 costs about 3 realtime deliveries.

---

## 5. Feature Specs: Chat Extras (Proposed)

### 5.1 Reply (F-201)
**User story:** as a member, I can reply to a specific message so the conversation stays clear in a busy room.

**Behavior**
- Swipe right on a bubble, or long-press and choose **Reply**.
- The input bar shows a quote strip above the field (sender name, a one or two line snippet, a close button).
- The sent message shows the same quote inside its bubble.
- Tapping the quote scrolls to the original and highlights it briefly. If the original is not loaded, the app loads older messages until it is found; if it no longer exists, a notice appears.

**Rules**
- Only `reply_to_id` is stored, with no copy of the quoted text. The quote is rendered from the phone's own copy of the original, so unsending or disappearing the original also removes the quote content ("Original message unavailable").
- Replying to a photo or voice note shows an icon and label in the quote.
- Replying to a message that is still pending is allowed (ids are created on the phone).
- Replies to a reply quote only one level (the immediate message).
- A reply never changes the order of messages; it is a normal message in the timeline.

**Acceptance criteria**
- Reply, send, and the quote shows correctly for all members.
- Unsend the original: the quote on the reply becomes "Original message unavailable".
- Quote tap scrolls and highlights, including from a message several pages up.

### 5.2 Reactions (F-202)
**User story:** as a member, I can react to a message with an emoji without writing a new message.

**Behavior**
- Long-press shows a quick bar of six emoji (❤️ 👍 😂 😮 😢 🙏) and a **+** for the full emoji picker.
- Double-tap a message to add ❤️.
- A summary pill under the bubble shows up to three emoji and a count; tapping it lists who reacted.

**Rules**
- One reaction per person per message. Choosing a different emoji replaces it; tapping your own reaction removes it.
- Emoji are normalized with the variation selector (see `ux.md` section 10.1) so ❤️ always stays red.
- No push notification for reactions in the first version.
- Reactions on expired, unsent, or unknown messages are ignored.
- Rate limit: 10 reactions per minute per user (default).
- Reactions disappear with the message.

**Acceptance criteria**
- A reaction appears on all members' phones within about a second, and after reconnect if they were offline.
- Changing and removing a reaction works and updates the counts.
- Two people reacting at the same moment both appear.

### 5.3 Unsend / Delete (F-203)
**User story:** as a sender, I can take back a message I sent by mistake.

**Behavior**
- Long-press your own message: **Delete for me** (always available) or **Delete for everyone** (within the unsend window).
- Delete for me removes it from this phone only.
- Delete for everyone replaces the content on every phone with "This message was deleted". Its media is removed from phones and the server.

**Rules**
- Unsend window: 48 hours (default, adjustable). After that only Delete for me is offered.
- Only the sender can unsend their own message.
- If the message has not been sent yet (still pending in the outbox), unsending simply cancels it and nothing is ever sent.
- On receiving an unsend: remove content, remove local media files, clear reactions, clear any pin on it, update reply quotes to "Original message unavailable", and remove a visible notification for it where the OS allows.
- If the server still holds the original message (not yet acknowledged by everyone), its content is deleted there too.
- Honest limit (shown in the confirmation): "Delete for everyone can't undo what people already saw, saved, or screenshotted."

**Acceptance criteria**
- Unsend while a recipient is offline: when they reconnect, the message becomes a tombstone and never shows its original content.
- Unsend a pending message: it never reaches anyone.
- After the window, the option is not offered.

### 5.4 Pin Message (F-204)
**User story:** as a member, I can pin an important message (a plan, an address) so it stays easy to find.

**Behavior**
- Long-press, then **Pin**, then choose a duration (24 hours, 7 days default, 30 days).
- A slim banner at the top of the chat shows the latest pinned message with a counter (1 of 3). Tapping jumps to the message; a sheet lists all pins and lets members unpin.

**Rules**
- Any member can pin or unpin in the first version (owner-only can be added later).
- Maximum 3 pinned messages per room. Pinning a fourth asks which to replace.
- The pin stores a short text snapshot on the server, so a new member who joined later still sees the pinned text even without the earlier history.
- Pins expire at their chosen time, when the message is unsent, or when the message disappears. Pinning never extends a disappearing message's timer.
- A system message announces pin and unpin actions.
- Pinned media shows a label ("Photo", "Voice note", file name).

**Acceptance criteria**
- Pin appears on all phones, including one that joined afterward.
- Unsend a pinned message: the pin disappears.
- Expiry removes the pin and the banner.

### 5.5 Delivered Ticks (F-205)
With local-first acknowledgements, the server knows who received each message. Sender sees a single tick (sent) and a double tick (delivered to all current members). Read receipts stay in Later.

### 5.6 Search Within Chats (F-206)
Because history is on the phone, a full-text search over local messages works offline and instantly, with no server cost. Results show message, sender, and date, and tapping jumps to the message.

---

## 6. Feature Specs: Media (Proposed, v1.1)

### 6.1 Shared Media Rules
| Topic | Rule |
|---|---|
| Storage | Files live in Storage at `rooms/{room}/{message}/{file}`, readable only by room members through short-lived signed links |
| Retention (local-first) | Deleted from the server once every current member has downloaded it, or after the holding limit (14 days default); a maintenance job deletes the actual files because deleting rows does not delete files |
| Retention (without local-first) | Files expire with their messages and rooms |
| Placeholder | A tiny blurred preview (about 30 characters stored in the message) shows instantly; the thumbnail is not stored separately |
| Upload order | Upload the file first, then send the message that references it; both wait in the offline outbox |
| Progress | A progress ring on the bubble; cancel and retry actions |
| Auto-download | Settings: always, Wi-Fi only, never; default Wi-Fi only for files, always for small photos |
| Daily cap | 30 media uploads per user per day (default) to protect the free storage and bandwidth |
| Unavailable | If a file has expired or been removed: "Media is no longer available" |
| Privacy | Photos have location and other metadata removed before upload |

### 6.2 Photos (F-301)
- Pick from the gallery or take a photo.
- Compress on the phone: longest side 1280 px, quality about 70%, target 300 KB or less.
- Preview screen with optional caption and the **View once** switch (F-304).
- Bubble shows the image with rounded corners (radius per `style.md`); tap opens the viewer with pinch zoom, swipe between photos in the room, and **Save to gallery**.
- Up to 5 photos sent at once; shown as a grid.

### 6.3 Files (F-302)
- Allowed: PDF, plain text, common Office documents; blocked: executables and archives that can hide them.
- Maximum 5 MB per file (default).
- Bubble shows an icon, file name, and size; tapping downloads and opens it with the phone's viewer.
- Server-side check of size and type (not only on the phone).

### 6.4 Voice Notes (F-303)
**Behavior**
- Hold the microphone button to record; slide left to cancel, slide up to lock hands-free; a timer and a live waveform show while recording.
- The first use shows a short explanation before the system microphone prompt.
- Maximum 2 minutes (default). Encoded in a compact voice format (about 24 kbps, mono), so 2 minutes is roughly 360 KB.
- Playback bubble: play and pause, a waveform with scrubbing, speed 1×, 1.5×, 2×, and a "played" indicator.

**Interaction with the shared music**
- While recording, the phone pauses the shared music locally so the microphone does not record it; music resumes and resyncs after sending or canceling.
- Playing a voice note pauses the shared music locally ("not following" with auto-resume); when the note ends, the music resyncs to the room's live position.
- A phone call or another app interrupting a recording saves the partial recording as a draft.

**Rules**
- A recording in progress when the app is killed is kept as a draft when possible.
- Offline recording is sent later through the outbox.
- The waveform data (about 48 numbers) is stored in the message, so no extra file or processing is needed to draw it.

### 6.5 View-Once Photos (F-304)
**Behavior**
- The sender turns on **View once** in the photo preview.
- Recipients see "Photo • Tap to view". Tapping opens it full screen once. After it closes, the bubble reads "Opened" and the image cannot be opened again.
- The sender sees "Opened by 2 of 3" (or "Not opened yet").

**Rules**
- Not saved to the gallery, not forwardable, no save button, excluded from phone backups; the local copy is deleted when the viewer closes.
- The "opened" state is committed **before** the image is shown, so a crash cannot be used to view it twice.
- Each recipient can open it once.
- The server copy is deleted when everyone has opened it or after 24 hours, whichever comes first.
- **Android:** screenshots and screen recording are blocked while the viewer is open.
- **iOS:** screenshots cannot be blocked, only detected. Optionally notify the sender when a screenshot is detected (to decide in section 12).
- Honest label shown to senders: "View once reduces casual saving but can't stop someone photographing the screen."
- Replying and reacting are allowed; pinning is not.

---

## 7. Limits and Constants (Proposed Defaults)

| Name | Value |
|---|---|
| Reactions per user per message | 1 |
| Reaction rate limit | 10 per minute per user |
| Quick reaction set | ❤️ 👍 😂 😮 😢 🙏 |
| Unsend window | 48 hours |
| Pinned messages per room | 3 |
| Pin duration choices | 24 hours, 7 days (default), 30 days |
| Pin snapshot length | 200 characters |
| Photo longest side / quality / target size | 1280 px / about 70% / 300 KB |
| Photos per send | 5 |
| File maximum size | 5 MB |
| Voice note maximum length | 2 minutes |
| Voice bitrate (mono) | About 24 kbps |
| Media uploads per user per day | 30 |
| Relay holding limit (undelivered messages and media) | 14 days |
| View-once server retention | 24 hours at most |

---

## 8. Free-Tier and Cost Impact

| Area | Impact | Mitigation |
|---|---|---|
| Realtime messages | Each event is delivered to each online member | Reactions and pins are small; no per-second updates; no reactions push |
| Database size | Events and acknowledgements are deleted once delivered | Cleanup job; holding limit |
| File storage (about 1 GB) | The largest risk from v1.1 | Compression, caps, size limits, deletion after all members download, daily upload cap |
| Bandwidth | Photos and voice are downloaded by each member | Thumbnails as tiny blur previews, Wi-Fi-only auto-download for files |
| Edge Functions | Media validation and cleanup add calls | Batch cleanup; validation only on upload |
| Ongoing monitoring | Add storage and bandwidth to the usage log in `brain.md` | Check at the end of each phase |

---

## 9. Moderation, Safety, and Honesty

Allowing media means people can share things you must be able to handle.

- **Report and block:** report a message or a person from the long-press menu; block hides their messages for the blocker. Room owner can remove a member.
- **Content rules:** a short, clear in-app policy for what may not be shared, shown at the first media send.
- **Server validation:** file type and size checks happen on the server, not only in the app.
- **Illegal content:** a report flow and a documented process for removing content and acting on reports must exist before media launches. Because files are deleted after delivery, reports should capture the reporter's local copy reference and the message id.
- **Privacy statements shown in the app:** unsend and view-once have limits (see sections 5.3 and 6.5). The disappearing and unsend features do not prevent screenshots.
- **Minors:** media features raise the stakes for younger users; consider an age note in the terms before launch.

---

## 10. Ideas to Consider (Not Specified)

Features that suit a music-and-chat app. None are planned; the fit column is a quick judgment.

| Idea | Fit | Note |
|---|---|---|
| Song vote ("skip" vote or "play next" vote) | High | Natural for groups; small data cost |
| Floating emoji reactions on the full player (live) | High | Fun and cheap; short-lived events only |
| Shared room playlist saved from the queue | High | Needs a longer-lived server table; interacts with the 24-hour room deletion |
| DJ mode (host-only control) | Medium | Already in Later (F-404) |
| Link previews in chat | Medium | Privacy and fetch cost; can be done on the phone |
| Polls | Medium | Small events; fits "where do we meet" use |
| @mentions with notification override for muted rooms | Medium | |
| Starred messages (personal bookmarks, local only) | Medium | Free with local-first |
| Lyrics | Low | Licensing issues |
| Status or stories | Low | Large scope; not core |
| Voice or video calls | Low | Out of scope for a free-tier build |

---

## 11. Plan Impact (If Approved)

| Addition | Where it fits in `phases.md` | Effort |
|---|---|---|
| Local-first relay, acknowledgements, delivered ticks, local search | Reworks Phase 2 and the cleanup parts of Phase 7 | About 3 to 4 extra days |
| Chat+ (reply, reactions, unsend, pin) | New **Phase 2b** after Phase 2 | About 6 days |
| Media (photos, files, voice, view once) | New **Phase 10 (v1.1)** after beta | About 10 to 11 days |
| Moderation tools (report, block, remove member) | Phase 8, required before Phase 10 | About 3 days |

Resulting MVP estimate: about 36 days today, plus the local-first rework and Chat+, around 45 to 46 days.

Documents to update on approval: `prd.md` (requirements, data model, future scope), `architecture.md` (relay, events, storage), `logic.md` (event rules, outbox changes, retention), `phases.md` (Phase 2b and Phase 10), `ux.md` (gestures, long-press menu, media flows), `style.md` (reaction pills, quote strip, media bubbles, voice waveform).

---

## 12. Open Decisions

| # | Decision | Recommendation |
|---|---|---|
| 1 | Approve local-first chat (history on the phone; server relays and deletes after delivery)? | Yes |
| 2 | Holding limit for undelivered messages and media | 14 days (alternatives: 7 or 30) |
| 3 | Chat+ in the MVP, or after it? | In the MVP (cheap, high value) |
| 4 | Media in v1.1, or in the MVP? | v1.1, after sync is proven |
| 5 | Unsend window | 48 hours |
| 6 | Who can pin? | Any member for now; owner-only later |
| 7 | Reactions: one per person (recommended) or multiple? | One per person |
| 8 | Allow video in v1.1? | No, later |
| 9 | Notify the sender of screenshots on iOS for view-once? | Decide before building F-304 |
| 10 | Keep room chat history readable on the phone after a room ends? | Yes, as read-only with a Delete chat option (reverses the current rule in `logic.md` section 4.5) |
