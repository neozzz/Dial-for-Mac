import Foundation

let suite = "DialLocalizationTests." + UUID().uuidString
let defaults = UserDefaults(suiteName:suite)!
defer { defaults.removePersistentDomain(forName:suite) }
precondition(AppLanguage.saved(in:defaults) == .system)
precondition(AppLanguage.system.resolved(preferred:[]) == .en)
precondition(AppLanguage.system.resolved(preferred:["it-IT","fr-FR"]) == .en)
let samples: [(String,AppLanguage,String)] = [
    ("en-GB",.en,"Settings"), ("ru-RU",.ru,"Настройки"),
    ("de-CH",.de,"Einstellungen"), ("es-MX",.es,"Ajustes"), ("fr-CA",.fr,"Réglages")
]
var keys = Set<String>()
for (region,language,title) in samples {
    precondition(AppLanguage.system.resolved(preferred:[region]) == language)
    language.save(in:defaults)
    precondition(AppLanguage.saved(in:defaults).resolved(preferred:["it-IT"]) == language)
    AppLanguage.current = language
    precondition(tr("Settings") == title)
    let url = Bundle.main.resourceURL!.appendingPathComponent(language.rawValue + ".lproj/Localizable.strings")
    let table = try PropertyListSerialization.propertyList(from:Data(contentsOf:url),format:nil) as! [String:String]
    if keys.isEmpty { keys = Set(table.keys) }
    precondition(Set(table.keys) == keys)
    for (key,value) in table {
        precondition(!value.isEmpty && tr(key) == value)
        precondition(key.matches(of:try! Regex("%[@d]")).map { $0.0 } == value.matches(of:try! Regex("%[@d]")).map { $0.0 })
    }
    print(title, keys.count)
}
AppLanguage.system.save(in:defaults)
precondition(defaults.object(forKey:AppLanguage.key) == nil)
precondition(AppLanguage.saved(in:defaults).resolved(preferred:["es-ES"]) == .es)
