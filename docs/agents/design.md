# Design contract

Parent: [AGENTS.md](../../AGENTS.md)

- Every UI task has a **Design contract** block naming exact anchors; it is mandatory. Satisfying the steps but ignoring the contract is not done.
- Visual source of truth: [`design/index.html`](../../design/index.html) — open it in a browser.
- Implementation half: [`docs/03-design-spec.md`](../03-design-spec.md) — tokens, computed ratios, SwiftUI mapping, banned patterns.
- On design **numbers**, `03-design-spec.md` wins; its §9 logs divergences from the reference.
- Product behaviour comes from `02-features.md`; platform facts from `00-analysis.md`.

## Rules

- Semantic tokens only: no literal colours (`Color(red:`, `.white`, `.gray`), no ad-hoc spacing or radii.
- No borders, ever. Separation comes from tonal steps and glow.
- One filled emerald primary action per viewport; exactly one `.primary` button.
- The book is the interface: reading chrome recedes, only the spoken sentence moves.

## Banned patterns

Full list: `03-design-spec.md` §8.1 (structural and content/motion). `Scripts/design-lint.sh` (T004) enforces a grep subset as the first Run Script build phase:
`.outline` variant · `Color(red:` · `.font(.system(` outside `DesignSystem/` and `FLXReading` · `.shadow(` · `.overlay(…stroke` · `.border(`.

Release review is the five-dimension gate in §8.2.
