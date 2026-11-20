# T007 — Define the SwiftData model layer

| | |
|---|---|
| Phase | P0 — Foundations |
| Depends on | 001 |
| Unblocks | 008, 009 |
| Status | `done` |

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

- [x] `xcodebuild test -scheme BookReader -destination 'platform=iOS Simulator,name=iPhone 15,OS=17.5' -only-testing:BookReaderTests/ModelSchemaTests` → passes: 2 tests, `TEST SUCCEEDED` (also on iOS 17.5)
- [x] Deleting a Book in a test removes its chapters (cascade verified): `deletingBookCascadesToChapters` asserts 0 books, chapters, progress and settings after delete

## Notes

`@Attribute(.unique)` on `id` prevents duplicate rows after re-import. Do not model caches in SwiftData — audio/translation caches are files (task 043).

`docs/01-architecture.md` §3 defines eight models; `CustomVoice` lives in `VoiceProfile.swift`. iOS 17.5 SwiftData ignores `.cascade` on `ModelContext.delete` (verified with a minimal model on that runtime), so `Book.delete(from:)` removes owned rows explicitly; the relationship still declares `.cascade`.
