# T006 — Install the remaining FLX components

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 005 |
| Unblocks | 008 |
| Status | `todo` |

**Objective.** All components named in design-spec §5 exist.

## Files

- Create: `BookReader/DesignSystem/Components/FLX{List,Item,Search,Picker,Slider,Toggle,Sheet,Empty,ProgressView,TextField,TextEditor,SegmentedControl,Skeleton,Toast}*.swift`

## Steps

1. From `BookReader/`: `npx shadcn@latest add` for each of: `ios-list ios-item ios-search ios-picker ios-slider ios-toggle ios-sheet ios-empty ios-progress-view ios-text-field ios-text-editor ios-segmented-control ios-skeleton ios-toast`.
2. Build after every 3–4 components.
3. Confirm each component's usage example compiles on a scratch screen.

## Verification

- [ ] Build succeeds with all 14 present
- [ ] `ls BookReader/DesignSystem/Components | wc -l` matches the installed set

## Notes

`FLXSearch` and `FLXSheet` pull in more environment plumbing than the rest — install them last in this batch so earlier failures stay isolated.
