# 03 — Design specification: "Ember"

**Canonical visual reference:** [`design/index.html`](../design/index.html) — open it in a browser. It is the rendered system; this file is its implementation half: identical tokens and rules, plus the SwiftUI contract, the **computed** contrast values, and the lint that enforces them.

**Precedence.** Product behaviour comes from `02-features.md`; platform facts come from `00-analysis.md`. Where this file and the reference disagree on a **number**, the number here is the computed one — §9 lists every correction. Where they disagree on a **capability** (the voice screen), §5.7 supersedes the reference and §9 says why.

**Concept.** A dark room with one emerald lamp. Charcoal canvas, milk and emerald as the only two paints, and light — never a line — used to separate surfaces.

---

## 1. Principles

Three generating rules, from which everything below follows:

1. **No borders. Ever.** Separation comes from tonal steps and light, not hairlines.
2. **Emerald is light.** One filled primary action per viewport; glow marks what is active or alive.
3. **The book is the interface.** Reading chrome recedes; only the spoken sentence moves.

Six behavioural principles:

| # | Principle | Consequence in code |
|---|---|---|
| P1 | **Reading before chrome** | Reader owns the screen; nav fades to a minimal bar plus one docked player; book text is serif, controls are system sans |
| P2 | **One obvious next action** | A viewport may contain exactly one `.primary` button. Progress → *Continue* primary + *Start over* secondary; new book → *Listen* |
| P3 | **Sentence-level continuity** | Playback, highlight, translation, seek and resume share one `SentenceID`; progress survives relaunch and cache purges |
| P4 | **Honest system states** | Downloads, unsupported instructions, translation delay, corrupt imports, unavailable voices are named in plain language. Never replace a failure with silence |
| P5 | **Personal and private by default** | No account or upload affordances; voice capture states that only your own voice may be trained; storage explains what is regenerable |
| P6 | **Capability before promise** | Voice options reflect *installed* models and *supported* languages. A capability not proven on hardware is never shown as available |

---

## 2. Foundations

### 2.1 Colour — every ratio computed, none carried over

| Token | Value | Use | Verified contrast |
|---|---|---|---|
| `background` | `#121212` | Canvas and compatibility border | — |
| `card` | `#1B1B1B` | Cards, grouped surfaces | 1.09:1 vs background — tonal only, deliberately below perception |
| `popover` | `#232323` | Sheets, toasts, elevated | 1.10:1 vs card |
| `foreground` | `#ECECEC` | Primary text | **15.86:1** on background · **14.58:1** on card · 13.30:1 on popover |
| `mutedForeground` | `#A5A5A0` | Authors, metadata, helper text | **7.57:1** on background · **6.96:1** on card · 6.35:1 on popover |
| `primary` | `#10B981` | One CTA, active state, tint, focus | black on primary **8.28:1** |
| `primaryForeground` | `#000000` | Label on emerald | — |
| `secondary` | `#F2EDDC` (milk) | Secondary actions, neutral chips | black on secondary **17.92:1** |
| `secondaryForeground` | `#000000` | Label on milk | — |
| `accent` | `#12291F` | Emerald-tinted selected rows | `accentForeground` on it **6.08:1** (AA, not AAA) |
| `accentForeground` | `#10B981` | Text on selected accent surface | see above |
| `muted` / `input` | `#1F1F1F` | Progress tracks, inactive surfaces, field fill | not a text colour |
| `destructive` | `#FF6B5A` | Delete, stop recording | black on destructive **7.50:1** |
| `warning` | `#FFB648` | Warnings, always with text + symbol | black on warning **12.04:1** |
| `emeraldDim` | `#0C8A61` | Pressed primary surface | black on emeraldDim **4.82:1** (AA, thin margin) |
| `border` | `#121212` | **Equal to the canvas on purpose** | any stray stroke is invisible — never a licence to draw one |
| `ring` | `#10B981` | Focus ring only | accessibility affordance, never decoration |

Two derived values the reference does not state, and that matter in the reader:

- Active sentence = `foreground` over **12 % emerald** composited on `card` → `#1A2E27`, giving **12.14:1**. Highlighting never trades contrast for colour.
- The active sentence is `foreground` *plus* a soft glow; the text colour never changes. Colour alone never carries state.

**System tint is part of the theme.** `AccentColor` in `Assets.xcassets` is `#10B981` in both appearance slots, so alerts, pickers and share sheets cannot drift. An OS appearance change must never reveal an unstyled light surface. Light mode is out of scope; both slots hold the charcoal values deliberately.

### 2.2 Typography

**UI = system sans, through FlexNative tokens only.** No display font, no hand-set `.system` sizes in feature views.

| Token | Size / weight | Role |
|---|---|---|
| `largeTitle` | 34 / bold | Library header |
| `title2` | 22 / semibold | Book title |
| `headline` | 17 / semibold | Section and chapter rows |
| `body` | 17 / regular | Settings, sentence lists |
| `subheadline` | 15 / regular | Author, metadata |
| `caption` | 12 / regular | Badges, compact progress |

**Reading = system serif** (`New York` via `design: .serif`) — the one deliberate exception, and the only place a font size is set outside the design system:

- Adjustable **16–26 pt**, default **19 pt**
- Line height factor **1.55**; line *spacing* = `size × 0.55`, computed — never a fixed number that breaks when the size changes
- Paragraph spacing **16 pt**; maximum measure **640 pt** (~62–68 characters at default size)
- App-controlled size coexists with Dynamic Type when "Use system size" is on

### 2.3 Spacing, shape, touch

| Scale | Values | Application |
|---|---|---|
| Spacing | `xs 4 · sm 8 · md 12 · lg 16 · xl 24 · xxl 32 · xxxl 48` | gutter 16 · section gap 24 · card padding 16 |
| Radius | `sm 12 · md 14 · lg 16 · xl 20 · xxl 24 · full 9999` | cards 16 · buttons/inputs 14 · chips full · sheets 24 top |
| Touch | `≥ 44 × 44 pt` | icon controls get padding and a rectangular content shape |
| Covers | `2:3` | full frame, no arbitrary crop of content-bearing artwork |

### 2.4 Elevation: glow, not grey shadow

```swift
public enum FLXShadow {
    static let softRadius: CGFloat = 10;  static let softOpacity: Double = 0.18   // y 2
    static let glowRadius: CGFloat = 18;  static let glowOpacity: Double = 0.32   // y 8
    static let strongRadius: CGFloat = 26; static let strongOpacity: Double = 0.45 // y 8
}
public enum FLXShadowLevel { case none, soft, glow, glowStrong }
```

| Level | Where | Why |
|---|---|---|
| `.none` | cards, lists, sheets, inputs | flat canvas |
| `.soft` | selected chips, pressed covers, **active sentence** | barely-there emerald lift |
| `.glow` | **primary CTA**, Library import FAB, playing mini player | "this is the light" |
| `.glowStrong` | Now Playing transport, active-sentence marker | "this is happening now" |

Glow applies to an **opaque, already-clipped** shape — otherwise SwiftUI traces the label glyphs and the effect becomes a blurry outline, i.e. a border by accident. **Milk buttons never glow.** Focus uses `ring` as an accessibility affordance, not a decorative border.

### 2.5 Iconography

One SF Symbols family, default weight, consistent rendering mode per hierarchy level. Icon-only controls are `.ghost` and always carry an accessibility label. Unfamiliar symbols get visible text beside them. No emoji as interface icons. State never depends on glyph colour alone: playback changes icon *and* label, selected filters add a checkmark, completed chapters expose "Completed" to VoiceOver.

### 2.6 Motion

| Moment | Specification | Reduced Motion |
|---|---|---|
| Button press | opacity 0.7 + scale 0.98 · 120 ms (primary swaps to `emeraldDim`) | instant |
| Glow on play | opacity 0 → 0.32 · 200 ms | static glow |
| Next sentence | background fade · 160 ms, no slide | instant |
| Autoscroll | 320 ms ease-out; active sentence at **35 % from top** | jump |
| Page turn | 220 ms ease-out horizontal slide + fade; no page curl | instant page change |
| Sheets | native presentation | system |
| Speaking cover | scale 1.0 ↔ 1.015 · 2.4 s loop | static cover + glow |
| Skeleton | 1.2 s linear shimmer | static muted block |

No parallax, confetti, spring overshoot, looping badges or animated backgrounds. The breathing cover is the app's only ambient motion.

---

## 3. SwiftUI implementation contract

FlexNative owns the component vocabulary; Ember owns the theme and one reading extension. Feature views **compose**, never fork.

```swift
struct EchoMnemaApp: App {
  var body: some Scene {
    WindowGroup { RootTabView().flxTheme(.ember) }   // themed once, at the root
  }
}

FLXButton("Listen", variant: .primary) { coordinator.play() }
  .flxShadow(.glow)
  .accessibilityHint("Starts narration from this book")
```

### 3.1 FlexNative mapping

| Need | Component | Contract |
|---|---|---|
| Listen / Play / Save | `FLXButton` | `.primary` + glow, black label, one per viewport |
| Start over / Cancel | `FLXButton` | `.secondary`, milk fill, **never outline** |
| Toolbar & icon actions | `FLXButton` | `.ghost`, icon-only with accessible name |
| Library import | `ImportButton` | 56 pt emerald circle, black glyph, `.glow`; this screen's one primary fill, never a toolbar item |
| Delete book / stop recording | `FLXButton` | destructive role + confirmation where data is lost |
| Book tiles, grouped settings | `FLXCard` | tonal step only |
| Tags, category, language, model state | `FLXBadge` | emerald = active, milk = neutral, text always present |
| Chapters, settings rows | `FLXList` + `FLXItem` | leading symbol · title · supporting value · trailing state |
| Library search | `FLXSearch` | native field behaviour, emerald cancel |
| Voice, language, engine | `FLXPicker` | menu style, choices filtered to compatible languages |
| Rate, reading size | `FLXSlider` | emerald track, value shown as text |
| Auto-continue, follow mode | `FLXToggle` | emerald on-state, visible label |
| Translated / Interleaved / Original | `FLXSegmentedControl` | three clearly named modes |
| Prompt, glossary, metadata | `FLXTextEditor` / `FLXTextField` | `input` fill, no decorative stroke |
| Filters, corpus capture, Now Playing | `FLXSheet` | native sheet, 24 pt top corners, solid fallback for Reduce Transparency |
| Model download | `FLXProgressView` | emerald on muted track, bytes **and** percentage in text |
| Import/operation feedback | `FLXToast` | per-file success or failure, symbol + message |
| Loading, empty, no results | `FLXSkeleton`, `FLXEmpty` | specific copy + one recovery action |
| Root navigation | `FLXTabView` | Library · Listening · Settings |

### 3.2 Reading extension

```swift
enum FLXReading {
  static let minSize: CGFloat = 16
  static let maxSize: CGFloat = 26
  static let defaultSize: CGFloat = 19
  static let lineHeightFactor: CGFloat = 1.55
  static let paragraphSpacing: CGFloat = 16
  static let maxMeasure: CGFloat = 640

  static func lineSpacing(for size: CGFloat) -> CGFloat { size * (lineHeightFactor - 1) }
}

Text(sentence.text)
  .font(.system(size: readingSize, design: .serif))
  .lineSpacing(FLXReading.lineSpacing(for: readingSize))
  .foregroundStyle(theme.colors.foreground)
```

`FLXReading` is the only namespace allowed to set a font size outside the type scale, and its values never leak into chrome.

### 3.3 The verified outline problem

`FLXButton`'s `.outline` variant draws a stroke in its own body:

```swift
.overlay(RoundedRectangle(cornerRadius: theme.radius.md)
    .strokeBorder(borderColor, lineWidth: variant == .outline ? FLXBorderWidth.thin : 0))
// borderColor: case .outline: theme.colors.border   (every other variant: .clear)
```

It is not a themeable stroke, so no token removes it. This is why the ban in §8 reads *"do not choose `.outline`"* rather than *"set border to the canvas"*: the compatibility `border` token makes a stray stroke invisible, but invisible borders are still borders, and the variant reappears the moment someone themes strokes differently. Semantic ban, not a workaround.

---

## 4. Components and states

A beautiful default state is not a finished component. Each spec below includes content, interaction, accessibility and failure behaviour.

**Buttons.** Primary: emerald + black label + glow. Secondary: milk + black label, no glow. Ghost: quiet navigation and icons. Destructive: explicit irreversible action. Link: inline emerald text action. Pressed = 0.7 opacity + 0.98 scale · 120 ms. Disabled states carry explanatory text when the reason is not obvious. Loading keeps the label width, replaces the leading accessory with progress, and blocks double activation.

**Floating action button.** The Library carries import as a 56 pt emerald circle with a black `square.and.arrow.down` glyph and `.glow`, trailing the large "Library" title in its own header row. It is not a toolbar item and never becomes a bar button; the 56 pt circle is itself the 44 pt target. It is this screen's single filled emerald action, so while it is visible the empty-state import CTA is `.secondary` — never two filled emeralds. The glyph uses the existing `primaryForeground` on `primary` pair (8.28:1); do not invent a new ratio.

**Badges and filter chips.** Category chips are **single-select**, tags **multi-select**. Active filters are removable and expose both selected state and the removal action ("✓ Fiction · Remove"). `Clear` appears only when a filter is active. Long names wrap in an auto-sized chip or truncate with the full value available to assistive technology.

**Book tile.** Two-column adaptive grid on iPhone, three on iPad. Cover 2:3, title max 2 lines, author 1 line, progress ring only when progress exists, text "Done" badge when finished. Long-press: Open · Edit metadata · Move to category · Delete. VoiceOver: "Title, Author, 24 percent listened." Thumbnails are pre-rendered off the main thread — never decode a full cover per grid cell.

**Fields and selection controls.** `input` fill, `foreground` text, label visible after entry (a placeholder is never the only label). Keyboard focus gets the emerald ring; validation carries text, not just colour. Sliders expose their value as a visible localised number.

**Lists and chapter rows.** `FLXItem` with chapter title, duration/progress and completion state. Tapping opens sentence zero or the saved position according to resume mode. The current chapter is identified by text **and** a soft emerald surface. Ukrainian titles of variable length wrap — no undeclared clipping.

**Progress and loading.** Linear for downloads, sentence-based for chapter playback, ring for library completion. Downloads support cancel, resume, retry and checksum failure. Never present indeterminate motion as measurable progress.

**Toasts and errors.** Report import results per file; the library stays usable during batch import; a corrupt file never produces a half-imported book row. Success = emerald + symbol + message. Failure = destructive + specific cause + next step. Persistent blocking errors go inline or in a sheet, never in a toast that disappears.

**Empty and recovery states.** Name the situation, offer one useful action: "No books yet → Import books"; "Nothing matches → Clear filters"; "This PDF has no selectable text. OCR isn't supported."; missing model → Play opens the download flow.

**Playback controls.** Previous sentence · Play/Pause · Next sentence are the primary transport; chapter skip is secondary (and mapped to remote-command skip). Speed changes apply at the next sentence boundary. Play/Pause is 56 pt in Now Playing and glows strongly while active. Lock screen, AirPods and in-app controls drive **one** coordinator and expose identical state. Headphone unplug pauses; interruptions follow system resume policy.

**Mini player.** When a session exists, a compact bar docks above the root tab bar on Library, Listening and Settings. Cover 34 × 51, title one line, chapter or "Translating…" one line, 44 pt play/pause and a 44 pt trailing `xmark`. Tapping the bar opens Now Playing; the bar glows only while playing. Each tab applies its **own** bottom `safeAreaInset`, never the `TabView`, because iOS 26's floating tab bar lives in each tab's safe area — a container inset lands exactly where the labels are drawn. The bar is a view over the shared `NowPlayingController`, so re-parenting it across tabs never restarts audio. The dismiss control is **view state, not a stop**: narration, lock-screen metadata and remote commands continue, and no other surface changes. The bar returns with a new session, when the Listening tab is opened, or when Now Playing is opened; a cold relaunch rehydrates the last active book with its playing/paused intent; it never reappears silently mid-scroll. The Reader's own chapter transport is not doubled by this bar.

**Sentence highlight.** `foreground` over 12 % emerald + soft glow; text contrast unchanged (12.14:1). Tap = seek, exposed as "Read from this sentence". Autoscroll puts the sentence 35 % from the top and never fights direct manipulation; manual scroll cancels Follow and reveals a ghost "Follow" pill. In translated mode the **spoken** translation is highlighted while progress keeps pointing at the original `SentenceID`.

---

## 5. Screen blueprints

Composition contracts, not mockups. Each screen has one job, explicit recovery states, and a defined relationship to the persistent playback session.

**5.1 Library** (root tab) — large title and search, with import as a 56 pt floating action button trailing the title → active filter chips → adaptive grid → mini player docked above the tab bar when a session exists → tabs. Default sort: recently opened. Search covers title, author, tags and category, case- and diacritic-insensitive. Multi-file import with per-file progress and failures. The FAB is the screen's one emerald fill; the empty-state import CTA is `.secondary` while it is visible. The mini player docks above the tab bar (never over its labels), glows only while playing, opens Now Playing, and its trailing `xmark` hides it without stopping narration.

**5.2 Book detail** — cover under a charcoal scrim → title, author → category/tag/language/voice badges → one primary action → stats → chapters → book settings. No progress → *Listen*; existing progress → *Continue from 24%* primary + *Start over* secondary. Stats include chapters, words and an estimate **labelled as an estimate**. Detail renders from persisted data; opening it never triggers parsing. Deletion explains that source, extracted text, audio cache and translation cache all go.

**5.3 Reader** (read + listen) — minimal top bar → serif chapter text with the active sentence → the Reader's own chapter transport. Chrome fades on scroll without removing access to playback. The docked mini player is not repeated here: the Reader already owns the bottom slot, so the two never stack. Modes: Translated only · Interleaved · Original with tap-to-translate. Translation below the safe lookahead pauses *before* speech runs out and shows "Translating…"; it never switches language mid-sentence. Seeking cancels in-flight work and restarts prefetch from the new cursor. Chapter end offers the next chapter or a completion state — never an empty page. Paginated reading is opt-in per book: one screen of text per page, tap the left third for back, the right third for forward and the middle to toggle chrome, plus a horizontal swipe. The footer shows the screen counter `n / M`; a T062 source page is separate secondary text (“стор. 42 друк.” / “print p. 42”) and is never merged into it or used interchangeably. Narration turns the page before its highlight lands; a type, rotation or Dynamic Type change re-anchors the first visible sentence, and Reduce Motion replaces the 220 ms slide with an instant change.

**5.4 Now Playing** (sheet) — cover → title, author, chapter → sentence-level chapter progress → transport → speed, voice, translation, chapter list. Progress uses **sentence ticks**, not a misleading seconds-based book duration. Cover breathes only while speaking (scale 1.0 ↔ 1.015, 2.4 s — the app's only ambient motion). Finishing the last sentence marks the book finished. Lock-screen metadata carries title, author, cover, chapter position and rate.

**5.5 Filters** (sheet) — single-select categories → multi-select tags → completion segmented control → sort → Clear link → primary "Show N books". Facets combine with AND; selections within a facet with OR. Count updates live with localised plural rules. Filter state survives opening a book and returning.

**5.6 Model manager** — compatible models first (filtered by device **RAM class** and installed state) → name, kind, size, RAM class, installed state → activate/delete → "Show all". Licence text before download. Rows expose progress, cancel, resume, retry. Checksum mismatch deletes the file and gives an explicit verification error. Deleting the active model requires choosing a replacement. Target languages are limited to the **intersection** of translation and the active TTS model (RK7).

**5.7 Voice studio — DEFERRED 2026-11-23.** Do not ship this screen. The Piper
corpus/export path was built and rejected on Ukrainian quality; Supertonic 3
cloning/fine-tune is unproven. The blueprint below is retained for a future gate
only. *(Supersedes the reference's "Voice capture" screen; see §9.)*

1. **Record a corpus** — fixed passage prompts in the app, 20–30 minutes across several sessions, saved as clean mono WAV under `Voices/<id>/corpus/`. Progress is visible and resumable, because this is a chore that spans days.
2. **Export for training** — one tap produces a ZIP (audio + `metadata.csv` in Piper's `wav|text` format) shared through Files/AirDrop to the Mac.
3. **Import the trained voice** — the resulting VITS ONNX bundle (`.onnx` + `tokens.txt` + `config.json`) arrives via Files and appears under "My voices".

Copy states plainly that training happens on the Mac and the phone only runs inference. Record is primary, Stop is destructive. If no trained voice is installed, the screen explains what to do instead of showing a disabled mystery button. No upload or sharing controls anywhere. The notice says the corpus must be your own voice.

**5.8 Settings and storage** — Reading → Narration → Translation → Models & storage → About. Per-book overrides live with the book and display their inherited value. Changing a global default never mutates a book with an explicit override. Storage separates audio / translations / models with sizes and individual purge actions; purge copy explains what is regenerable and that progress is not. Advanced prefetch and cache fields carry units and safe ranges. About states the 7-day signature reality and points at the ops doc.

---

## 6. Content, localisation, accessibility

### 6.1 Voice and writing

- **Calm and specific.** Say what happened, what is preserved, what to do next. "The model file failed verification. Download it again." — not "Something went wrong."
- **No capability theatre.** Never claim a model is installed, a voice is trained, or a translation is ready unless it is.
- **Units and estimates.** Label listening time as estimated, identify MB/GB and RAM classes, localise percentages, distinguish sentence progress from elapsed audio.
- **One action per label.** Verbs: Import books · Continue · Start over · Download model · Purge audio cache. Never "OK" where a verb fits.

### 6.2 English and Ukrainian labels (seed vocabulary)

| English | Ukrainian | Usage |
|---|---|---|
| Library | Бібліотека | Root tab, large title |
| Listen | Слухати | Primary action, new book |
| Continue | Продовжити | Resume from the persisted sentence |
| Start over | Почати спочатку | Secondary; confirm if progress is reset |
| Settings | Налаштування | Root tab |
| Next sentence | Наступне речення | Transport + VoiceOver label |
| Previous sentence | Попереднє речення | Transport + VoiceOver label |

`Localizable.xcstrings`, locale-aware formatters, plural variations. **Never** assemble a sentence by concatenating translated fragments. Size controls and rows for the *longer* of the two locales, not the English source. Set the content-language attribute on book text so VoiceOver pronounces it correctly. Search uses case- and diacritic-insensitive folding — separate from importer encoding errors (RK8).

### 6.3 Accessibility contract

| Area | Required behaviour |
|---|---|
| Dynamic Type | Lists and settings through `.accessibility3`; reading size follows its slider or the system when enabled |
| VoiceOver | Title, author, progress, chapter completion, model state, download progress and every transport action have labels + values |
| Active sentence | Exposed as a heading with "Sentence N of M"; changes announced without interrupting narration |
| Touch | ≥ 44 pt; no gesture-only essential action; long-press actions also reachable from detail controls |
| Colour/contrast | Only the pairs in §2.1; state always includes text, icon or shape; glow never carries information alone |
| Reduce Motion | No breath, shimmer, fades or animated scrolling — state and hierarchy preserved |
| Reduce Transparency | Sheets and cover scrims switch to solid charcoal |
| Focus | Visible emerald ring for keyboard/switch navigation; focus order follows visual order |

---

## 7. Brand asset protocol

- **Real covers first.** User-supplied or extracted: EPUB follows OPF `cover-image`, FB2 decodes binary image data for the cover only. Render the full 2:3 frame — no arbitrary crop.
- **Honest placeholder.** No cover → deterministic emerald→charcoal gradient from `hash(title)` + initials + title. It is a library placeholder and never presented as the publisher's cover.
- **App icon — Echo arcs.** Charcoal field `#121212`, one flat emerald `#10B981` mark: a page spine with three concentric arcs leaving it. One opaque 1024 × 1024 PNG, no alpha, in the single universal slot; Xcode derives every other size. The home-icon mark is inset 19 % inside the canvas (two 10 % reductions at the owner's request) so the platform mask never clips the arcs; the in-app mark keeps its 10 % inset. No lettering, collage or fine detail, and no hand-built dark or tinted variants — iOS 26 tints the one master; the layered set is FI-08.
- **Mark usage.** Clear space of at least 25 % of the mark's height on every side. Minimum 24 pt in app, 29 pt as an icon. Emerald-on-charcoal is the only form. **Never place the mark on an emerald fill** — its own field is charcoal, so the figure vanishes.
- **Generated graphics.** Waveforms, rings, sentence ticks, storage bars and placeholders are built in SwiftUI or vector code — never generated photographs. SF Symbols stays the source for functional icons.
- **Files.** `Books/<id>/source.<ext>`, `cover.jpg`, derived thumbnails; deleting a book removes source, text, audio cache and translation cache together. Lowercase semantic asset names (`cover-placeholder`, `app-icon-ember`). Cover thumbnails pre-rendered off the main thread; never decode full-size covers per cell. Any external asset records source page, author and licence in `assets/credits.json`.

---

## 8. Design lint and review

### 8.1 Banned by default

| Structural | Content and motion |
|---|---|
| `variant: .outline` anywhere | Emoji, mixed icon families, unlabelled icon-only controls |
| Literal colours (`Color(red:`, `.white`, `.gray`) or ad-hoc spacing in feature/domain code | Stock imagery, fabricated book covers, decorative people illustrations |
| Hand-set `.font(.system(` outside `FLXReading` / `DesignSystem` | Parallax, confetti, springy layout, motion without a state change |
| `.overlay(RoundedRectangle…stroke`, `.border(`, `.shadow(` outside `FLXShadow` | Invented metrics, fake download progress, silent fallbacks, placeholder success messages |
| Two filled primary buttons in one viewport | A light surface reachable by an appearance change |

Enforcement: T004 ships `Scripts/design-lint.sh` (grep-based) wired into the Xcode build phase, so a change introducing `Color(red:` or `variant: .outline` fails loudly instead of being caught by eye.

### 8.2 Five-dimension release review

| Dimension | Pass condition | Automatic failure |
|---|---|---|
| 1 · Visual consistency | Only semantic tokens; tonal separation; one primary action; approved radius, type, glow | A new one-off colour, border, font, card style or shadow |
| 2 · Information hierarchy | Next action obvious; book content leads; metadata secondary; one idea per section | Competing CTAs, chrome overpowering text, unexplained abbreviations |
| 3 · Interaction and resilience | Default, pressed, loading, empty, error, offline, resume, destructive all defined | Dead controls, silent failure, fake progress, duplicate import, lost position |
| 4 · Accessibility and localisation | Contrast pairs, Dynamic Type, 44 pt, VoiceOver, Reduce Motion/Transparency, Ukrainian expansion | Colour-only state, clipped text, unlabelled control, unreducible animation |
| 5 · SwiftUI fidelity | Stock FlexNative components, centralised tokens, native sheets, shared playback state, honest capability gating | Component fork, feature-level styling, a second playback state, UI promising what the engine cannot do |

**Component accepted when:** all states specified · long and empty content have a declared fate · name/value/hint/focus order defined · Reduce Motion/Transparency behaviour exists · satisfied without a fork.

**Flow ships when:** import → open → play → pause → resume is continuous · translation delay, missing model and engine failure explain themselves · cold launch restores the exact sentence and offset · cache purge preserves book and progress · English and Ukrainian labels fit without hiding an action.

---

## 9. Divergence log (this file vs `design/index.html`)

Recorded rather than silently reconciled, because a spec that quietly disagrees with its reference is worse than either alone.

| # | Item | Reference says | Reality / decision |
|---|---|---|---|
| 1 | `accentForeground` on `accent` | "approximately 7.4:1" | **6.08:1** computed (`#10B981` on `#12291F`). AA for normal text, not 7:1 — `accent` must not carry small critical text |
| 2 | Black on `emeraldDim` | "5.6:1" | **4.82:1** computed. AA by a 0.3 margin — pressed-primary labels stay ≥ 15 pt semibold |
| 3 | Contrast provenance | "carried forward… not a claim of a new audit" | Ratios in §2.1 were computed with the WCAG 2.x relative-luminance formula during this rework |
| 4 | §5.7 Voice capture | 15–30 s clip → on-device clone | **Superseded, then deferred 2026-11-23.** No zero-shot model fits (`00-analysis.md` §2.2b); Piper corpus → ONNX import rejected on Ukrainian quality. Voice studio is not shipped pending a Supertonic 3 gate |
| 5 | §09 "open constraint" callout | cloning "not yet proven" | Settled as *not possible on device*; the residual risk moved from inference to training quality (RK1) |
| 6 | Relative doc links | `00-analysis.md` etc. resolve next to `design/` | Docs live in `docs/`; correct targets are `../docs/*.md`. Left unfixed in the reference to keep it a faithful artifact |

`design/index.html` was edited only for items 1, 2, 4 and 5 (factual or capability errors). Its structure, palette, tokens, motion and screen blueprints remain the canonical visual source.

---

## 10. Portability (moot — SwiftUI confirmed)

The token table, ratios, three rules and motion table are framework-independent by construction. If SwiftUI were ever rejected, only §3 changes: `FLXColorTokens` → `ThemeData.colorScheme`, `FLXShadowLevel` → a `BoxShadow` list, `FLXCard` → `Card(elevation: 0)`, emerald glow → `BoxShadow(color: primary.withOpacity(.32), blurRadius: 18, offset: (0, 8))`. Recorded so the palette survives a rewrite; not a plan.
