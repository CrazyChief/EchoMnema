import Foundation
import Testing
@testable import BookReader

@Suite("NarrationTextNormalizer")
struct NarrationTextNormalizerTests {
    private let cases: [(input: String, expected: String)] = [
        ("сво- їм", "своїм"),
        ("Це сво- їм словом.", "Це своїм словом."),
        ("будь-який", "будь-який"),
        ("по-українськи", "по-українськи"),
        ("— Привіт", "— Привіт"),
        ("– Привіт", "– Привіт"),
        ("- Привіт", "- Привіт"),
        ("2020-2021", "2020-2021"),
        ("Київ-Могилянська", "Київ-Могилянська"),
        ("ISO-8859", "ISO-8859"),
        ("сво\u{00AD}їм", "сво\u{00AD}їм"),
        ("сво\u{00AD}\nїм", "своїм"),
        ("сво‑ їм", "своїм"),
        ("сво-\nїм", "своїм"),
        ("Київ-\nМогилянська", "Київ-\nМогилянська"),
    ]

    @Test func joinsOnlyWordsBrokenAcrossWhitespace() {
        for (input, expected) in cases {
            #expect(
                NarrationTextNormalizer.joinHyphenated(input) == expected,
                "input: \(input.debugDescription)"
            )
        }
    }
}
