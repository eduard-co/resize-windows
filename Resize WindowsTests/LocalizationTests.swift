// Tests are small programs that check the app for us. The ones in this file check that every text
// in the app has a translation, so that nobody sees half English and half Romanian.

import XCTest

/// Checks that no text in the app was left untranslated.
///
/// All the app's text is in one file, `Localizable.xcstrings`: a long list with each English text
/// and its translations. If a translation is missing, the app doesn't complain, it just shows
/// English. So these tests read the list and complain for us.
///
/// `Catalog.json` in this folder is a link (a shortcut) to that file. Building the tests puts a
/// copy of the list next to them, where they can read it.
final class LocalizationTests: XCTestCase {
    /// The languages to check, by their short codes. "ro" is Romanian.
    private let languages = ["ro"]

    /// Does every text have a finished translation in every language?
    func testEveryTextIsTranslated() throws {
        // Step 1: find the list and read it. The test fails here if the list is missing or empty.
        let url = try XCTUnwrap(
            Bundle(for: Self.self).url(forResource: "Catalog", withExtension: "json"))
        let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
        XCTAssertFalse(catalog.strings.isEmpty)

        // Step 2: go through the texts one by one. `key` is the text's name in the list, which is
        // usually the English text itself.
        for (key, entry) in catalog.strings {
            // Xcode marks a text as "stale" when the code no longer uses it, so it can be deleted.
            XCTAssertNotEqual(entry.extractionState, "stale", "No longer in the code: \(key)")

            // Some texts stay the same in every language, like the app's name. Skip those.
            guard entry.shouldTranslate ?? true else { continue }

            for language in languages {
                // Step 3: there must be a finished translation, and it can't be blank.
                let unit = entry.localizations?[language]?.stringUnit
                guard let unit, unit.state == "translated", !unit.value.isEmpty else {
                    XCTFail("\(language) is missing: \(key)")
                    continue
                }

                // Step 4: the translation needs as many blanks to fill in as the English.
                let source = entry.localizations?["en"]?.stringUnit?.value ?? key
                XCTAssertEqual(
                    placeholderCount(unit.value), placeholderCount(source),
                    "\(language) fills in a different number of values: \(key)")
            }
        }
    }

    /// The list can be perfect and still not help if the finished app doesn't contain the language.
    /// So this looks inside the app for each language's file.
    func testTheAppIncludesEveryLanguage() {
        for language in languages {
            XCTAssertNotNil(
                Bundle.main.url(
                    forResource: "Localizable", withExtension: "strings", subdirectory: nil,
                    localization: language),
                "The app has no text for \(language)")
        }
    }

    /// Counts the blanks in a text. In "Resized to %@.", the `%@` is a blank that the app fills in
    /// with a size. Every blank has one @, and the app's text uses @ for nothing else, so counting
    /// the @ signs is enough. Cutting a text at each @ gives one piece more than there are @ signs.
    private func placeholderCount(_ text: String) -> Int {
        text.components(separatedBy: "@").count - 1
    }
}

/// The shape of the list, so that Swift knows how to read it. The names match those in the file. A
/// question mark means that the file may leave that part out.
private struct Catalog: Decodable {
    /// All the texts. You look one up by its name, as in a dictionary.
    let strings: [String: Entry]

    /// One text in the app, with its translations by language code.
    struct Entry: Decodable {
        let extractionState: String?
        let shouldTranslate: Bool?
        let localizations: [String: Localization]?
    }

    /// The text in one language.
    struct Localization: Decodable {
        let stringUnit: StringUnit?
    }

    /// The words themselves, and whether the translation is finished.
    struct StringUnit: Decodable {
        let state: String
        let value: String
    }
}
