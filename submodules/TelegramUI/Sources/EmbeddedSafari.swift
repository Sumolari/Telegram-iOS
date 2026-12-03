import Foundation
import UIKit
import SafariServices
import Display
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import AccountContext
import BrowserUI
import SettingsUI

/// Opens a web page inside the app: in Safari View Controller when Extra settings asks for it (it applies the
/// content blockers installed for Safari), else in the Telegram browser. TON sites always use the Telegram browser,
/// which has their proxy. Returns the Telegram browser when it opened one.
@discardableResult
func openWebPageInApp(context: AccountContext, url: String, navigationController: NavigationController?) -> ViewController? {
    if CurrentExtraSettings.value.openLinksInEmbeddedSafari, let parsedUrl = URL(string: url), let scheme = parsedUrl.scheme?.lowercased(), scheme == "http" || scheme == "https" {
        let controller = EmbeddedSafariController(context: context, url: parsedUrl, navigationController: navigationController)
        context.sharedContext.applicationBindings.presentNativeController(controller)
        return nil
    } else {
        let controller = BrowserScreen(context: context, subject: .webPage(url: url))
        navigationController?.pushViewController(controller)
        return controller
    }
}

private final class EmbeddedSafariController: SFSafariViewController, SFSafariViewControllerDelegate {
    private let context: AccountContext
    private weak var telegramNavigationController: NavigationController?

    init(context: AccountContext, url: URL, navigationController: NavigationController?) {
        self.context = context
        self.telegramNavigationController = navigationController

        let configuration = SFSafariViewController.Configuration()
        configuration.barCollapsingEnabled = true
        super.init(url: url, configuration: configuration)

        let presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.preferredBarTintColor = presentationData.theme.rootController.navigationBar.opaqueBackgroundColor
        self.preferredControlTintColor = presentationData.theme.rootController.navigationBar.buttonColor
        self.dismissButtonStyle = .close
        self.delegate = self
    }

    func safariViewController(_ controller: SFSafariViewController, activityItemsFor URL: URL, title: String?) -> [UIActivity] {
        let presentationData = self.context.sharedContext.currentPresentationData.with { $0 }
        let url = URL.absoluteString
        let context = self.context
        return [
            EmbeddedSafariActivity(
                type: "openInTelegramBrowser",
                title: presentationData.strings.extraSettings.openInTelegramBrowser,
                image: UIImage(systemName: "safari"),
                perform: { [weak self] in
                    self?.closeAndOpenInTelegramBrowser(url: url)
                }
            ),
            EmbeddedSafariActivity(
                type: "addBookmark",
                title: presentationData.strings.WebBrowser_AddBookmark,
                image: UIImage(systemName: "book"),
                perform: {
                    addWebPageBookmark(context: context, url: url)
                }
            )
        ]
    }

    private func closeAndOpenInTelegramBrowser(url: String) {
        let context = self.context
        let navigationController = self.telegramNavigationController
        // Dismisses the share sheet and this controller together.
        self.presentingViewController?.dismiss(animated: true, completion: {
            navigationController?.pushViewController(BrowserScreen(context: context, subject: .webPage(url: url)))
        })
    }
}

/// The Telegram browser's bookmarks are the links in Saved Messages (`BrowserScreen.addBookmark`).
private func addWebPageBookmark(context: AccountContext, url: String) {
    let _ = enqueueMessages(
        account: context.account,
        peerId: context.account.peerId,
        messages: [.message(
            text: url,
            attributes: [],
            inlineStickers: [:],
            mediaReference: nil,
            threadId: nil,
            replyToMessageId: nil,
            replyToStoryId: nil,
            localGroupingKey: nil,
            correlationId: nil,
            bubbleUpEmojiOrStickersets: []
        )]
    ).start()
}

private final class EmbeddedSafariActivity: UIActivity {
    private let type: String
    private let title: String
    private let image: UIImage?
    private let performAction: () -> Void

    init(type: String, title: String, image: UIImage?, perform: @escaping () -> Void) {
        self.type = type
        self.title = title
        self.image = image
        self.performAction = perform
        super.init()
    }

    override var activityType: UIActivity.ActivityType? {
        return UIActivity.ActivityType("embeddedSafari.\(self.type)")
    }

    override var activityTitle: String? {
        return self.title
    }

    override var activityImage: UIImage? {
        return self.image
    }

    override func canPerform(withActivityItems activityItems: [Any]) -> Bool {
        return true
    }

    override func perform() {
        // First: "Open in Telegram browser" dismisses the share sheet together with Safari View Controller.
        self.performAction()
        self.activityDidFinish(true)
    }
}
