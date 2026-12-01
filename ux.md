# UX Guide — Jamify

**Companion to:** `style.md` (how it looks), `logic.md` (exact rules), `prd.md`, `phases.md`
**Scope:** how Jamify behaves and feels: flows, interaction rules, states, responsiveness, text and emoji handling, performance targets, and how UX is tested.
**Status:** Draft v1

`style.md` answers "what does it look like". This document answers "what happens when I tap, wait, lose signal, or rotate the phone".

Items marked **(assumes local-first chat)** depend on the proposal that chat history lives on the device and the server only relays messages. They need adjusting if that proposal is rejected.

---

## 1. UX Principles

1. **Instant feedback.** Every tap shows a response within 100 ms, even if the network takes longer. Never leave the user guessing.
2. **Never lose what the user typed or sent.** Messages survive offline, app kills, and restarts.
3. **Calm by default.** Music and chat share one quiet surface. No surprise sounds, no sudden jumps, no modal interruptions for routine events.
4. **State is always visible.** Sending, sent, offline, syncing, unavailable: the user can always tell what is going on, in words and icons, never color alone.
5. **Forgiving.** Easy to undo, easy to retry, easy to leave. Destructive actions confirm; routine ones do not.
6. **Fast to the first moment.** From install to the first message sent should take under 60 seconds with no password.
7. **Same everywhere.** The app works well on a small old phone, a large phone, with large text, and in both themes.

---

## 2. Core User Flows

### 2.1 First Launch (target: under 60 seconds to first message)
1. Open the app: a short welcome with the Jamify name and one line ("Chat and listen together").
2. Enter a display name (one field, one button). Anonymous sign-in happens silently.
3. Rooms list (empty): two clear actions, **Create room** and **Join with code**.
4. Create room: the 6-digit code appears large with **Copy** and **Share**. The share message is prefilled: "Join my Jamify room with code 123456".
5. The room opens, empty, with the code visible and the input focused.
6. No permission prompts yet (see 2.7).

Rules: no account screens, no tutorial carousel, no required profile photo, no required email.

### 2.2 Joining a Room
1. Tap **Join with code**, type six digits (numeric keyboard, auto-advance, paste support for a pasted code or a full share message).
2. On the sixth digit, join automatically; no extra "Submit" tap.
3. Success: the room opens. Failure shows inline errors in plain language (section 8).

### 2.3 Chatting
1. Type, tap send. The bubble appears instantly with a clock, then a tick when sent.
2. Offline: the bubble stays with the clock; a quiet banner explains that messages will send when back online.
3. Failed (permanent): a clear "Couldn't send" with the reason and a retry or delete action.

### 2.4 Listening Together
1. Someone taps the music button, then pastes a link or searches.
2. Everyone in the room sees the mini player appear and the song start (after the one-time "Tap to join the music" on devices that block autoplay).
3. Any member can play, pause, seek, skip, or add songs. Controls reflect the room's state within about a second.
4. "Listening along" lets someone pause for themselves without affecting others.

### 2.5 Multiple Rooms
1. Music plays in one room at a time per device. Opening another room only to chat does not change the music.
2. In the other room, a **Join music** button appears. Tapping it asks "Switch to this room's music?" and then switches.
3. The mini player stays visible on every screen, showing which room the music is from.

### 2.6 Leaving and Returning
1. **Leave room** asks for confirmation; it says what will happen ("You'll stop receiving messages from this room").
2. Closing the app is not leaving. Returning resumes at the live position if others are still listening, or shows the last song paused with a Play button if nobody is.

### 2.7 Permission Requests
| Permission | When to ask | How |
|---|---|---|
| Notifications | After the user has joined or created their first room and sent or received a message | A friendly in-app card first ("Get notified when friends message"), then the system prompt only if they agree |
| Battery optimization exemption (Android, optional) | Only if pushes appear delayed, and never at launch | A dismissible tip in settings |
| Others | None needed for the MVP (no camera, microphone, contacts, or location) | |

Never request a permission on first launch before the user understands why.

---

## 3. Screen Inventory and Behavior

### 3.1 Welcome / Name
- One field, one primary button ("Continue").
- Validation inline: 2 to 24 characters; the button is disabled until valid, with a hint, not an error.
- Keyboard opens automatically; return key submits.

### 3.2 Rooms List
- Rows sorted by last activity, newest first.
- Each row: avatar, room name or code, last message preview, time, unread count, listening badge.
- Empty state: icon, "No rooms yet", both actions.
- Pull to refresh is not needed (data is live); a subtle "Connecting..." chip appears only when the connection is down.
- Swipe actions: mute and leave, with an undo toast for mute; leave still confirms.

### 3.3 Room (Chat)
- Header: room name, online count, a disappearing-messages icon if on, and a music button.
- List anchored to the bottom (newest at the bottom), reversed internally for correct behavior with the keyboard.
- Input bar floats above the keyboard; the mini player island sits above the input bar.
- Date separators and system messages appear in the timeline.
- Scroll-to-bottom button with an unread count appears when scrolled up and new messages arrive.
- A "New messages" divider marks the first unread message on entry; the list opens there, not at the very bottom, when there are unread messages.
- Messages are never reordered under the user's finger; if a message re-sorts after sending, it does so without animating the whole list.

### 3.4 Full Player
- Opens by tapping the mini player island; closes by swiping down or tapping the handle.
- Shows the song, timeline, controls, sync status chip, who is listening, and access to the queue and search.
- The ambient background changes with the song; see `style.md` section 6.6.

### 3.5 Search and Queue
- Search by submit (not per keystroke), with "Recently played here" and "Trending" shown first.
- Tapping a result offers **Play now** and **Add to queue**; the default tap is Add to queue when something is already playing, so nobody interrupts the room by accident.
- Queue rows are reorderable and removable; removing the current song skips it.

### 3.6 Room Settings
- Members list with online dots, mute toggle, disappearing-messages setting (off, 1 hour, 24 hours, 7 days), leave room.
- Changing the disappearing setting shows a one-line explanation of what changes ("New messages will disappear after 24 hours") and posts a system message to the room.

### 3.7 Room Ended
- Full-screen message: "This room has ended", with a single button back to the rooms list. **(assumes local-first chat)** The chat history stays readable on the device, labeled "Room ended", with a **Delete chat** option.

---

## 4. Interaction Rules

### 4.1 Feedback Timing
| Event | Maximum delay before visible feedback |
|---|---|
| Any tap | 100 ms (pressed state) |
| Send message | 100 ms (bubble appears) |
| Open a room from the list | 300 ms **(assumes local-first chat)**; otherwise a skeleton shows within 100 ms |
| Play, pause, or skip | 100 ms local response, room confirmation within about 1 second |
| Join with code | Immediate spinner in the button; result within about 2 seconds, or a message that it is taking long |

For anything longer than 1 second, show progress (skeleton or inline spinner). Avoid full-screen spinners.

### 4.2 Chat List Behavior
- Auto-scroll to the newest message only if the user is already at the bottom; otherwise show the scroll-to-bottom button.
- Opening the keyboard keeps the last visible message in view.
- Loading older history happens automatically when scrolling to the top, with a small inline loader, without losing the scroll position.
- Selecting text or opening a menu never gets interrupted by an incoming message re-render.

### 4.3 Message Actions
- **Tap** on a failed message: retry. **Long press:** copy, delete for me, retry.
- **Tap and hold** gives light haptic feedback.
- Swipe-to-reply and reactions are future features, but the layout must leave room for them.

### 4.4 Input Behavior
- The send button is disabled when the field is empty, never hidden.
- Multi-line input grows to about five lines, then scrolls.
- The draft is saved per room and restored if the app is closed.
- Pasting a YouTube link into the chat offers "Play this song?" as a gentle suggestion, not an automatic action.

### 4.5 Haptics
Light haptic on: send, retry success, long-press menu, switching rooms, and joining a room. No haptics for incoming messages. Respect the system setting.

### 4.6 Sound
No sounds in the app itself other than the music. Notification sound uses the system default.

### 4.7 Confirmations
| Action | Confirm? |
|---|---|
| Send, pause, skip, add to queue | No |
| Mute a room | No (with undo toast) |
| Switch listening room | Yes (a quick dialog) |
| Leave a room | Yes |
| Delete chat from the device | Yes, stating it cannot be undone |
| Change the disappearing timer | No, but explain the effect |

Every confirmation uses specific button labels ("Leave room", "Cancel"), never "OK".

---

## 5. Music Sync UX

| Situation | What the user sees |
|---|---|
| Joining while others listen | Song starts at the live position; chip "Syncing..." then "In sync" |
| Autoplay blocked | A clear button "Tap to join the music" |
| Joining an empty room | Last song, paused, with a Play button; no autoplay |
| Slow connection or buffering | The chip shows "Syncing..." and playback self-corrects; no error dialog |
| Song unavailable for this user | "This song isn't available for you" with **Skip for me**; the room keeps playing |
| Song ended, nothing queued | "Song ended. Pick the next one", with search and trending |
| Listening along turned off | Island dims, icon changes to "Rejoin"; one tap resyncs |
| Phone call or another app takes audio | Pauses quietly; resumes and resyncs when focus returns |
| Someone else changes the song | Mini player updates; a small toast "Ana started 'Song title'" |
| Same account listening on another device | A calm notice: "Now listening on your other device" |

Rules:
- Never show a seek jolt or a visible stutter during a drift correction.
- The sync chip is small and secondary; it is information, not an alert.
- Every music control has a text label for screen readers.

---

## 6. Offline and Connectivity UX

| State | Treatment |
|---|---|
| Offline | Slim banner above the input: "Offline. Messages will send when you're back." Warning icon plus text |
| Reconnecting | Chip "Connecting..." in the header; the banner disappears with a brief "Back online" toast when resolved |
| Message pending | Clock icon; no text needed |
| Message retrying | Same clock; after several attempts, the retry icon appears but the message keeps trying |
| Message failed (permanent) | Red icon plus "Couldn't send. Tap to retry" or the specific reason |
| Backend unreachable (not just the phone's connection) | "Can't reach the server. Your messages are saved and will send when it's back." |
| App resumed after long background | Quietly catches up; new messages animate in without a blocking loader |

The user should never need to know about "sync", "outbox", or "realtime". They see sent, pending, and failed.

---

## 7. Disappearing Messages UX

- A clear indicator in the room header when it is on (timer icon plus the duration in the room settings).
- The system message when the setting changes states the effect and that it applies to new messages only.
- Messages fade out smoothly when they expire while the screen is open; no jarring layout jump.
- A small caption in settings is honest: "Screenshots can't be blocked, and a device that is offline removes messages when it reconnects."
- Push notification text is generic in these rooms ("New message").

---

## 8. Microcopy

Tone: friendly, brief, plain language. No technical terms, no blame, no exclamation overload.

| Situation | Copy |
|---|---|
| Welcome line | "Chat and listen together." |
| Name field label | "What should friends call you?" |
| Invalid code | "That code isn't valid, or the room has ended." |
| Room full | "This room is full." |
| Too many join attempts | "Too many attempts. Try again in a few minutes." |
| Room ended | "This room has ended." |
| Offline banner | "Offline. Messages will send when you're back." |
| Failed message | "Couldn't send. Tap to retry." |
| Permanent failure | "Couldn't send. You're no longer in this room." |
| Search cap | "You've used today's searches. Paste a link or pick from recent songs." |
| Quota exhausted | "Search is resting for today. Paste a link or pick from recent songs." |
| Video unavailable | "This song isn't available for you." |
| Autoplay blocked | "Tap to join the music" |
| Empty room music | "Nothing's playing. Pick a song to start." |
| New member note **(assumes local-first chat)** | "You'll only see messages sent after you joined." |
| Notification prompt (in-app) | "Get notified when friends message." |
| Delete chat | "Delete this chat from your phone? This can't be undone." |

Rules: sentence case; actions start with a verb; never "Error", "Failed to...", or raw codes in front of the user. Strings live in one localization file from day one, even if only English ships first.

---

## 9. Responsiveness and Device Support

### 9.1 Layout Strategy
- Size components from constraints (`LayoutBuilder`, flexible and expanded widgets), never fixed pixel widths.
- Long names and titles use ellipsis; nothing overflows.
- Use safe-area padding for notches, rounded corners, and gesture bars; floating glass bars add the bottom inset.
- The keyboard pushes the input bar up; the message list shrinks, never gets covered.

### 9.2 Breakpoints
| Width | Layout |
|---|---|
| Under 600 dp | Single column (phone) |
| 600 to 840 dp | Single column with wider margins; chat column capped near 640 dp |
| Over 840 dp | Two panes: rooms list on the left, room on the right; full player as a side panel or sheet |

### 9.3 Orientation
- Phones: portrait only in the MVP (smaller test surface; chat and the full player are designed for portrait).
- Tablets and large foldables: portrait and landscape.
- If landscape is later enabled on phones, the full player uses artwork on the left and controls on the right, and the input bar must not cover more than a third of the screen.

### 9.4 Device Test Matrix
| Device class | Example size (dp) | Why |
|---|---|---|
| Small old phone | 320 × 568 | Tightest layout |
| Common phone | 360 × 800 | Most widespread |
| Large phone | 412 × 915 or larger | Wide layouts |
| Tablet | 800 × 1280 | Two-pane layout |
| A low-end Android phone (2 to 3 GB RAM) | Any | Performance and glass fallback |
| A device with a gesture bar and one with three-button navigation | Any | Inset differences |

Run each with text scale 1.0, 1.3, and 2.0, in light and dark themes.

### 9.5 Automated Checks
- Golden (screenshot) tests for key screens at 320, 360, and 412 dp wide and at the 1.3 and 2.0 text scales, in both themes.
- A test that fails when any screen produces an overflow warning.
- Manual pass on real devices at the end of Phases 2, 4, and 8.

### 9.6 Large Text
At text scale 2.0, bubbles grow, headers collapse to fewer elements, and tap targets stay at least 48 dp. No information is lost; the layout wraps instead of clipping.

---

## 10. Text, Emoji, and Language

### 10.1 The Red Heart Turning White
**Cause:** the plain heart character (U+2764) is a text-style symbol by default. It becomes a colored emoji only when followed by the invisible variation selector (U+FE0F). Without it, the heart can be drawn as a one-color glyph in the text color, which is white in dark bubbles.

**Rules:**
1. **Normalize** on send and on receive: for characters that are text-style by default (heart, smiley face, victory hand, and similar), append U+FE0F if it is missing.
2. **Never strip invisible characters** from messages (U+FE0F, U+200D joiner, skin-tone modifiers). Any sanitizing step must preserve them.
3. **Set emoji font fallbacks** in the text styles (Noto Color Emoji on Android, Apple Color Emoji on iOS) and make sure the bundled app font does not contain its own heart glyph that wins over the emoji font.
4. **Never recolor message text** with a shader mask, color filter, or foreground paint; this flattens emoji to one color.
5. **Test set** on at least two phones and both themes: ❤ ❤️ 👍 👨‍👩‍👧 ☺ ✌ 🏳️‍🌈.

### 10.2 Emoji-Only Messages
A message with only 1 to 3 emoji is shown larger (about 2.5 times body size) without a bubble background, like most chat apps. Mixed text and emoji stays normal size.

### 10.3 Message Length
- The user-facing limit is 1000 **visible characters** (count grapheme clusters, so a family emoji counts as one).
- The database check should allow a larger number of code points (for example 4000) so emoji-heavy messages are never rejected for a technical reason.
- A counter appears only when the user passes 900 characters.

### 10.4 Languages and Scripts
- The bundled Inter font does not include Indic scripts (Devanagari and others), Arabic, or CJK. Add fallback fonts (for example Noto Sans Devanagari) so Hindi and Marathi render correctly instead of showing empty boxes.
- Test line height with tall scripts; Devanagari needs more vertical space than Latin.
- Right-to-left languages are not in the MVP; avoid hard-coded left and right (use start and end) so they can be added later.
- Names and messages may contain any script; never assume Latin-only input in validation.

---

## 11. Performance Bar

Measured in profile mode on a low-end Android phone, not in debug mode.

| Metric | Target |
|---|---|
| Sent message appears | Under 100 ms |
| Open a room | Under 300 ms **(assumes local-first chat)** |
| Cold start to the rooms list | Under 2 seconds |
| Chat scrolling | No dropped frames at 500+ messages |
| Playback sync drift | Under 1.5 seconds |
| Mini player expand animation | Smooth at 60 fps |
| Memory in a long chat session | No steady growth |

Techniques that matter: lazy list building, constant widgets, no blur inside list items, image caching for thumbnails, and limiting rebuilds with fine-grained state.

---

## 12. Accessibility in Practice

(Full rules in `style.md` section 8.)

- Every icon button has a label read by screen readers.
- New messages in the open room are announced politely; sync status changes are announced without interrupting.
- All flows are usable with large text and with a screen reader.
- Focus order matches visual order; dialogs trap focus and return it on close.
- Reduce motion and reduce transparency settings are respected.
- No information is conveyed by color alone.

---

## 13. Notification UX

- One notification per room, updated with the latest message and a count, rather than a pile of separate notifications.
- No notification while the user has that room open in the foreground.
- Tapping a notification opens the exact room, even from a closed app, and scrolls to the first unread message.
- Muting a room is available in the notification itself (Android) and in room settings.
- Notification text in disappearing-message rooms is generic.

---

## 14. Common UX Failure Patterns and the Fix

| Failure | Typical cause | Fix |
|---|---|---|
| Keyboard covers the last message | List not anchored to the bottom, insets ignored | Reversed list plus bottom inset handling; test on small phones |
| Chat jumps when a message arrives | Auto-scroll regardless of position | Auto-scroll only when at the bottom; otherwise show the unread button |
| Duplicated or flickering messages | Local and server copies not merged by ID | Upsert by message ID; stable keys in the list |
| Send feels slow | Waiting for the server before showing the bubble | Optimistic bubble from local storage |
| Overflow stripes on small phones | Fixed sizes | Constraint-based layouts; golden tests at 320 dp |
| Janky scrolling | Blur or heavy widgets inside list items | Solid bubbles; blur only on bars |
| App feels dead on bad networks | Spinners for everything | Show local data immediately; background sync with small status chips |
| Users do not understand failures | Technical messages | Plain language from section 8 |
| Pushes arrive late on some Android phones | Battery managers | Optional in-app tip; catch-up on open |
| Heart turns white | Missing variation selector or font | Section 10.1 |
| Release build cannot reach the network | Internet permission only in the debug manifest | Declare it in the main manifest; test a release build early |
| Empty lists with no error | Row-level security denying access silently | Test policies in SQL; show "No access" states during development |

---

## 15. UX Testing Plan

### 15.1 Heuristic Checklist (per screen, before a phase is done)
- [ ] Does every tap respond within 100 ms?
- [ ] Is the current state always visible (sending, offline, syncing)?
- [ ] Can the user undo or retry?
- [ ] Is every message in plain language?
- [ ] Does it work at 320 dp, at text scale 2.0, in both themes?
- [ ] Are all tap targets at least 48 dp, with labels for screen readers?
- [ ] Does it behave with the keyboard open, offline, and on rotation (tablet)?

### 15.2 Usability Test (run in Phase 8, again in beta)
Five people who have never seen the app, on their own phones, with a task list and no coaching:
1. Create a room and invite a friend.
2. Join a room with a code.
3. Send a message while in airplane mode, then turn it off.
4. Start a song and make it play for both people.
5. Switch to a second room and keep the music from the first.
6. Turn on disappearing messages.

Measure: task success, time per task, wrong taps, and what they say out loud. Fix any task that more than one person struggles with.

### 15.3 Two-Phone Sync Check
Two real phones side by side for a full song: note audible drift, any stutter at corrections, and how clear the status chip is.

### 15.4 Beta Feedback
An in-app "Send feedback" link with an optional screenshot, plus a short question after the first week ("What was most confusing?").

### 15.5 Privacy-Friendly Measurements (optional, anonymous)
Time to first message, join success rate, outbox failure rate, sync correction rate. No message content, no personal data.

---

## 16. Where This Applies in the Plan

| Phase (`phases.md`) | UX work |
|---|---|
| S Spikes | Observe real behavior for background audio and autoplay; note UX implications |
| 0 Foundation | Localization file, safe-area helpers, text scale and golden test setup, emoji font fallbacks and test strings |
| 1 Auth and Rooms | First launch flow, name screen, code entry with auto-join and paste, empty states |
| 2 Chat | Bottom-anchored list, scroll-to-bottom and unread divider, optimistic send, draft saving, offline banner, emoji normalization and jumbo emoji |
| 3 Player | Mini player island, full player, autoplay prompt |
| 4 Sync | Sync chip, listening-along states, multi-room switch dialog, empty-room Play |
| 5 Push | Permission timing, grouped notifications, deep links |
| 6 Search and Queue | Submit-to-search, add-to-queue default, friendly cap messages |
| 7 Lifecycle | Disappearing-message indicators, room-ended screen |
| 8 Hardening | Full heuristic pass, usability test, device matrix, performance bar check |
| 9 Beta | Feedback link, first-week survey |

---

## 17. Open UX Questions

1. Dark only for the first release, or both themes from the start? (Decides how much test surface Phase 8 has.)
2. Should phones lock to portrait in the MVP, as proposed here?
3. Should the default tap on a search result be "Add to queue" (proposed) or "Play now"?
4. Do rooms need names, or are codes plus a friendly auto-name enough?
5. Should message reactions and swipe-to-reply be in the first release, or follow shortly after?
6. Which real devices are available for the test matrix?
