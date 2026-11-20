import Foundation

enum EncodingDetector {
    /// CP866 has no `String.Encoding` constant, so it comes from CoreFoundation.
    static let cp866 = String.Encoding(
        rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.dosRussian.rawValue)
        )
    )

    private static let plausibleThreshold = 0.8

    /// Returns the first decoding that does not fail. An override wins over auto-detection
    /// when it can decode the data; otherwise detection continues.
    static func decode(_ data: Data, override: String.Encoding? = nil) -> (String, String.Encoding) {
        if let override, let text = String(data: data, encoding: override) {
            return (strippingBOM(text), override)
        }

        if data.starts(with: [0xEF, 0xBB, 0xBF]),
           let text = String(data: data.dropFirst(3), encoding: .utf8) {
            return (strippingBOM(text), .utf8)
        }
        if data.starts(with: [0xFF, 0xFE]),
           let text = String(data: data.dropFirst(2), encoding: .utf16LittleEndian) {
            return (strippingBOM(text), .utf16LittleEndian)
        }
        if data.starts(with: [0xFE, 0xFF]),
           let text = String(data: data.dropFirst(2), encoding: .utf16BigEndian) {
            return (strippingBOM(text), .utf16BigEndian)
        }

        if let text = strictUTF8(data) {
            return (text, .utf8)
        }

        // Both single-byte encodings decode almost any input, so pick the one whose
        // non-ASCII characters look like text rather than box-drawing garbage.
        if let (text, encoding) = bestSingleByteDecoding(data) {
            return (text, encoding)
        }

        for encoding in [String.Encoding.utf16LittleEndian, .utf16BigEndian] {
            guard let text = String(data: data, encoding: encoding),
                  score(text) >= plausibleThreshold else { continue }
            return (strippingBOM(text), encoding)
        }

        return (String(decoding: data, as: UTF8.self), .utf8)
    }

    private static func strictUTF8(_ data: Data) -> String? {
        // `String(decoding:)` never fails and returns U+FFFD, so the nil check is the point.
        guard let text = String(data: data, encoding: .utf8),
              !text.contains("\u{FFFD}"),
              !text.contains("\0") else { return nil }
        return strippingBOM(text)
    }

    private static func bestSingleByteDecoding(_ data: Data) -> (String, String.Encoding)? {
        var best: (text: String, encoding: String.Encoding, score: Double)?
        for encoding in [String.Encoding.windowsCP1251, cp866] {
            guard let text = String(data: data, encoding: encoding) else { continue }
            let value = score(text)
            if value > (best?.score ?? plausibleThreshold) {
                best = (text, encoding, value)
            }
        }
        guard let best else { return nil }
        return (best.text, best.encoding)
    }

    /// Ignores ASCII because both single-byte candidates decode it identically; only the
    /// non-ASCII characters tell CP1251 and CP866 apart.
    private static func score(_ text: String) -> Double {
        let nonASCII = text.unicodeScalars.filter { !$0.isASCII }
        let candidates: [Unicode.Scalar] = nonASCII.isEmpty ? Array(text.unicodeScalars) : Array(nonASCII)
        guard !candidates.isEmpty else { return 0 }
        let plausible = candidates.filter(isPlausible).count
        return Double(plausible) / Double(candidates.count)
    }

    private static func isPlausible(_ scalar: Unicode.Scalar) -> Bool {
        if scalar.isASCII {
            return scalar == "\n" || scalar == "\r" || scalar == "\t"
                || (0x20...0x7E).contains(scalar.value)
        }
        if (0x0400...0x04FF).contains(scalar.value) || (0x00C0...0x024F).contains(scalar.value) {
            return scalar.properties.isAlphabetic
        }
        switch scalar.value {
        case 0x00A0, 0x00AB, 0x00BB, 0x2010...0x2015, 0x2018...0x201F, 0x2026:
            return true
        default:
            return scalar.properties.isWhitespace
        }
    }

    private static func strippingBOM(_ text: String) -> String {
        text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
    }
}
