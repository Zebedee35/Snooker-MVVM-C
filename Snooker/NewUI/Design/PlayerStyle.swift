//
//  PlayerStyle.swift
//  Snooker
//
//  Every player owns a colour in the new interface. Known players have a
//  hand-picked one; everyone else gets a stable colour derived from their name.
//  In a match, one of two colours that look alike gives way to another.
//

import SwiftUI
import UIKit

struct PlayerStyle {
    let color: Color
    /// Text colour that stays readable on `color`.
    let ink: Color
    let prefersLightInk: Bool
    private let luminance: Double
    fileprivate let hex: UInt32

    /// The empty table: used wherever no player has claimed the space yet.
    static let table = PlayerStyle(hex: 0x0C5C34)

    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)

        self.luminance = luminance
        self.hex = hex
        color = Color(.sRGB, red: r, green: g, blue: b)
        // Whichever of white and near-black has the higher WCAG contrast.
        prefersLightInk = 1.05 / (luminance + 0.05) >= (luminance + 0.05) / 0.056
        ink = prefersLightInk ? .white : Color(.sRGB, red: 0.06, green: 0.07, blue: 0.09)
    }

    /// The colour as a thin line on the screen background. Near-black on black
    /// and near-white on white would vanish, so those borrow the text colour.
    func outline(on scheme: ColorScheme) -> Color {
        let vanishes = scheme == .dark ? luminance < 0.03 : luminance > 0.6
        return vanishes ? .primary : color
    }

    var uiColor: UIColor { UIColor(color) }
    var uiInk: UIColor { UIColor(ink) }

    /// The colour as a shape on the screen background, moved off black or white
    /// just enough to be seen there.
    func fill(on style: UIUserInterfaceStyle) -> UIColor {
        if style == .dark, luminance < 0.03 { return UIColor(red: 0.36, green: 0.39, blue: 0.46, alpha: 1) }
        if style != .dark, luminance > 0.7 { return UIColor(red: 0.80, green: 0.74, blue: 0.60, alpha: 1) }
        return UIColor(color)
    }

    static func style(familyName: String, givenName: String, fullName: String) -> PlayerStyle {
        if let hex = known[key(familyName, givenName)] { return PlayerStyle(hex: hex) }
        return PlayerStyle(hex: fallback[seat(of: fullName)])
    }

    /// The colour a player wears in a match against `other`, when theirs is too close to it.
    static func away(from other: PlayerStyle, fullName: String) -> PlayerStyle {
        let start = seat(of: fullName)
        let choices = fallback.indices.map { PlayerStyle(hex: fallback[(start + $0) % fallback.count]) }
        return choices.first { $0.difference(to: other) >= clearDifference }
            ?? choices.max { $0.difference(to: other) < $1.difference(to: other) } ?? .table
    }

    /// Not hashValue: that is seeded per launch, and a player must keep their colour.
    /// The name rather than the id, because a Live Activity may know only the name.
    private static func seat(of fullName: String) -> Int {
        let seed = fullName.lowercased().utf8.reduce(UInt32(5381)) { ($0 &* 33) ^ UInt32($1) }
        return Int(seed % UInt32(fallback.count))
    }

    // MARK: Telling two colours apart

    /// Two halves of a match are at least this far apart.
    static let clearDifference = 0.1

    /// How different two colours look (distance in OKLab), in whichever appearance they are closer.
    func difference(to other: PlayerStyle) -> Double {
        func distance(_ a: UInt32, _ b: UInt32) -> Double {
            let a = Self.perceived(a), b = Self.perceived(b)
            return (pow(a.0 - b.0, 2) + pow(a.1 - b.1, 2) + pow(a.2 - b.2, 2)).squareRoot()
        }
        return min(distance(hex, other.hex), distance(hexOnBlack, other.hexOnBlack))
    }

    /// What `fill(on: .dark)` shows.
    private var hexOnBlack: UInt32 { luminance < 0.03 ? 0x5C6375 : hex }

    private static func perceived(_ hex: UInt32) -> (Double, Double, Double) {
        func linear(_ shift: UInt32) -> Double {
            let c = Double((hex >> shift) & 0xFF) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let r = linear(16), g = linear(8), b = linear(0)
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    /// Whether this split of a name belongs to a player with a colour of their own.
    static func isKnown(familyName: String, givenName: String) -> Bool { known[key(familyName, givenName)] != nil }

    private static func key(_ familyName: String, _ givenName: String) -> String {
        "\(familyName) \(givenName)".lowercased().replacingOccurrences(of: "’", with: "'")
    }

    private static let known: [String: UInt32] = [
        "wu yize": 0x15171C, "zhao xintong": 0xF49AB4, "trump judd": 0x1648D6, "robertson neil": 0x0B7D4B,
        "selby mark": 0x7A4324, "higgins john": 0xFAC81E, "murphy shaun": 0xF07A1F, "wilson kyren": 0x0A7F86,
        "williams mark": 0x8F1D3F, "hawkins barry": 0x86C8F0, "o'sullivan ronnie": 0xC41826, "allen mark": 0xC99256,
        "wakelin chris": 0xB7A1EA, "chang bingyu": 0x23407C, "xiao guodong": 0xC3D63A, "zhou yuelong": 0xF2806B,
        "zhang anda": 0x5C3FA9, "carter ali": 0xE4DCC8, "jones jak": 0x58B878
    ]

    private static let fallback: [UInt32] = [
        0x2F5D8C, 0x8A3B2A, 0x3E6B57, 0x6B4A8A, 0x9A5B12, 0x3B4A5E, 0x7B2F5B, 0x4F6420,
        0x2896F5, 0xD462B2, 0xB3BD99, 0x7A7D9E, 0x989912, 0x4E1586, 0x10A6AD, 0xF38CEB,
        0xB2397C, 0x9163D5, 0x0FD4BB, 0xBE7E7E, 0xF8A052, 0x319751, 0x77D163, 0xD24E3E
    ]
}

/// A player as the new interface shows them. Codable so results can be cached.
struct StagePlayer: Codable, Hashable {
    let id: String
    let familyName: String
    let givenName: String
    let fullName: String
    let photoURL: String?
    /// Set while this player gives way to an opponent whose colour is too close to theirs.
    private var borrowed: UInt32?

    init?(id: String?, player: PlayerDTO) {
        self.init(id: id, first: player.firstName ?? "", last: player.surname ?? "", flag: player.flagEmoji, photoURL: player.photoUrl)
    }

    /// Names in the order the backend has them. Nil without a name.
    init?(id: String?, first: String, last: String, flag: String?, photoURL: String?) {
        guard !(first.isEmpty && last.isEmpty) else { return nil }
        // The backend stores Chinese names family-first: first_name "Wu", surname "Yize".
        let familyFirst = PlayerNameHelper.isChinesePlayer(flagEmoji: flag)
        self.id = id ?? "\(first) \(last)"
        familyName = familyFirst || last.isEmpty ? first : last
        givenName = familyFirst ? last : first
        fullName = [first, last].filter { !$0.isEmpty }.joined(separator: " ")
        self.photoURL = photoURL
    }

    var style: PlayerStyle { borrowed.map(PlayerStyle.init) ?? own }

    private var own: PlayerStyle { .style(familyName: familyName, givenName: givenName, fullName: fullName) }
    private var isKnown: Bool { PlayerStyle.isKnown(familyName: familyName, givenName: givenName) }

    /// Two opponents in colours that can be told apart. Hand-picked colours stay;
    /// otherwise the name decides who gives way, so a match looks the same everywhere.
    static func opponents(_ home: StagePlayer?, _ away: StagePlayer?) -> (home: StagePlayer?, away: StagePlayer?) {
        guard var home, var away, home.fullName != away.fullName, !(home.isKnown && away.isKnown),
              home.own.difference(to: away.own) < PlayerStyle.clearDifference else { return (home, away) }
        let homeGivesWay = home.isKnown == away.isKnown ? home.fullName > away.fullName : away.isKnown
        if homeGivesWay {
            home.borrowed = PlayerStyle.away(from: away.own, fullName: home.fullName).hex
        } else {
            away.borrowed = PlayerStyle.away(from: home.own, fullName: away.fullName).hex
        }
        return (home, away)
    }

    var initials: String {
        (givenName.prefix(1) + familyName.prefix(1)).uppercased()
    }
}

extension Font {
    /// Big, wide and heavy: names, scores and countdowns.
    static func stage(_ size: CGFloat, weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight).width(.expanded)
    }
}

extension UIFont {
    /// `Font.stage` for UIKit screens; grows with the user's text size.
    static func stage(_ size: CGFloat, weight: UIFont.Weight = .heavy, relativeTo style: UIFont.TextStyle = .body) -> UIFont {
        UIFontMetrics(forTextStyle: style).scaledFont(for: .systemFont(ofSize: size, weight: weight, width: .expanded))
    }
}
