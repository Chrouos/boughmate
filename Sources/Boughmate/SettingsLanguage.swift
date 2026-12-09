import Foundation

/// The interface language, chosen in Settings → General independently of the system language.
///
/// Interface text is written in Traditional Chinese, which doubles as the lookup key. Other
/// languages read `Resources/Localization/<code>.lproj/Localizable.strings`; text with a value
/// in it uses `format(_:_:)` so each language can place the value where its grammar needs it.
enum SettingsLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case traditionalChinese = "zh-TW"
    case japanese = "ja"

    var id: Self { self }

    var name: String {
        switch self {
        case .english: "English"
        case .traditionalChinese: "繁體中文"
        case .japanese: "日本語"
        }
    }

    var locale: Locale { Locale(identifier: rawValue) }

    /// The folder holding the `.lproj` tables: the app bundle's Resources, or beside a source build.
    static var directory: URL? {
        Bundle.main.url(forResource: "Localization", withExtension: nil)
            ?? Bundle.main.executableURL?.deletingLastPathComponent()
                .appending(path: "Localization", directoryHint: .isDirectory)
    }

    /// The translations for this language; empty for Traditional Chinese, whose text is the key.
    var table: [String: String] {
        Self.tables[self] ?? [:]
    }

    func text(_ traditionalChinese: String) -> String {
        table[traditionalChinese] ?? traditionalChinese
    }

    /// Translates a format string such as `"上次更新 %@"`, then fills in its values.
    func format(_ traditionalChinese: String, _ arguments: CVarArg...) -> String {
        String(format: text(traditionalChinese), locale: locale, arguments: arguments)
    }

    static func loadTable(_ language: SettingsLanguage, from directory: URL? = directory) -> [String: String] {
        guard language != .traditionalChinese,
              let file = directory?.appending(path: "\(language.rawValue).lproj/Localizable.strings"),
              let table = NSDictionary(contentsOf: file) as? [String: String] else { return [:] }
        return table
    }

    private static let tables: [SettingsLanguage: [String: String]] = Dictionary(
        uniqueKeysWithValues: allCases.map { ($0, loadTable($0)) }
    )
}
