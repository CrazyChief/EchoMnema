# T005 — Install FLX components: button, card, badge, tab view

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 002 |
| Unblocks | 006, 008 |
| Status | `todo` |

**Objective.** The four components that carry the brand are available in the app target.

## Files

- Create: `BookReader/DesignSystem/Components/FLX{Button,Card,Badge,TabView}*.swift`

## Steps

1. From `BookReader/`: `npx shadcn@latest add @swiftui-flx/ios-button @swiftui-flx/ios-card @swiftui-flx/ios-badge @swiftui-flx/ios-tab-view` (add one at a time if the CLI rejects the batch).
2. Build after each component so a failure is attributable.
3. Add a scratch screen (not shipped) showing every button variant to confirm `.primary` is emerald with a black label and `.outline` draws a hairline.

## Verification

- [ ] Build succeeds
- [ ] `.primary` renders `#10B981` with black text; `.secondary` renders `#F2EDDC` with black text
- [ ] `.outline` visually shows its stroke — confirming why design-spec §2 bans it

## Notes

Never edit these component files. Every brand change belongs in `FLXTheme+Ember`, or it will be lost on the next CLI update.
