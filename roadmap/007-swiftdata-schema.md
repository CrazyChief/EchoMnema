# T007 — Define the SwiftData model layer

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 001 |
| Unblocks | 008, 009 |
| Status | `todo` |

**Objective.** All nine entities from docs/01-architecture.md §3 persist through an in-memory container in tests.

## Files

- Create: `BookReader/Domain/Models/{Book,Chapter,ReadingProgress,Category,Tag,BookSettings,VoiceProfile,InstalledModel}.swift`
- Create: `BookReader/Domain/Storage/ModelContainer+App.swift`
- Test: `BookReaderTests/ModelSchemaTests.swift`

## Steps

1. Implement the entities exactly as specced, including cascade rules and many-to-many for `categories`/`tags`.
2. Provide a `ModelContainer` factory that accepts an in-memory config for tests.
3. Write tests: insert a Book with 3 chapters, 2 tags, 1 category, a progress row; save; re-fetch; assert relationships and counts.

## Verification

- [ ] `xcodebuild test -only-testing:BookReaderTests/ModelSchemaTests` → passes
- [ ] Deleting a Book in a test removes its chapters (cascade verified)

## Notes

`@Attribute(.unique)` on `id` prevents duplicate rows after re-import. Do not model caches in SwiftData — audio/translation caches are files (task 043).
