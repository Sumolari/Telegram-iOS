import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import TelegramUIPreferences
import ItemListUI
import PresentationDataUtils
import AccountContext

private final class ExtraSettingsControllerArguments {
    let updateShowStories: (Bool) -> Void
    let updateShowNews: (Bool) -> Void
    let updateShowAds: (Bool) -> Void
    let updateOpenLinksInEmbeddedSafari: (Bool) -> Void

    init(updateShowStories: @escaping (Bool) -> Void, updateShowNews: @escaping (Bool) -> Void, updateShowAds: @escaping (Bool) -> Void, updateOpenLinksInEmbeddedSafari: @escaping (Bool) -> Void) {
        self.updateShowStories = updateShowStories
        self.updateShowNews = updateShowNews
        self.updateShowAds = updateShowAds
        self.updateOpenLinksInEmbeddedSafari = updateOpenLinksInEmbeddedSafari
    }
}

private enum ExtraSettingsSection: Int32 {
    case stories
    case news
    case ads
    case browser
}

private enum ExtraSettingsControllerEntry: ItemListNodeEntry {
    case showStories(title: String, value: Bool)
    case showStoriesFooter(String)
    case showNews(title: String, value: Bool)
    case showNewsFooter(String)
    case showAds(title: String, value: Bool)
    case showAdsFooter(String)
    case openLinksInEmbeddedSafari(title: String, value: Bool)
    case openLinksInEmbeddedSafariFooter(String)

    var section: ItemListSectionId {
        switch self {
        case .showStories, .showStoriesFooter:
            return ExtraSettingsSection.stories.rawValue
        case .showNews, .showNewsFooter:
            return ExtraSettingsSection.news.rawValue
        case .showAds, .showAdsFooter:
            return ExtraSettingsSection.ads.rawValue
        case .openLinksInEmbeddedSafari, .openLinksInEmbeddedSafariFooter:
            return ExtraSettingsSection.browser.rawValue
        }
    }

    var stableId: Int32 {
        switch self {
        case .showStories:
            return 0
        case .showStoriesFooter:
            return 1
        case .showNews:
            return 2
        case .showNewsFooter:
            return 3
        case .showAds:
            return 4
        case .showAdsFooter:
            return 5
        case .openLinksInEmbeddedSafari:
            return 6
        case .openLinksInEmbeddedSafariFooter:
            return 7
        }
    }

    static func <(lhs: ExtraSettingsControllerEntry, rhs: ExtraSettingsControllerEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! ExtraSettingsControllerArguments
        switch self {
        case let .showStories(title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.updateShowStories(value)
            })
        case let .showStoriesFooter(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .showNews(title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.updateShowNews(value)
            })
        case let .showNewsFooter(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .showAds(title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.updateShowAds(value)
            })
        case let .showAdsFooter(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        case let .openLinksInEmbeddedSafari(title, value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: title, value: value, sectionId: self.section, style: .blocks, updated: { value in
                arguments.updateOpenLinksInEmbeddedSafari(value)
            })
        case let .openLinksInEmbeddedSafariFooter(text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

public func extraSettingsController(context: AccountContext) -> ViewController {
    let accountManager = context.sharedContext.accountManager
    let arguments = ExtraSettingsControllerArguments(
        updateShowStories: { value in
            let _ = updateExtraSettingsInteractively(accountManager: accountManager, { settings in
                var settings = settings
                settings.showStories = value
                return settings
            }).start()
        },
        updateShowNews: { value in
            let _ = updateExtraSettingsInteractively(accountManager: accountManager, { settings in
                var settings = settings
                settings.showNews = value
                return settings
            }).start()
        },
        updateShowAds: { value in
            let _ = updateExtraSettingsInteractively(accountManager: accountManager, { settings in
                var settings = settings
                settings.showAds = value
                return settings
            }).start()
        },
        updateOpenLinksInEmbeddedSafari: { value in
            let _ = updateExtraSettingsInteractively(accountManager: accountManager, { settings in
                var settings = settings
                settings.openLinksInEmbeddedSafari = value
                return settings
            }).start()
        }
    )

    let signal = combineLatest(queue: .mainQueue(),
        context.sharedContext.presentationData,
        extraSettings(accountManager: accountManager)
    )
    |> map { presentationData, settings -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let strings = presentationData.strings.extraSettings
        let entries: [ExtraSettingsControllerEntry] = [
            .showStories(title: strings.showStories, value: settings.showStories),
            .showStoriesFooter(strings.showStoriesFooter),
            .showNews(title: strings.showNews, value: settings.showNews),
            .showNewsFooter(strings.showNewsFooter),
            .showAds(title: strings.showAds, value: settings.showAds),
            .showAdsFooter(strings.showAdsFooter),
            .openLinksInEmbeddedSafari(title: strings.openLinksInEmbeddedSafari, value: settings.openLinksInEmbeddedSafari),
            .openLinksInEmbeddedSafariFooter(strings.openLinksInEmbeddedSafariFooter)
        ]
        let controllerState = ItemListControllerState(presentationData: ItemListPresentationData(presentationData), title: .text(strings.title), leftNavigationButton: nil, rightNavigationButton: nil, backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back))
        let listState = ItemListNodeState(presentationData: ItemListPresentationData(presentationData), entries: entries, style: .blocks, animateChanges: false)
        return (controllerState, (listState, arguments))
    }

    return ItemListController(context: context, state: signal)
}
