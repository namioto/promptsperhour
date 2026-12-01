import Foundation

/// UI language choice, applied through the SwiftUI locale without a restart
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, en, ko, ja
    case zhHans = "zh-Hans", zhHant = "zh-Hant"
    case es, ptBR = "pt-BR", de, fr

    private static let defaultsKey = "appLanguage"

    var id: String { rawValue }

    static var stored: AppLanguage {
        UserDefaults.standard.string(forKey: defaultsKey).flatMap(AppLanguage.init(rawValue:)) ?? .system
    }

    func store() {
        UserDefaults.standard.set(rawValue, forKey: Self.defaultsKey)
    }

    /// Locale for string lookup; for system, the bundled localization matching macOS preferred languages
    var locale: Locale {
        Locale(identifier: self == .system ? Bundle.main.preferredLocalizations.first ?? "en" : rawValue)
    }

    /// String from this language's table, for AppKit text that ignores the SwiftUI locale
    func localized(_ key: String) -> String {
        let bundle = Bundle.main.path(forResource: locale.identifier, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        return bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    /// Picker label; each language is named in itself
    var displayName: String {
        switch self {
        case .system: "System"
        case .en: "English"
        case .ko: "한국어"
        case .ja: "日本語"
        case .zhHans: "简体中文"
        case .zhHant: "繁體中文"
        case .es: "Español"
        case .ptBR: "Português (Brasil)"
        case .de: "Deutsch"
        case .fr: "Français"
        }
    }
}
