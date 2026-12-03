import Foundation
import TelegramCore
import SwiftSignalKit

/// Settings of this fork (Settings ▸ Extra settings). They are local to the device.
public struct ExtraSettings: Codable, Equatable {
    public var showStories: Bool
    public var showNews: Bool
    /// Off: the app asks for no ads (channels and bots, videos, chat search, News), so it shows none.
    /// Telegram's API terms require sponsored messages in channels.
    public var showAds: Bool
    /// On: web links open in Safari View Controller, which applies the content blockers installed for Safari.
    /// The Instant View button and TON sites still use the Telegram browser.
    public var openLinksInEmbeddedSafari: Bool

    public static let defaultSettings = ExtraSettings(showStories: true, showNews: true, showAds: true, openLinksInEmbeddedSafari: false)

    public init(showStories: Bool, showNews: Bool, showAds: Bool, openLinksInEmbeddedSafari: Bool) {
        self.showStories = showStories
        self.showNews = showNews
        self.showAds = showAds
        self.openLinksInEmbeddedSafari = openLinksInEmbeddedSafari
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: StringCodingKey.self)
        self.showStories = (try container.decodeIfPresent(Int32.self, forKey: "showStories") ?? 1) != 0
        self.showNews = (try container.decodeIfPresent(Int32.self, forKey: "showNews") ?? 1) != 0
        self.showAds = (try container.decodeIfPresent(Int32.self, forKey: "showAds") ?? 1) != 0
        self.openLinksInEmbeddedSafari = (try container.decodeIfPresent(Int32.self, forKey: "openLinksInEmbeddedSafari") ?? 0) != 0
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: StringCodingKey.self)
        try container.encode((self.showStories ? 1 : 0) as Int32, forKey: "showStories")
        try container.encode((self.showNews ? 1 : 0) as Int32, forKey: "showNews")
        try container.encode((self.showAds ? 1 : 0) as Int32, forKey: "showAds")
        try container.encode((self.openLinksInEmbeddedSafari ? 1 : 0) as Int32, forKey: "openLinksInEmbeddedSafari")
    }
}

public func extraSettings(accountManager: AccountManager<TelegramAccountManagerTypes>) -> Signal<ExtraSettings, NoError> {
    return accountManager.sharedData(keys: [ApplicationSpecificSharedDataKeys.extraSettings])
    |> map { sharedData -> ExtraSettings in
        return sharedData.entries[ApplicationSpecificSharedDataKeys.extraSettings]?.get(ExtraSettings.self) ?? .defaultSettings
    }
    |> distinctUntilChanged
}

public func updateExtraSettingsInteractively(accountManager: AccountManager<TelegramAccountManagerTypes>, _ f: @escaping (ExtraSettings) -> ExtraSettings) -> Signal<Void, NoError> {
    return accountManager.transaction { transaction -> Void in
        transaction.updateSharedData(ApplicationSpecificSharedDataKeys.extraSettings, { entry in
            let currentSettings = entry?.get(ExtraSettings.self) ?? .defaultSettings
            return SharedPreferencesEntry(f(currentSettings))
        })
    }
}

/// The process's current `ExtraSettings`, for code that has no account manager, such as `AvatarNode`.
/// `SharedAccountContextImpl` keeps it equal to the stored value, and `AppDelegate` sets it before the first screen.
public enum CurrentExtraSettings {
    private static let state = ValuePromise<ExtraSettings>(.defaultSettings, ignoreRepeated: true)
    private static let currentValue = Atomic<ExtraSettings>(value: .defaultSettings)

    public static var value: ExtraSettings {
        return self.currentValue.with { $0 }
    }

    public static var signal: Signal<ExtraSettings, NoError> {
        return self.state.get()
    }

    public static func update(_ settings: ExtraSettings) {
        let _ = self.currentValue.swap(settings)
        self.state.set(settings)
    }
}

/// `subscriptions` without any story while the stories are off. An empty value hides the chat list's story header.
public func extraSettingsFilteredStorySubscriptions(_ subscriptions: Signal<EngineStorySubscriptions, NoError>) -> Signal<EngineStorySubscriptions, NoError> {
    return combineLatest(subscriptions, CurrentExtraSettings.signal)
    |> map { subscriptions, settings -> EngineStorySubscriptions in
        if settings.showStories {
            return subscriptions
        }
        return EngineStorySubscriptions(accountItem: nil, items: [], hasMoreToken: nil)
    }
}
