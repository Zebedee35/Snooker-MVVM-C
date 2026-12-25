//
//  DuelPieces.swift
//  SnookerWidget
//
//  What the Live Activity and the Home Screen widget are both made of: faces
//  as balls, halves in the players' colours, and the race as a row of balls.
//

import SwiftUI
import WidgetKit

extension StagePlayer {
    /// From a name alone ("Judd Trump", "Wu Yize"), as the backend sends it
    /// when it starts a Live Activity. Known players show which part is the
    /// family name; for anyone else the whole name stands in for it.
    init?(name: String) {
        let parts = name.split(separator: " ", maxSplits: 1).map(String.init)
        guard name != "TBD", let first = parts.first else { return nil }
        let last = parts.count > 1 ? parts[1] : ""
        if PlayerStyle.isKnown(familyName: last, givenName: first) {
            self.init(id: nil, first: first, last: last, flag: nil, photoURL: nil)
        } else if PlayerStyle.isKnown(familyName: first, givenName: last) {
            self.init(id: nil, first: first, last: last, flag: "🇨🇳", photoURL: nil)
        } else {
            self.init(id: nil, first: name, last: "", flag: nil, photoURL: nil)
        }
    }
}

/// A portrait from the shared store, or initials in the player's colour.
struct FaceBall: View {
    let player: StagePlayer?
    let side: CGFloat
    /// On black the ball carries its colour as a ring; on its own half it doesn't need to.
    var ring: Color?

    var body: some View {
        ZStack {
            if let player {
                Circle().fill(player.style.color)
                if let image = FaceStore.image(of: player.fullName, side: side) {
                    portrait(Image(uiImage: image).resizable())
                } else {
                    Text(verbatim: player.initials).font(.stage(side * 0.34)).foregroundStyle(player.style.ink)
                }
            }
        }
        .frame(width: side, height: side)
        .clipShape(Circle())
        .overlay { Circle().strokeBorder(ring ?? player?.style.ink.opacity(0.3) ?? .white.opacity(0.5), lineWidth: side < 30 ? 1.5 : 2) }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func portrait(_ image: Image) -> some View {
        if #available(iOS 18.0, *) {
            image.widgetAccentedRenderingMode(.fullColor).scaledToFill()
        } else {
            image.scaledToFill()
        }
    }
}

/// Every frame that can be played, as a ball: won frames fill up from each
/// player's end, and whoever gets past the middle has the match.
struct RaceRow: View {
    let home: Int
    let away: Int
    let target: Int
    let homeColor: Color
    let awayColor: Color
    var ballSide: CGFloat = 13

    var body: some View {
        let total = target * 2 - 1
        HStack(spacing: total > 21 ? 2 : 4) {
            ForEach(0..<total, id: \.self) { index in
                let color: Color? = index < home ? homeColor : index >= total - away ? awayColor : nil
                Circle()
                    .fill(color ?? .clear)
                    .overlay { Circle().strokeBorder(.white.opacity(color == nil ? (index == target - 1 ? 0.9 : 0.35) : 0), lineWidth: 1.2) }
                    .frame(maxWidth: ballSide, maxHeight: ballSide)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: ballSide)
        .accessibilityHidden(true)
    }
}

/// One player's side, `isHome` on the left.
struct DuelHalf: View {
    let player: StagePlayer?
    /// Nil before the match.
    let score: Int?
    let isHome: Bool
    var hasLost = false
    var ballSide: CGFloat = 72
    /// The face above the name, for when there is height to fill.
    var isTall = false
    let ink: Color

    var body: some View {
        let layout = isTall ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            if isHome || isTall { ball }
            words
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .opacity(hasLost ? 0.7 : 1)
                .frame(maxWidth: .infinity, alignment: isTall ? .center : isHome ? .leading : .trailing)
            if !isHome, !isTall { ball }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var words: some View {
        VStack(alignment: isTall ? .center : isHome ? .leading : .trailing, spacing: 0) {
            if let score {
                Text(verbatim: player?.familyName ?? L10n.Common.tbd).font(.system(size: isTall ? 17 : 14, weight: .bold))
                Text(verbatim: "\(score)")
                    .font(.stage(46, weight: .black))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(score)))
                    .padding(.vertical, -4)
            } else {
                if let given = player?.givenName, !given.isEmpty {
                    Text(verbatim: given).font(.system(size: isTall ? 15 : 13, weight: .semibold))
                }
                Text(verbatim: player?.familyName ?? L10n.Common.tbd).font(.stage(isTall ? 23 : 19))
            }
        }
    }

    private var ball: some View {
        FaceBall(player: player, side: ballSide).saturation(hasLost ? 0.15 : 1)
    }
}

extension StagePlayer? {
    var half: PlayerStyle { self?.style ?? .table }
}

extension Color {
    /// The strip under the two halves.
    static let stageStrip = Color(.sRGB, red: 0.067, green: 0.082, blue: 0.114)
}

/// The extension keeps its own copy of the language choice; bring it up to date.
func adoptAppLanguage() {
    LanguageManager.shared.setSelection(LanguageSelection(storedValue: SharedStore.language))
}
