import Foundation

enum PathSanitizer {
    private static let invalid = CharacterSet(charactersIn: "/\\?%*|\"<>:")

    static func sanitize(_ input: String) -> String {
        let cleanedScalars = input.unicodeScalars.compactMap { scalar -> Unicode.Scalar? in
            if CharacterSet.controlCharacters.contains(scalar) {
                return nil
            }
            if invalid.contains(scalar) {
                return "_"
            }
            return scalar
        }
        let text = String(String.UnicodeScalarView(cleanedScalars)).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "Unknown" : text
    }
}
