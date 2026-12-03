import Foundation

/// Fixtures that are deliberately absent from the published repository.
///
/// The layout, running-head and PDF-chaptering suites assert against real
/// commercial editions stored in `debug/books/`, which is git-ignored and was
/// never published (see `docs/evidence/README.md`). Those tests stay enabled on
/// a machine that has the books, and report as skipped everywhere else, so a
/// fresh clone and CI both stay green without pretending the fixtures exist.
enum TestFixtures {
    static var hasBooks: Bool {
        FileManager.default.fileExists(
            atPath: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("debug/books")
                .path
        )
    }
}
