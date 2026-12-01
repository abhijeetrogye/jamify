# Style Guide — Jamify

**Companion to:** `prd.md` (section 10, UI Direction), `architecture.md`, `phases.md`
**Scope:** colors, typography, spacing, glass surfaces, components, motion, accessibility, and Flutter theme code.
**Status:** v2 (2026-11-28 redesign: midnight dark theme, Space Grotesk headings, living artwork glow, logo)

Colors marked **(derived)** are not in the original palette. They were added so every text and icon pairing meets accessibility contrast (WCAG AA) in both themes. Contrast ratios were calculated, not estimated.

---

## 1. Design Principles

1. **Music first, chat close behind.** The mini player and the conversation share one calm surface; neither fights for attention.
2. **Quiet, premium, cinematic.** Deep navy and smoky grape on near-black, with glass layers and soft ambient glows from the current song. Restraint over decoration.
3. **Glass is for chrome, not content.** Translucent blur is used on bars and floating elements (top bar, input bar, mini player, sheets). Message bubbles and list items stay solid so they are readable and cheap to render.
4. **One accent at a time.** Navy marks "yours" and primary actions; grape marks secondary and shared-music moments. Never both as loud fills side by side.
5. **Accessible by default.** Every pairing in this guide passes AA; glass has a solid fallback.

---

## 2. Color Palette

### 2.1 Brand Palette (from the shared palette)

| Name | Hex | Character |
|---|---|---|
| Regal Navy | `#18356D` | Primary brand color: authority, trust; your messages and primary actions |
| White | `#FFFFFF` | Clean base for light theme; text on dark and on navy |
| Graphite | `#303030` | Neutral dark; main text in light theme; raised surfaces in dark theme |
| Silver | `#ABADAE` | Secondary text and dividers in dark theme; borders in light theme |
| Dusty Grape | `#484D6D` | Secondary brand color: shared music, reactions, glass tint |

### 2.2 Derived Colors

| Name | Hex | Used for |
|---|---|---|
| Ink (derived) | `#1A1B1F` | Deepest background in the dark theme |
| Dark Surface (derived) | `#26272B` | Cards and list rows in the dark theme |
| Navy Light (derived) | `#7B9CE0` | Links, active icons, and focus accents on dark backgrounds (navy itself is too dark there) |
| Grape Light (derived) | `#A3A9CE` | Secondary accents, timestamps with emphasis, and reaction highlights on dark backgrounds |
| Silver Dark (derived) | `#5F6165` | Secondary text on light backgrounds (Silver itself is too light for text on white) |
| Light Surface (derived) | `#F5F5F6` | Cards and list rows in the light theme |
| Light Surface High (derived) | `#E8E8EA` | Other people's bubbles, input fields in the light theme |
| Light Border (derived) | `#D9DADD` | Hairlines in the light theme |
| Midnight (derived) | `#0A0E1A` | Background of the dark theme (replaces Ink as the canvas) |
| Midnight Surface (derived) | `#121829` | Cards and sheets in the dark theme |
| Midnight High (derived) | `#1B2238` | Other people's bubbles, inputs, and raised surfaces in the dark theme |
| Navy Bright (derived) | `#3358B5` | Filled actions and own bubbles in the dark theme (Regal Navy disappears on Midnight) |

### 2.3 Semantic Colors (derived)

| Role | Light theme | Dark theme |
|---|---|---|
| Error | `#C0343F` | `#E5646E` |
| Success (online dot, sent) | `#217A56` | `#4CC38F` |
| Warning (offline, expiring) | `#9A6410` | `#E0A33A` |

Never rely on color alone: errors and warnings always pair with an icon or text.

### 2.4 Theme Tokens

**Dark theme (signature look)**

| Token | Value |
|---|---|
| background | Midnight `#0A0E1A` |
| surface | Midnight Surface `#121829` |
| surfaceHigh | Midnight High `#1B2238` |
| textPrimary | White `#FFFFFF` |
| textSecondary | Silver `#ABADAE` |
| outline | White at 10% opacity |
| primary (fill) | Navy Bright `#3358B5`, label White |
| accent (text, icons, Material `primary`) | Navy Light `#7B9CE0` |
| secondary | Dusty Grape `#484D6D` |
| secondaryAccent | Grape Light `#A3A9CE` |
| bubbleOwn | Navy Bright, text White |
| bubbleOther | Midnight High with a White 10% hairline, text White |

**Light theme**

| Token | Value |
|---|---|
| background | White `#FFFFFF` |
| surface | Light Surface `#F5F5F6` |
| surfaceHigh | Light Surface High `#E8E8EA` |
| textPrimary | Graphite `#303030` |
| textSecondary | Silver Dark `#5F6165` |
| outline | Light Border `#D9DADD` |
| primary (fill) | Regal Navy `#18356D`, label White |
| accent (text, icons) | Regal Navy `#18356D` |
| secondary | Dusty Grape `#484D6D` |
| secondaryAccent | Dusty Grape `#484D6D` |
| bubbleOwn | Regal Navy, text White |
| bubbleOther | Light Surface High `#E8E8EA`, text Graphite |

Default: follow the system theme. Dark is the design reference; check every screen in both.

### 2.5 Verified Contrast Ratios

| Pairing | Ratio | Use |
|---|---|---|
| White on Regal Navy | 11.87 : 1 | Own bubbles, primary buttons |
| White on Dusty Grape | 8.21 : 1 | Secondary buttons, grape chips |
| White on Graphite | 13.20 : 1 | Other bubbles (dark) |
| Silver on Graphite | 5.86 : 1 | Secondary text on raised dark surfaces |
| Silver on Ink | 7.64 : 1 | Secondary text on dark background |
| Navy Light on Ink | 6.29 : 1 | Links and icons on dark |
| Navy Light on Graphite | 4.82 : 1 | Links on raised dark surfaces |
| Grape Light on Ink | 7.48 : 1 | Secondary accents on dark |
| Graphite on White | 13.20 : 1 | Main text on light |
| Silver Dark on White | 6.20 : 1 | Secondary text on light |
| Silver Dark on Light Surface | 5.70 : 1 | Secondary text on light cards |
| Regal Navy on White | 11.87 : 1 | Links and icons on light |
| Graphite on Light Surface High | 10.79 : 1 | Other bubbles (light) |
| White on Navy Bright | 6.55 : 1 | Own bubbles and filled actions (dark) |
| White on Midnight High | 15.8 : 1 | Other bubbles (dark) |
| Silver on Midnight | 8.55 : 1 | Secondary text on the dark background |
| Navy Light on Midnight | 7.03 : 1 | Links, icons, and text buttons on dark |

**Do not use:** Silver as text on white (2.25 : 1), Silver on Dusty Grape (3.64 : 1) for small text, or Regal Navy as text or icon color on the dark theme (1.45 : 1 on Ink).

---

## 3. Typography

**Typefaces:** Space Grotesk (variable, SIL Open Font License, license file next to the font) for display, headline, and title text: greetings, screen titles, room names, song titles, and room codes in headings. Inter for everything else: messages, inputs, buttons, captions. Both are bundled as font assets (not downloaded at runtime), so text renders correctly offline. Fall back to the system sans-serif.

| Style | Font | Size / line height | Weight | Letter spacing | Use |
|---|---|---|---|---|---|
| Display Large | Space Grotesk | 48 / 50 | 700 | -1.8 | Hero numbers and words |
| Display Medium | Space Grotesk | 40 / 44 | 700 | -1.4 | Home greeting name, welcome heading |
| Display Small | Space Grotesk | 32 / 36 | 700 | -0.9 | Large headings |
| Headline Small | Space Grotesk | 24 / 28 | 700 | -0.5 | Song title on the live card and full player |
| Title Large | Space Grotesk | 22 / 26 | 650 | -0.4 | Screen titles, section headers, room names |

The table below is the Inter scale for the remaining roles.

| Style | Size / line height | Weight | Use |
|---|---|---|---|
| Body | 16 / 22 | 400 | Message text, inputs |
| Body Small | 14 / 20 | 400 | Secondary text, queue artist names |
| Label | 14 / 18 | 600 | Buttons, chips, tabs |
| Caption | 12 / 16 | 400 | Timestamps, status, system messages |
| Code | 28 / 32 | 600, letter-spaced | Room code display (tabular figures) |

Rules:
- Message text is always Body (16) so chat stays comfortable; it scales with the system text size up to 1.3× before layouts adapt.
- Sentence case everywhere; no all-caps except tiny captions.
- Song titles truncate with an ellipsis (a slow marquee only in the mini player when it overflows).
- Use tabular numbers for timers, the timeline slider, and the 6-digit code so digits do not jump.

---

## 4. Layout, Spacing, and Shape

### 4.1 Spacing
Base unit **4 dp**. Scale: 4, 8, 12, 16, 20, 24, 32, 48. Screen horizontal padding is 16 dp. Gaps between grouped bubbles are 2 dp, between groups 8 dp.

### 4.2 Corner Radii (concentric)
Nested shapes use concentric radii: an inner radius equals the outer radius minus the padding between them.

| Element | Radius |
|---|---|
| Chips, small tags | 8 |
| Message bubbles | 18 (the corner touching the sender side is 6 for grouped tails) |
| Cards, list rows | 16 |
| Input bar, buttons | 24 (pill-like) |
| Bottom sheets | 28 (top corners) |
| Mini player island | 28 |
| Avatars | Circle |

### 4.3 Elevation
No heavy shadows. Depth comes from surface color steps and glass.

| Level | Treatment |
|---|---|
| 0 | Background |
| 1 | Surface color |
| 2 | Surface High |
| Floating (glass) | Blur, tint, border highlight, soft shadow: black 25% opacity, blur 24, offset (0, 8) |

### 4.4 Touch Targets
Minimum 48 × 48 dp for every tappable control, even if the icon is smaller.

---

## 5. Glass Surfaces

The glass look is built from translucent layers over content, a bright thin edge, and soft depth, then adapted for Flutter (not a copy of any native API).

### 5.1 Anatomy of a Glass Surface
1. **Backdrop blur:** sigma 20 for bars, 28 for sheets and the full player controls.
2. **Tint:** a color at partial opacity over the blur.
3. **Edge highlight:** a 1 dp border in white at 18% (dark) or 60% (light), plus a subtle top-left to bottom-right gradient from white 14% to transparent.
4. **Shadow:** soft, as in section 4.3.

### 5.2 Tint Recipes

| Surface | Dark theme tint | Light theme tint |
|---|---|---|
| Top bar | Ink at 55% | White at 65% |
| Input bar | Graphite at 60% | White at 70% |
| Mini player island | Dusty Grape at 55%, with Regal Navy gradient toward the right edge | White at 70% with a grape-tinted gradient at 12% |
| Bottom sheet (search, queue) | Ink at 70% | White at 80% |
| Toast / banner | Graphite at 85% | Graphite at 90% |

### 5.3 Rules
- Use glass only on: top bar, input bar, mini player island, bottom sheets, and full-player control cluster. At most **three** blur layers visible at once.
- Never blur inside scrolling list items (message bubbles, rooms list rows). They stay solid for performance and readability.
- Text and icons on glass must still meet the contrast ratios above against the tint (assume the worst-case content behind it).
- **Fallback:** if the OS "reduce transparency" setting is on, or the device is low-end (detected by sustained dropped frames), replace glass with the matching solid surface color: Surface in dark, Light Surface in light, at 100% opacity, keeping the border.
- Pause blur updates (use a static snapshot or solid fill) during heavy scrolling if frame time suffers.

---

## 6. Components

### 6.1 Home (Rooms List)
- **App bar:** glass, logo monogram (32 dp) and "Jamify" in Title Large; settings on the right.
- **Background:** the living glow (section 6.13) tinted by the artwork of the top live room, brand colors when nothing plays.
- **Greeting:** "Good morning / afternoon / evening" or "Up late" in Body Small, the name in Display Medium, then "N playing now · N unread" in Caption accent.
- **Live now carousel:** shown when any room has a song ("Live now" with a pulsing green dot when the top room is playing, otherwise "Jump back in"). Cards 236 dp tall, radius 28: song artwork (letterbox bars cropped), dark scrim, a glass tag with equalizer and LIVE / YOU'RE LISTENING / PAUSED, song title in Headline Small (from YouTube oEmbed) and channel in Caption, member avatars, room code, and a white arrow button.
- **Room rows:** "Your rooms" with a count. Pressable cards, radius 24: cover (song artwork with an equalizer badge, or the room code on a brand gradient), room name in Space Grotesk, last message preview (one line), time, unread badge, member avatars with "You're listening here", "Just you", or "N members".
- **Dock:** glass, radius 32, pinned at the bottom: "Join with code" (text button) and "New room" (filled).
- Disappearing messages: a tiny timer icon beside the name.

### 6.2 Room Code Entry and Display
- Six separate cells, 48 × 56 dp, radius 12, Surface High fill, Code typography. The active cell shows a 2 dp Navy Light (dark) or Regal Navy (light) border.
- Created room code is shown large with a copy button and a share button; confirmation toast "Code copied".

### 6.3 Chat Bubbles
| Aspect | Rule |
|---|---|
| Own | Regal Navy fill, white text, aligned right |
| Others | Bubble Other fill per theme, aligned left, sender name above the first bubble of a group in Grape Light (dark) or Dusty Grape (light), Label weight |
| Grouping | Consecutive messages from one sender collapse spacing and show the sender name once |
| Max width | 78% of the screen |
| Timestamp and status | Caption, at the bottom right inside the bubble; own messages show status icon after the time |
| Status icons | Clock (pending), single check (sent), warning-red retry icon (failed, tappable with label "Tap to retry") |
| System messages | Centered Caption in a Surface pill, Silver text (for example "Messages now disappear after 24 hours") |
| Reactions (future) | Small pill under the bubble, Dusty Grape fill |
| Date separators | Centered Caption in a Surface pill |

Long-press shows a small glass menu (copy, delete for me where allowed, retry).

### 6.4 Input Bar (Glass)
- Floating pill, 24 radius, 8 dp from screen edges, sits above the keyboard.
- Text field: Body, placeholder in Silver (Silver Dark in light theme).
- Send button: 40 dp circle in Regal Navy with a white icon; disabled (40% opacity) when the field is empty.
- Offline: the bar remains active; a thin banner above it reads "Offline. Messages will send when you're back." in Warning color with an icon.

### 6.5 Mini Player Bar (Glass)
- Docked at the top, just under the app bar, on every screen while listening; content below it is padded so nothing hides under it. Radius 20, 12 dp side margins.
- Contents (left to right): the live video thumbnail (16:9), title (Label) and channel plus status (Caption, Silver, with a green equalizer while this phone is playing), play/pause, close, and a thin progress line along the bottom edge.
- The play button shows what this phone is doing, not only the room: Play with "Press play to start" or "Tap play to join the music" when the phone is waiting.
- Tap expands to the full player with a shared-element transition (thumbnail and title move to their large positions) in 350 ms.
- Swipe down on the full player collapses it back to the island.
- When another room's music is playing, the island shows a small room tag chip in Grape Light.
- Listening along off: the play icon becomes a "rejoin" icon and the island is dimmed to 70%.

### 6.6 Full Player
- **Background:** the living glow (section 6.13) in the colors of the song's artwork, settling to Midnight at the bottom. It cross-fades to the new colors with each song.
- **Back:** the system Back gesture collapses the full player to the mini bar (it never pops the screen underneath).
- **Artwork:** large rounded card (radius 28), soft shadow.
- **Title and artist:** Headline and Body Small.
- **Timeline slider:** 4 dp track in white at 24%, active part in white, thumb 14 dp. Times in Caption with tabular figures. Dragging shows the time bubble; the room is updated only when released.
- **Controls:** previous, play/pause (64 dp Navy circle, white icon), next, in a glass cluster. Secondary row: "Listening along" switch, queue, search.
- **Sync status chip:** a small Caption chip ("In sync", "Syncing...", "Unavailable for you") in Grape Light.
- **Members listening:** overlapping small avatars (max 4, then "+n").

### 6.7 Search and Queue Sheets (Glass)
- Search field at the top (Surface High, radius 24), submit-to-search (not per keystroke), results as rows: thumbnail 56 × 56 (radius 12), title, duration in Caption, and an "add" icon button.
- Empty states: "Recently played here" and "Trending" lists before searching.
- Queue rows show a drag handle, the now-playing row marked with an animated equalizer in Navy Light (dark) or Regal Navy (light).
- Friendly messages for the daily cap and quota (see `logic.md` section 14) appear in a Surface card with an icon, never as a raw error.

### 6.8 Buttons

| Type | Fill | Label | Use |
|---|---|---|---|
| Primary | Regal Navy | White | Create room, Send, Play |
| Secondary | Dusty Grape | White | Join with code, Add to queue |
| Tertiary / text | None | Navy Light (dark) or Regal Navy (light) | Cancel, learn more |
| Destructive | Error color | White (Ink on dark error if contrast requires) | Leave room, delete |
| Disabled | 40% opacity | | |

Height 48, radius 24, Label typography. Pressed state: darken fill 8%, scale 0.98 over 120 ms.

### 6.9 Presence and Status
- Online dot: 8 dp Success color with a 2 dp ring in the background color.
- Typing indicator: three pulsing dots in Silver inside a small other-bubble at the bottom of the chat, with "Name is typing", "A and B are typing", or "N people are typing".
- Member count in the room header: Caption in Silver, with "N online" and a green dot when others are present.
- **Jam pill** in the room header: headphones and "Jam" when not listening (tap to listen); when listening, a Navy Bright pill with a glow, an equalizer, and "Live" while this phone plays (or "Music" when paused). Tap opens the music sheet.

### 6.10 Banners, Toasts, Dialogs
- Banners and toasts: Graphite, white text, leading icon, radius 16, auto-dismiss in 3 seconds (errors persist until dismissed or resolved).
- Dialogs (confirm switch of listening room, leave room): Surface background, radius 28, two buttons (secondary text button and primary or destructive filled button), body in Body.
- Room-ended screen: centered illustration or icon, Title "This room has ended", primary button back to the rooms list.

### 6.11 Loading and Empty States
- Skeleton shimmer in Silver at 12% to 24% opacity for lists; avoid spinners except inside buttons.
- Empty chat: short friendly line and the room code with a share button.
- Empty rooms list: the glowing logo monogram, "Your first jam starts here" (or "Hey Name, start your first jam") in Display, three short steps, and the dock actions.

### 6.12 Icons
Rounded Material icons (built in, no extra package). 24 dp default, 20 dp in compact bars, 28 dp for player controls. Color: textSecondary by default, accent when active.

### 6.13 Living Glow (Aurora)
- Three large soft radial blobs that drift slowly (a 26 s cycle) over the background, with a gradient at the bottom that settles into the background color.
- Colors: the song's artwork color, a neighboring hue, and Navy Bright. Without a song: Navy Bright, Dusty Grape, and a deep blue. Color changes cross-fade over 700 ms.
- Strength: about 50% on the dark home, 38 to 50% in chat, 95% in the full player, and 12 to 16% in the light theme.
- Animated on the home and full player (about 20 fps). Still in chat, because glass bars blur whatever moves under them. Still when the system reduces motion.

### 6.14 Logo
- Monogram mark (music note and chat bubble) in white on Navy, used for the launcher icon, splash, welcome screen, and the home app bar. Never recolor it outside the palette.

---

## 7. Motion

| Interaction | Duration | Curve |
|---|---|---|
| Press feedback | 120 ms | easeOut |
| Message appear | 200 ms (fade and 8 dp slide up) | easeOutCubic |
| Status icon change (clock to check) | 160 ms cross-fade | easeInOut |
| Mini player to full player | 350 ms | easeOutCubic (shared element) |
| Sheet open and close | 280 ms | easeOutCubic |
| Background glow change on a new song | 400 ms cross-fade | linear |
| Equalizer bars | looping, 600–900 ms each | easeInOut |
| Living glow drift | 26 s loop, about 20 fps | sine |
| Card and button press | scale to 0.97 over 120 ms, selection haptic | easeOut |

Rules:
- Motion is subtle; nothing bounces more than a very light overshoot on the island expansion.
- Respect the system "reduce motion" setting: replace slides and scale with simple fades or instant changes.
- Never animate during a sync correction (a seek must not trigger a visual jolt).

---

## 8. Accessibility

- All text and icon pairings meet AA (see section 2.5); large text (18 and up, or 14 bold) meets at least 3 : 1.
- Minimum tap target 48 dp; spacing of at least 8 dp between adjacent targets.
- Support system text scaling up to 130% without clipping; long names and titles truncate gracefully.
- Semantic labels for every icon button (play, pause, send, retry, add to queue, leave), and live-region announcements for new messages in the open room and for sync status changes.
- Never rely on color alone: failed messages have an icon and the words "Tap to retry"; offline has an icon and text.
- Respect "reduce transparency" (section 5.3) and "reduce motion" (section 7).
- Keep the timeline slider usable by assistive technology: provide increment and decrement actions of 10 seconds.
- Keyboard and screen-reader order follows visual order.

---

## 9. Flutter Implementation Notes

### 9.1 Color Constants
```dart
class AppColors {
  // Brand palette
  static const regalNavy = Color(0xFF18356D);
  static const white = Color(0xFFFFFFFF);
  static const graphite = Color(0xFF303030);
  static const silver = Color(0xFFABADAE);
  static const dustyGrape = Color(0xFF484D6D);

  // Derived
  static const ink = Color(0xFF1A1B1F);
  static const darkSurface = Color(0xFF26272B);
  static const navyLight = Color(0xFF7B9CE0);
  static const grapeLight = Color(0xFFA3A9CE);
  static const silverDark = Color(0xFF5F6165);
  static const lightSurface = Color(0xFFF5F5F6);
  static const lightSurfaceHigh = Color(0xFFE8E8EA);
  static const lightBorder = Color(0xFFD9DADD);

  // Semantic (light / dark)
  static const errorLight = Color(0xFFC0343F);
  static const errorDark = Color(0xFFE5646E);
  static const successLight = Color(0xFF217A56);
  static const successDark = Color(0xFF4CC38F);
  static const warningLight = Color(0xFF9A6410);
  static const warningDark = Color(0xFFE0A33A);
}
```

### 9.2 Color Schemes
```dart
final darkScheme = ColorScheme.dark(
  primary: AppColors.regalNavy,
  onPrimary: AppColors.white,
  secondary: AppColors.dustyGrape,
  onSecondary: AppColors.white,
  surface: AppColors.darkSurface,
  onSurface: AppColors.white,
  error: AppColors.errorDark,
  outline: AppColors.white.withValues(alpha: 0.12),
);

final lightScheme = ColorScheme.light(
  primary: AppColors.regalNavy,
  onPrimary: AppColors.white,
  secondary: AppColors.dustyGrape,
  onSecondary: AppColors.white,
  surface: AppColors.lightSurface,
  onSurface: AppColors.graphite,
  error: AppColors.errorLight,
  outline: AppColors.lightBorder,
);
```
Use `Color.withValues(alpha:)` (the current API) rather than the deprecated `withOpacity`. Wrap the extra tokens (accent, bubbleOwn, bubbleOther, glass tints) in a `ThemeExtension<AppTokens>` so widgets read them from the theme and both themes stay in sync.

### 9.3 Glass Container
```dart
class Glass extends StatelessWidget {
  const Glass({super.key, required this.child, this.radius = 24, this.sigma = 20, required this.tint});
  final Widget child;
  final double radius, sigma;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).highContrast; // plus a settings flag for reduce-transparency
    final shape = BorderRadius.circular(radius);
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: shape,
        color: reduce ? Theme.of(context).colorScheme.surface : tint,
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
        gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Colors.white.withValues(alpha: 0.14), Colors.transparent],
        ),
      ),
      child: child,
    );
    if (reduce) return surface;
    return ClipRRect(
      borderRadius: shape,
      child: BackdropFilter(filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma), child: surface),
    );
  }
}
```
Notes: wrap glass areas in `RepaintBoundary`; keep the blurred area as small as possible; test on a low-end Android device early (Phase 0 theme work and again in Phase 8). Platform "reduce transparency" is not exposed uniformly, so provide an in-app "Reduce glass effects" setting as well.

### 9.4 Packages
Keep dependencies minimal and stable: built-in `Icons.*_rounded`, bundled Inter and Space Grotesk fonts, and Flutter's own `BackdropFilter` for glass. The living glow is a `CustomPainter`, not a package. Avoid heavy third-party blur or animation packages unless a spike shows a real need.

---

## 10. Do and Don't

| Do | Don't |
|---|---|
| Use navy for your own bubbles and primary actions | Fill big areas with both navy and grape at once |
| Use Navy Light or Grape Light for accents on dark | Use plain Regal Navy as text or icon color on dark |
| Use Silver Dark for secondary text on light | Use Silver as small text on white |
| Keep message bubbles solid | Put blur inside scrolling list items |
| Show icon plus text for errors and offline | Rely on red or amber color alone |
| Give a solid fallback to every glass surface | Stack more than three blur layers on one screen |
| Check every new screen in both themes | Design only for dark and assume light works |

---

## 11. Where This Applies in the Plan

| Phase (`phases.md`) | Style work |
|---|---|
| 0 Foundation | Color constants, color schemes, theme extension, Inter fonts, `Glass` widget, test on a low-end device |
| 1 Auth and Rooms | Welcome screen, code cells, rooms list rows, buttons |
| 2 Chat | Bubbles, status icons, system messages, input bar, offline banner |
| 3 Player | Mini player island, full player layout and ambient background |
| 4 Sync | Sync status chip, "Listening along" states, dimmed island |
| 6 Search and Queue | Search and queue sheets, empty states, friendly limit messages |
| 8 Hardening | Contrast audit, text scaling, reduce transparency and reduce motion, performance pass on glass |

---

## 12. Open Style Questions

1. Should the app ship a light theme in the MVP, or dark only first (smaller design and testing surface)?
2. Custom chat wallpapers (a wanted feature) need a rule for text contrast over arbitrary images: add a scrim or force bubble solidity.
3. Should room avatars use generated Dusty Grape and Navy gradients, or a small set of palette-based colors per room?
4. ~~Brand name, logo, and app icon are not yet defined.~~ Resolved: Jamify, with the monogram logo (section 6.14).
