# Architecture invariants

Parent: [AGENTS.md](../../AGENTS.md)

Module map, data model, narration pipeline and folder layout: [docs/01-architecture.md](../01-architecture.md).

- **One cursor owner.** `PlaybackCoordinator` is the only writer of `(chapter, sentence)`. TTS and translation read it; nothing else advances it.
- **Actors off the main thread.** Ingestion, TTS and translation are `actor`s. Main thread: UI + audio graph only.
- **Models are unloadable.** Every engine has `load()` / `unload()`; the coordinator unloads on memory warning or idle timeout.
- **Cache-or-derive.** Extracted text, translations and synthesised audio are content-hash caches. Deleting a cache never loses a book.
- **The sentence is the unit.** `SentenceID` keys the cursor, TTS chunk, translation and cache. That is what keeps the cursor on the spoken sentence.
- **Capability before promise.** UI exposes only installed models and languages the engine actually supports.
