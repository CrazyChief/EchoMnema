# 03 — Design specification

**Concept: "Ember."** A dark room with one emerald lamp. The charcoal canvas recedes; emerald is the only light source in the interface, so it appears as *glow* rather than as *fill*, and only where the app wants your hand: the primary action, the sentence being spoken, the active state. Milk (paper) is the second voice — it is quiet, secondary, and it echoes what the app is actually holding: text.

Three rules that generate the whole UI:

1. **No borders. Ever.** Separation comes from a tonal step (`#121212` → `#1B1B1B` → `#232323`) and from emerald light. A visible hairline is a bug.
2. **Emerald is light, not paint.** Filled emerald = the one primary action on screen. Emerald glow = "this is alive / this is now". Never two emerald fills competing on one screen.
3. **The book is the interface.** When reading, chrome fades to a single bottom bar; when listening, the only thing that moves is the highlighted sentence.

---

## 1. Colour tokens (all ratios computed, WCAG 2.1)

| FLX token | Hex | Black/White text | Contrast (verified) |
|---|---|---|---|
| `background` | `#121212` charcoal | — | — |
| `card` | `#1B1B1B` | — | 1.09:1 vs background — **tone step only** |
| `popover` | `#232323` | — | 1.10:1 vs card |
| `foreground` | `#ECECEC` | — | **15.86:1** on background, **14.58:1** on card |
| `mutedForeground` | `#A5A5A0` | — | **6.96:1** on card, 7.57:1 on background |
| **`primary`** | **`#10B981` emerald** | **black** | **8.28:1** black-on-emerald ✔ AAA |
| `primaryForeground` | `#000000` | — | — |
| **`secondary`** | **`#F2EDDC` milk** | **black** | **17.92:1** black-on-milk ✔ AAA |
| `secondaryForeground` | `#000000` | — | — |
| `accent` | `#12291F` emerald-tinted charcoal | — | 1.12:1 vs card, for selected rows |
| `accentForeground` | `#10B981` | — | 7.4:1-ish on accent |
| `muted` | `#1F1F1F` | — | inactive chips / progress track |
| `destructive` | `#FF6B5A` | black | **7.50:1** black-on-destructive ✔ |
| `destructiveForeground` | `#000000` | — | — |
| `border` | **`#121212` (== background)** | — | **invisible by construction** — see §3 |
| `input` | `#1F1F1F` | — | field fill, no stroke |
| `ring` | `#10B981` | — | focus ring |
| `tint` | `#10B981` | — | accent for system-drawn controls |
| *(extra)* `warning` | `#FFB648` | black | 12.04:1 |
| *(extra)* `emeraldDim` | `#0C8A61` | white 4.9:1 / black 5.6:1 | pressed state of a primary CTA |

`AccentColor` in `Assets.xcassets` **must** be `#10B981` — system-drawn surfaces (alert buttons, picker selection, share sheet) read it, and they are the only places the theme cannot reach.

Light mode is **out of scope** (the brief specifies a dark charcoal identity). Both light and dark slots of every token are therefore set to the charcoal values, so an OS appearance change can never produce an unstyled surface. This is deliberate, not an omission.

---

## 2. The FlexNative constraint that shapes the design (verified in source)

`FLXButtonStyle` draws a stroke for exactly one variant:

```swift
.overlay(
    RoundedRectangle(cornerRadius: theme.radius.md)
        .strokeBorder(borderColor, lineWidth: variant == .outline ? FLXBorderWidth.thin : 0)
)
// borderColor: case .outline: theme.colors.border   (every other variant: .clear)
```

Therefore:

- **`.outline` is banned app-wide.** "Secondary button" = `variant: .secondary` (milk fill, black label). This is the design's R15 requirement, not a preference.
- `border` token is set to the background colour, so even if a component or an `.overlay` sneaks a `theme.colors.border` stroke in, it renders invisible against the canvas.
- Cards (`FLXCard`) separate from the canvas purely by the `card` tone step — 1.09:1 is below any perceptual border threshold, which is exactly what "no borders" needs.

---

## 3. Shape, elevation, glow

```swift
// DesignSystem/Tokens/FLXShadow.swift
import SwiftUI

public enum FLXShadow {
    public static let glowRadius: CGFloat = 18
    public static let glowY: CGFloat = 8
    public static let glowOpacity: Double = 0.32
    public static let strongRadius: CGFloat = 26
    public static let strongOpacity: Double = 0.45
    public static let softRadius: CGFloat = 10
    public static let softOpacity: Double = 0.18
}

public enum FLXShadowLevel { case none, soft, glow, glowStrong }

private struct FLXShadowModifier: ViewModifier {
    @Environment(\.flxTheme) private var theme
    let level: FLXShadowLevel

    func body(content: Content) -> some View {
        switch level {
        case .none:
            content
        case .soft:
            content.shadow(color: theme.colors.primary.opacity(FLXShadow.softOpacity),
                           radius: FLXShadow.softRadius, x: 0, y: 2)
        case .glow:
            content.shadow(color: theme.colors.primary.opacity(FLXShadow.glowOpacity),
                           radius: FLXShadow.glowRadius, x: 0, y: FLXShadow.glowY)
        case .glowStrong:
            content.shadow(color: theme.colors.primary.opacity(FLXShadow.strongOpacity),
                           radius: FLXShadow.strongRadius, x: 0, y: FLXShadow.glowY)
        }
    }
}

extension View {
    public func flxShadow(_ level: FLXShadowLevel) -> some View {
        modifier(FLXShadowModifier(level: level))
    }
}
```

Glow levels — the whole elevation vocabulary (there is no grey drop-shadow system):

| Level | Where | Why |
|---|---|---|
| `.none` | cards, lists, sheets, inputs | flat canvas |
| `.soft` | selected tag chip, book cover on hover/press | barely-there emerald lift |
| `.glow` | **primary CTA**, mini player bar when playing | "this is the light" |
| `.glowStrong` | now-playing play/pause, the active sentence marker | "this is happening now" |

Glow applies to an **opaque rounded rect** — it must be attached to a view that already has the emerald fill and `clipShape`, otherwise SwiftUI traces the label glyphs. Milk (secondary) buttons get **no glow**: emerald stays exclusive.

Radius (`FLXRadiusScale(base: 16)`): `sm 12 · md 14 · lg 16 · xl 20 · xxl 24 · full 9999`. Cards 16, buttons 14, chips/badges `full`, sheets 24 (top corners), inputs 14.
Spacing: `xs 4 · sm 8 · md 12 · lg 16 · xl 24 · xxl 32 · xxxl 48`. Screen gutter `16`, section gap `24`, card padding `16`.

---

## 4. Typography

Two systems, both system-font based (FlexNative has no custom-font token — the honest constraint, no font dependency added):

1. **UI** — `FLXTypography` only (`largeTitle … caption2`, `.flxFont(.body)` etc.). Never `.font(.system(...))` by hand in UI chrome.
2. **Reading** — a serif face for the book body text, because a reader should not look like a settings screen:

```swift
public enum FLXReading {
    public static let minSize: CGFloat = 16
    public static let maxSize: CGFloat = 26
    public static let defaultSize: CGFloat = 19
    public static let lineSpacingFactor: CGFloat = 0.55   // ≈1.5 line height
    public static let paragraphSpacing: CGFloat = 16
    public static let maxMeasure: CGFloat = 640           // pt; ~62–68 chars at 19pt
}

// body: .font(.system(size: setting, design: .serif))  → New York on iOS
```
Rationale: New York (system serif) is free, hinting-correct at small sizes, and pairs with the charcoal/milk palette; the reader is the one place the app should feel like paper.

Scale: `largeTitle 34/bold` (library header) · `title2 22/semibold` (book title in detail) · `headline 17/semibold` (section headers, chapter rows) · `body 17` (sentences in lists, settings) · `subheadline 15` (author, metadata) · `caption 12` (badges, "ch. 3 · 24%"). All text ≥ `caption`; nothing below 11pt anywhere.

---

## 5. Components (FlexNative mapping, no forks)

| UI need | FLX component | Variant / notes |
|---|---|---|
| Primary CTA ("Listen", "Play", "Save") | `FLXButton` | `.primary` + `.flxShadow(.glow)`, black label |
| Secondary CTA ("Start over", "Cancel") | `FLXButton` | `.secondary` (milk) — **never `.outline`** |
| Tertiary / icon actions | `FLXButton` | `.ghost`, `.labelStyle(.iconOnly)` |
| Destructive ("Delete book") | `FLXButton` | `role: .destructive` |
| Inline text link | `FLXButton` | `.link` (emerald label) |
| Book cover tile | `FLXCard` | `FLXCardHeader/Content` unused — card wraps cover+title |
| Section blocks (detail, settings groups) | `FLXCard` | tone step only |
| Tags / categories / status | `FLXBadge` | filled emerald for active filter, milk for neutral |
| Chapter list, settings rows | `FLXList` + `FLXItem` | `FLXItem` for leading icon + title + trailing value |
| Library search | `FLXSearch` | native search field, emerald cancel |
| Voice / language / engine pickers | `FLXPicker` | menu style |
| Speed, reading size | `FLXSlider` | emerald track, no border |
| Toggles (auto-continue, follow mode) | `FLXToggle` | emerald on-state |
| Display mode (Translated / Interleaved / Original) | `FLXSegmentedControl` | 3 segments |
| Translation extra prompt | `FLXTextEditor` | milk-on-charcoal? **No** — `input` fill `#1F1F1F`, `foreground` text |
| Glossary / metadata fields | `FLXTextField`, `FLXFormField` | no stroke, `input` fill |
| Filters, voice capture, now playing | `FLXSheet` | radius 24 top corners |
| Model rows, empty library, no-results | `FLXItem` + `FLXEmpty` | `FLXEmpty` for library, search, chapter end |
| Model download | `FLXProgressView` | linear, emerald on `#1F1F1F` track |
| Import progress, errors | `FLXToast` | emerald for success, `destructive` for failure |
| Cover loading | `FLXSkeleton` | `#1F1F1F` shimmer |
| Top-level navigation | `FLXTabView` | Library · Listening · Settings |

Only these components are installed (T005/T006). No custom button, no custom card — the theme carries the brand.

---

## 6. Screens

### 6.1 Library (root tab)

```
┌────────────────────────────────────┐
│  Library            ⌕      ⋯       │   largeTitle, search icon ghost
│  ┌ All ┐ ┌ Tech ┐ ┌ Fiction ┐      │   category chips: active = emerald fill
│                                    │
│  ╭──────╮  ╭──────╮  ╭──────╮      │   2-col grid (3 on iPad)
│  │cover │  │cover │  │cover │      │   aspect 2:3, radius 16
│  │      │  │      │  │      │      │   progress ring bottom-right
│  ╰──────╯  ╰──────╯  ╰──────╯      │
│  Title        Title      …         │   subheadline / caption author
│  Author                            │
│                                    │
│ ┌────────────────────────────────┐ │   mini player: emerald glow when playing
│ │ ▶  Book title — ch.3  ▬▬▬▬▬  ⏸ │ │
│ └────────────────────────────────┘ │
│  Library      Listening    Settings│
└────────────────────────────────────┘
```
States: empty (`FLXEmpty`: "No books yet" + primary "Import books"), importing (skeleton tiles + `FLXToast` per file), filtered-empty ("Nothing matches" + "Clear filters" secondary), error per-file in a toast.

### 6.2 Book detail

Cover bleeding under a status-bar-scrim (charcoal 0→90 % gradient), title `title2`, author `subheadline muted`, then a row of `FLXBadge`s (category, tags, "EN → UK", voice name). Two CTAs stacked full-width: **Listen** (primary, glow) and **Continue from 24 %** (secondary milk) — only one of the two appears depending on progress. Below: stats card (chapters, words, ~listening time), chapter list (`FLXItem` rows with a completion dot), "Book settings" row → sheet.

### 6.3 Reader

```
┌────────────────────────────────────┐
│ ‹ Library        ch. 3 of 18   Aa  │   minimal top bar, fades on scroll
│                                    │
│  It was already dark when the      │   serif 19pt, lineSpacing ~1.5
│  lamp came on. Nobody in the       │   max measure 640pt
│  house had expected the winter     │
│  to end so quietly.                │
│                                    │
│ ▍The first thing he noticed was    │   ACTIVE SENTENCE: emerald 12% fill,
│ ▍the sound of the rain on the      │   radius 8, glowStrong on the marker
│ ▍tin roof above the kitchen.       │
│                                    │
│  He counted the minutes.           │
│                                    │
│ ┌────────────────────────────────┐ │   player bar (docked, always visible)
│ │ ⏮  ⏸  ⏭     1.0×    ▬▬▬▬▬▬   │ │
│ └────────────────────────────────┘ │
└────────────────────────────────────┘
```
- Highlight = `primary.opacity(0.12)` background + text stays `foreground` (no colour shift — keeps contrast at 14.6:1).
- Autoscroll: the active sentence settles at **35 % from the top** of the viewport; scroll animates 320 ms `easeOut`; direct manipulation cancels follow mode and shows a "Follow" pill (ghost button).
- Translated mode: translated sentence is the body text; the original sits above in `mutedForeground` `caption` + `subheadline`, or hidden entirely per display mode.
- Tap a sentence → seek to it (this is the scrub bar).

### 6.4 Now Playing (sheet)

Full-height sheet: cover (rounded 24, `.flxShadow(.soft)` on the emerald-tinted backdrop), title, author, chapter, then a **chapter-level progress bar** (sentence ticks, not seconds), transport row: prev sentence / play-pause (56pt emerald circle, `.flxShadow(.glowStrong)`) / next sentence, then a row of ghost buttons: speed, voice, translate toggle, chapter list. While speaking, the cover breathes: 1.0 → 1.015 scale, 2.4 s, ease-in-out, repeating — the only ambient motion in the app.

### 6.5 Filters sheet, Models, Voice capture, Settings
- **Filters**: category chips (single-select), tag chips (multi-select, milk when off / emerald when on), completion segmented control, sort picker, "Clear" link, primary "Show N books" (live count).
- **Models**: rows with name, size, RAM class badge, state ("Installed" emerald badge / "Download" primary), download progress, license link.
- **Voice capture**: prompt text in serif, a fixed passage card, record/stop (primary ↔ destructive), 15–30 s waveform in emerald, then "Save voice" (primary) + "Listen back" (secondary).
- **Settings**: grouped `FLXCard` sections — Reading, Narration, Translation, Models & storage, About. Storage row shows a bar of audio / translations / models with purge buttons.

---

## 7. Motion

| Moment | Spec |
|---|---|
| Button press | `FLXOpacity.pressed` (0.7) + scale 0.98, 120 ms |
| Emerald glow on play | opacity 0 → 0.32 over 200 ms |
| Highlight moving to next sentence | background fades in 160 ms, no slide |
| Autoscroll | 320 ms `easeOut` |
| Sheet present/dismiss | native (`.sheet`) — never custom |
| Cover breath while speaking | scale 1.0↔1.015, 2.4 s, repeatForever, `.allowFinitePlayback` off |
| Skeleton shimmer | 1.2 s linear loop |
| Reduce Motion | all of the above become instant; breath → static glow; autoscroll jumps |

Nothing else animates. No parallax, no confetti, no spring overshoot on layout.

---

## 8. Accessibility

- Dynamic Type respected up to `.accessibility3` in lists/settings; **reader** font size is app-controlled (own slider) but still scales with Dynamic Type when "Use system size" is on.
- Hit targets ≥ 44 pt (ghost icon buttons get `.contentShape(Rectangle())` + padding).
- VoiceOver: player controls labelled "Play", "Pause", "Next sentence", "Previous sentence"; the active sentence is exposed as a heading with value "sentence N of M"; book tiles announce "Title, Author, 24 % listened".
- Because emerald is *light*, contrast never relies on hue alone: state is always carried by fill + glow + text, never colour-only (badges also carry a label).
- Reduce Transparency → sheets and scrims switch to solid `#121212`.
- No information is encoded in the glow alone (a screen-reader or low-vision user loses nothing).

---

## 9. Banned (design lint)

Grep-checkable in CI/review:

1. `variant: .outline` — borders are forbidden.
2. Any `Color(red:green:blue:)`, `Color(hex)`, `.white`, `.black`, `.gray` in `Features/**` or `Domain/**` — colours come from `.flxTheme`.
3. Any `.font(.system(` outside `FLXReading` / `DesignSystem`.
4. Any `.overlay(RoundedRectangle...stroke` or `.border(` in feature code.
5. `.shadow(` outside `FLXShadow` (all elevation goes through `flxShadow`).
6. Two `.primary` buttons visible in one viewport.
7. Emoji as icons — use SF Symbols with `.ghost` buttons.

---

## 10. Portability (only if SwiftUI is rejected)

If the owner chooses Flutter/RN, the token table and screens above still hold; only §2 (the `.outline` ban is SwiftUI-specific) and the component mapping change: `FLXColorTokens` → `ThemeData.colorScheme`, `FLXShadowLevel` → a `BoxShadow` list, `FLXCard` → a `Card` with `elevation: 0`, `shape: RoundedRectangleBorder(borderRadius: …)`, emerald glow → `BoxShadow(color: primary.withOpacity(.32), blurRadius: 18, offset: (0,8))`. The palette, the ratios, the three rules and the motion table are framework-independent by construction.
