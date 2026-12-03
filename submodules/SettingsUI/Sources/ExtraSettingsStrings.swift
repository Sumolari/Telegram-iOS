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
    public let showAds: String
    public let showAdsFooter: String
    public let openLinksInEmbeddedSafari: String
    public let openLinksInEmbeddedSafariFooter: String
    public let openInTelegramBrowser: String

    private static let english = ExtraSettingsStrings(
        title: "Extra settings",
        showStories: "Show stories",
        showStoriesFooter: "When off, the stories of your contacts and of Telegram are not shown, and you cannot post a story.",
        showNews: "Show news",
        showNewsFooter: "When off, the News tab is not shown.",
        showAds: "Show ads",
        showAdsFooter: "When off, the app does not ask for sponsored messages in channels and bots, ads in videos, sponsored search results and ads in News. Telegram's API terms require sponsored messages in channels.",
        openLinksInEmbeddedSafari: "Open links in embedded Safari",
        openLinksInEmbeddedSafariFooter: "When on, web links open in Safari inside the app, with the content blockers that you installed for Safari. The Instant View button still opens the Telegram browser.",
        openInTelegramBrowser: "Open in Telegram Browser"
    )

    private static let byLanguageCode: [String: ExtraSettingsStrings] = [
        "en": english,
        "es": ExtraSettingsStrings(
            title: "Ajustes extra",
            showStories: "Mostrar historias",
            showStoriesFooter: "Si está desactivado, no se muestran las historias de tus contactos ni de Telegram, y no se puede publicar ninguna historia.",
            showNews: "Mostrar noticias",
            showNewsFooter: "Si está desactivado, la pestaña Noticias no se muestra.",
            showAds: "Mostrar anuncios",
            showAdsFooter: "Si está desactivado, la app no pide mensajes patrocinados en canales y bots, anuncios en vídeos, resultados de búsqueda patrocinados ni anuncios en Noticias. Las condiciones de la API de Telegram exigen los mensajes patrocinados en los canales.",
            openLinksInEmbeddedSafari: "Abrir enlaces en Safari integrado",
            openLinksInEmbeddedSafariFooter: "Si está activado, los enlaces web se abren en Safari dentro de la app, con los bloqueadores de contenido que has instalado para Safari. El botón Vista Instantánea sigue abriendo el navegador de Telegram.",
            openInTelegramBrowser: "Abrir en el navegador de Telegram"
        ),
        "ca": ExtraSettingsStrings(
            title: "Configuració extra",
            showStories: "Mostra les històries",
            showStoriesFooter: "Si està desactivat, no es mostren les històries dels teus contactes ni de Telegram, i no es pot publicar cap història.",
            showNews: "Mostra les notícies",
            showNewsFooter: "Si està desactivat, la pestanya Notícies no es mostra.",
            showAds: "Mostra els anuncis",
            showAdsFooter: "Si està desactivat, l'app no demana missatges patrocinats en canals i bots, anuncis en vídeos, resultats de cerca patrocinats ni anuncis a Notícies. Les condicions de l'API de Telegram exigeixen els missatges patrocinats als canals.",
            openLinksInEmbeddedSafari: "Obre els enllaços al Safari integrat",
            openLinksInEmbeddedSafariFooter: "Si està activat, els enllaços web s'obren al Safari dins de l'app, amb els bloquejadors de contingut que has instal·lat per al Safari. El botó Visualització instantània continua obrint el navegador de Telegram.",
            openInTelegramBrowser: "Obre al navegador de Telegram"
        )
    ]

    private init(title: String, showStories: String, showStoriesFooter: String, showNews: String, showNewsFooter: String, showAds: String, showAdsFooter: String, openLinksInEmbeddedSafari: String, openLinksInEmbeddedSafariFooter: String, openInTelegramBrowser: String) {
        self.title = title
        self.showStories = showStories
        self.showStoriesFooter = showStoriesFooter
        self.showNews = showNews
        self.showNewsFooter = showNewsFooter
        self.showAds = showAds
        self.showAdsFooter = showAdsFooter
        self.openLinksInEmbeddedSafari = openLinksInEmbeddedSafari
        self.openLinksInEmbeddedSafariFooter = openLinksInEmbeddedSafariFooter
        self.openInTelegramBrowser = openInTelegramBrowser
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
