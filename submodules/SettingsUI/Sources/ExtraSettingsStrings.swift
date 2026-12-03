import Foundation
import TelegramPresentationData

/// The texts of this fork's screens. They are not in `PresentationStrings`, which is generated from Telegram's
/// translation platform. The language is the app's (`baseLanguageCode`); a language without a table gets English.
public struct ExtraSettingsStrings {
    public let title: String
    public let showStories: String
    public let showStoriesFooter: String
    public let showNews: String
    public let showNewsFooter: String

    private static let english = ExtraSettingsStrings(
        title: "Extra settings",
        showStories: "Show stories",
        showStoriesFooter: "When off, the stories of your contacts and of Telegram are not shown, and you cannot post a story.",
        showNews: "Show news",
        showNewsFooter: "When off, the News tab is not shown."
    )

    private static let byLanguageCode: [String: ExtraSettingsStrings] = [
        "en": english,
        "es": ExtraSettingsStrings(
            title: "Ajustes extra",
            showStories: "Mostrar historias",
            showStoriesFooter: "Si está desactivado, no se muestran las historias de tus contactos ni de Telegram, y no se puede publicar ninguna historia.",
            showNews: "Mostrar noticias",
            showNewsFooter: "Si está desactivado, la pestaña Noticias no se muestra."
        ),
        "ca": ExtraSettingsStrings(
            title: "Configuració extra",
            showStories: "Mostra les històries",
            showStoriesFooter: "Si està desactivat, no es mostren les històries dels teus contactes ni de Telegram, i no es pot publicar cap història.",
            showNews: "Mostra les notícies",
            showNewsFooter: "Si està desactivat, la pestanya Notícies no es mostra."
        )
    ]

    private init(title: String, showStories: String, showStoriesFooter: String, showNews: String, showNewsFooter: String) {
        self.title = title
        self.showStories = showStories
        self.showStoriesFooter = showStoriesFooter
        self.showNews = showNews
        self.showNewsFooter = showNewsFooter
    }

    static func forLanguageCode(_ code: String) -> ExtraSettingsStrings {
        let language = code.lowercased().components(separatedBy: CharacterSet(charactersIn: "-_")).first ?? code
        return self.byLanguageCode[language] ?? self.english
    }
}

public extension PresentationStrings {
    var extraSettings: ExtraSettingsStrings {
        return ExtraSettingsStrings.forLanguageCode(self.baseLanguageCode)
    }
}
