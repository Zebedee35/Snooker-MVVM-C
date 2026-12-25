//
//  PlayerStyle.swift
//  Snooker
//
//  Every player owns a colour in the new interface. Known players have a
//  hand-picked one; everyone else gets a stable colour derived from their id.
//

import SwiftUI
import UIKit

struct PlayerStyle {
    let color: Color
    /// Text colour that stays readable on `color`.
    let ink: Color
    let prefersLightInk: Bool
    private let luminance: Double

    /// The empty table: used wherever no player has claimed the space yet.
    static let table = PlayerStyle(hex: 0x0C5C34)

    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255
        let g = Double((hex >> 8) & 0xFF) / 255
        let b = Double(hex & 0xFF) / 255
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)

        self.luminance = luminance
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

    static func style(playerId: String, familyName: String, givenName: String) -> PlayerStyle {
        if let hex = known[key(familyName, givenName)] { return PlayerStyle(hex: hex) }
        // Not hashValue: that is seeded per launch, and a player must keep their colour.
        let seed = playerId.utf8.reduce(UInt32(5381)) { ($0 &* 33) ^ UInt32($1) }
        return PlayerStyle(hex: fallback[Int(seed % UInt32(fallback.count))])
    }

    /// Whether this split of a name belongs to a player with a colour of their own.
    static func isKnown(familyName: String, givenName: String) -> Bool { known[key(familyName, givenName)] != nil }

    private static func key(_ familyName: String, _ givenName: String) -> String {
        "\(familyName) \(givenName.prefix(1))".lowercased().replacingOccurrences(of: "’", with: "'")
    }

    private static let known: [String: UInt32] = [
        "wu y": 0x15171C, "zhao x": 0xF49AB4, "trump j": 0x1648D6, "robertson n": 0x0B7D4B,
        "selby m": 0x7A4324, "higgins j": 0xFAC81E, "murphy s": 0xF07A1F, "wilson k": 0x0A7F86,
        "williams m": 0x8F1D3F, "hawkins b": 0x86C8F0, "o'sullivan r": 0xC41826, "allen m": 0xC99256,
        "wakelin c": 0xB7A1EA, "chang b": 0x23407C, "xiao g": 0xC3D63A, "zhou y": 0xF2806B,
        "zhang a": 0x5C3FA9, "carter a": 0xE4DCC8, "jones j": 0x58B878
    ]

    private static let fallback: [UInt32] = [
        0x2F5D8C, 0x8A3B2A, 0x3E6B57, 0x6B4A8A, 0x9A5B12, 0x3B4A5E, 0x7B2F5B, 0x4F6420
    ]
}

/// A player as the new interface shows them. Codable so results can be cached.
struct StagePlayer: Codable, Hashable {
    let id: String
    let familyName: String
    let givenName: String
    let fullName: String
    let photoURL: String?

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

    var style: PlayerStyle { .style(playerId: id, familyName: familyName, givenName: givenName) }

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
