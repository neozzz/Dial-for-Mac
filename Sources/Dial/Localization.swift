import Foundation

enum AppLanguage: String, CaseIterable {
    case system, en, ru, de, es, fr

    var title: String {
        switch self {
        case .system: return tr("System default") + " (" + resolved().title + ")"
        case .en: return "English"
        case .ru: return "Русский"
        case .de: return "Deutsch"
        case .es: return "Español"
        case .fr: return "Français"
        }
    }

    func resolved(preferred:[String] = Locale.preferredLanguages) -> AppLanguage {
        guard self == .system else { return self }
        guard let first = preferred.first,
              let code = Locale(identifier:first).language.languageCode?.identifier,
              let match = AppLanguage(rawValue:code), match != .system else { return .en }
        return match
    }

    static let key = "interfaceLanguage"
    static func saved(in defaults:UserDefaults = .standard) -> AppLanguage {
        defaults.string(forKey:key).flatMap(AppLanguage.init(rawValue:)) ?? .system
    }
    func save(in defaults:UserDefaults = .standard) {
        if self == .system { defaults.removeObject(forKey:Self.key) }
        else { defaults.set(rawValue,forKey:Self.key) }
    }

    static var current = saved().resolved()
    private static let catalogs: [AppLanguage:Bundle] = {
        var base = Bundle.main
        #if SWIFT_PACKAGE
        if base.bundleURL.pathExtension != "app" { base = Bundle.module }
        #endif
        var result = [AppLanguage:Bundle]()
        for language in allCases where language != .system {
            if let url = base.resourceURL?.appendingPathComponent(language.rawValue + ".lproj") {
                result[language] = Bundle(url:url)
            }
        }
        return result
    }()

    func text(_ key:String) -> String {
        Self.catalogs[self]?.localizedString(forKey:key,value:key,table:nil) ?? key
    }
}

// Translate display text only. Stored action, gesture and profile identifiers stay stable.
func tr(_ key:String, _ args:CVarArg...) -> String {
    let value = AppLanguage.current.text(key)
    return args.isEmpty ? value : String(format:value,arguments:args)
}
