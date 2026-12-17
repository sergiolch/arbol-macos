import Foundation

enum LanguageChoice: String, CaseIterable {
    case system, en, es

    static let key = "interfaceLanguage"

    static func saved(in defaults: UserDefaults = .standard) -> LanguageChoice {
        LanguageChoice(rawValue: defaults.string(forKey: key) ?? "") ?? .system
    }

    func save(in defaults: UserDefaults = .standard) {
        if self == .system {
            defaults.removeObject(forKey: Self.key)
        } else {
            defaults.set(rawValue, forKey: Self.key)
        }
    }

    func resolve(_ preferred: [String] = Locale.preferredLanguages) -> String {
        guard self == .system else { return rawValue }
        for identifier in preferred {
            let code = Locale(identifier: identifier).language.languageCode?.identifier
            if let code, code == "en" || code == "es" { return code }
        }
        return "en"
    }
}

struct Language {
    let code: String
    let locale: Locale
    private let bundle: Bundle

    init(_ choice: LanguageChoice, resources: Bundle = .main) {
        code = choice.resolve()
        let region = Locale.current.region?.identifier
        locale = Locale(identifier: code + (region.map { "_" + $0 } ?? ""))
        bundle =
            resources.url(forResource: code, withExtension: "lproj")
            .flatMap(Bundle.init(url:)) ?? resources
    }

    subscript(key: String) -> String {
        bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    func count(_ number: Int, _ singular: String, _ plural: String) -> String {
        number == 1 ? self[singular] : String(format: self[plural], String(number))
    }
}

// Keep messages independent of the UI language. The standalone helper has no resource bundle.
struct Message: Codable, Equatable {
    let key: String
    let arguments: [String]
    var prefix = ""

    init(_ key: String, arguments: [String] = []) {
        self.key = key
        self.arguments = arguments
    }

    func localized(_ language: Language) -> String {
        let format = language[key]
        return prefix + (arguments.isEmpty ? format : String(format: format, arguments: arguments))
    }
}

struct Failure: LocalizedError, Codable {
    let message: Message
    var errorDescription: String? { message.localized(Language(.system)) }
    init(_ key: String, _ args: String...) {
        message = Message(key, arguments: args)
    }
    init(_ error: Error) {
        self = error as? Failure ?? Failure(error.localizedDescription)
    }
}
