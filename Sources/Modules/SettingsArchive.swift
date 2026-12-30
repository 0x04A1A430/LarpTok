import Foundation
import CoreFoundation

enum LTSettingsArchive {
    typealias Values = [String: Any]
    static let maxBytes = 512 * 1024
    enum Failure: Error { case invalid, tooLarge, incompatible }

    // Only portable settings. Never import credentials, locks, auto-send permissions or account state.
    private static let switches: Set<String> = {
        var ids = Set("""
        chat.calls chat.folders chat.fullLastSeen chat.noTyping chat.pet chat.pin chat.readAll chat.recalled
        chat.report chat.saveMedia chat.showStreak chat.smallEmoji chat.star chat.status chat.stickers
        chat.streak chat.streakReminder chat.voice chat.voiceFile comments.copy comments.expand
        comments.expandAll comments.flags comments.hideEmoji comments.keepVideo comments.longInput
        comments.multi comments.photo comments.photoInput comments.replyPost comments.replyStory
        comments.sticker comments.stickerInput comments.tooltip comments.translate comments.transparent
        comments.typography comments.voice comments.voiceFile confirm.call confirm.commentDislike
        confirm.commentLike confirm.favorite confirm.follow confirm.like confirm.quick confirm.refreshFeed
        confirm.refreshHome confirm.refreshInbox confirm.repost confirm.send display.commission display.duration
        display.eye display.following display.handle display.keepFriends display.likes display.lockFeedSwipe
        display.movieAds display.photoPosition display.poi display.post display.pullCamera
        display.recommendations display.region display.rewards display.shopAds display.shopVideos
        display.soundBlock display.spinDisc display.tcm display.timestamp feed.ads feed.ai feed.chat
        feed.enabled feed.following feed.forYou feed.friends feed.live feed.onlySelected feed.photos
        feed.profiles feed.reposts glass.area.controls glass.area.extras glass.area.feed
        glass.area.notifications glass.area.stories glass.area.surfaces glass.border glass.compact glass.enabled
        glass.light glass.overrideAreas hide.avatar hide.caption hide.comment hide.communityTab hide.disc
        hide.favorite hide.feedWarnings hide.followingTab hide.forYouTab hide.gestureHints hide.giftBanners
        hide.homeGuide hide.interestFeedback hide.like hide.live hide.name hide.pause hide.pendant hide.productTiles hide.referral
        hide.search hide.searchSuggestions hide.sensitiveNotice hide.share hide.stuntNotice hide.survey
        hide.tabs hide.track hide.userSuggestions hide.visual limit.enabled limit.snooze media.author
        media.draftSource media.embedLinks media.externalBrowser media.hdPublish media.original media.panel
        media.repostText media.share menu.compact player.alwaysPip player.autoPip player.background
        player.doubleTap player.enabled player.nativeScroll player.remember player.speed3x player.swipe
        profile.background profile.copy profile.enableBackground profile.followSearch profile.info profile.save
        show_all_settings story.confirm story.customRing story.doubleTap story.freeze story.localSeen story.loop
        story.noReport tabs.create tabs.defer tabs.friends tabs.friendsBadge tabs.home tabs.inbox
        tabs.inboxBadge tabs.inboxDot tabs.labels tabs.profile tabs.scale
        """.split(whereSeparator: { $0.isWhitespace }).map(String.init))
        for group in ["media", "panel"] {
            for item in ["hideSave", "hideHD", "hideSound", "hidePick", "hidePhotos", "hideLink", "hideMusic",
                         "hideCaption", "hideTrack", "hideBio", "hideInfo", "hidePlayer", "hideReason",
                         "hideFilter", "hideShareLink", "sub.download", "sub.copy", "sub.other"] {
                ids.insert(group + "." + item)
            }
        }
        return ids
    }()
    private static let lists = Set(["media", "panel"].flatMap { prefix in
        ["groups", "download", "copy", "other"].map { prefix + ".order." + $0 }
    })
    private static let text: Set<String> = ["feed.words", "feed.authors", "feed.sounds", "feed.countries",
        "menu.shortcuts", "selected_language", "theme", "accent", "glass.order", "region.mode", "region.country"]
    private static let integers: [String: Int] = [
        "player.end": 2, "glass.color": 0xffffff, "story.ringRGB": 0xffffff,
        "feed.minSeconds": 2147483647, "feed.maxSeconds": 2147483647,
        "feed.views": 9007199254740991, "feed.likes": 9007199254740991,
        "limit.minutes": 1000000, "limit.posts": 1000000, "limit.extraMinutes": 1000000, "limit.extraPosts": 1000000
    ]
    private static let ranges: [String: ClosedRange<Double>] = [
        "menu.radius": 0...24, "glass.width": 0.62...0.95, "glass.height": 44...60, "glass.lift": -8...12,
        "glass.tint": 0...0.75, "glass.fade": 0...1, "glass.highlight": 0...0.5, "player.rate": 0.1...5,
        "comments.transparency": 0...100, "feed.from": 0...253402300799, "feed.until": 0...253402300799
    ]
    static let keys = switches.union(lists).union(text).union(integers.keys).union(ranges.keys)

    static func snapshot(_ domain: Values) -> Values {
        var values = Values()
        for key in keys { values[key] = domain["larptok." + key] }
        return values
    }

    private static func valid(_ key: String, _ value: Any) -> Bool {
        if let n = value as? NSNumber {
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return switches.contains(key) }
            let d = n.doubleValue
            if let max = integers[key] { return d >= 0 && d <= Double(max) && d.rounded() == d }
            return ranges[key]?.contains(d) == true
        }
        if let items = value as? [String] {
            return lists.contains(key) && items.count <= 32 && items.allSatisfy { $0.utf8.count <= 64 }
        }
        guard let s = value as? String, text.contains(key) else { return false }
        switch key {
        case "selected_language": return ["ru", "en"].contains(s)
        case "theme": return ["light", "dark", "system"].contains(s)
        case "region.mode": return ["off", "basic", "full", "ru"].contains(s)
        case "region.country": return s.utf8.count == 2 && s.utf8.allSatisfy { (65...90).contains($0) }
        case "glass.order": return s.count == 9 && Set(s.components(separatedBy: ",")) == ["0","6","2","3","4"]
        case "accent": return s == "default" || (s.count == 7 && s.first == "#" && s.dropFirst().allSatisfy(\.isHexDigit))
        default: return s.utf8.count <= 131072
        }
    }

    static func encode(_ values: Values) throws -> Data {
        guard values.allSatisfy({ valid($0.key, $0.value) }) else { throw Failure.invalid }
        let data = try JSONSerialization.data(withJSONObject: ["format": "LarpTok", "version": 1, "settings": values],
                                              options: [.sortedKeys])
        guard data.count <= maxBytes else { throw Failure.tooLarge }
        return data
    }

    static func decode(_ data: Data) throws -> Values {
        guard data.count <= maxBytes else { throw Failure.tooLarge }
        guard let object = try JSONSerialization.jsonObject(with: data) as? Values,
              object["format"] as? String == "LarpTok", let version = object["version"] as? NSNumber,
              CFGetTypeID(version) != CFBooleanGetTypeID(), version.doubleValue == 1,
              let settings = object["settings"] as? Values else { throw Failure.incompatible }
        guard settings.allSatisfy({ valid($0.key, $0.value) }) else { throw Failure.invalid }
        // Preserve the Swift scalar type when bridging JSON through UserDefaults.
        var typed = settings
        for (key, value) in settings {
            guard let number = value as? NSNumber else { continue }
            if switches.contains(key) { typed[key] = number.boolValue }
            else if integers[key] != nil { typed[key] = number.intValue }
            else { typed[key] = number.doubleValue }
        }
        return typed
    }

    static func replace(_ previous: Values, with next: Values, in defaults: UserDefaults) -> [String] {
        var changed = [String]()
        for key in keys where previous[key] != nil || next[key] != nil {
            if let old = previous[key] as? NSObject, old.isEqual(next[key]) { continue }
            defaults.set(next[key], forKey: "larptok." + key)
            changed.append(key)
        }
        return changed
    }
}
