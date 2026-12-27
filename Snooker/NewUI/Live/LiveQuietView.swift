//
//  LiveQuietView.swift
//  Snooker
//
//  The Live screen while nobody is playing: who is next, and who won last.
//

import SwiftUI

struct LiveQuietView: View {
    let model: LiveStageModel
    let room: StageRoom
    /// How far the colours run on below, under a bar.
    let bleed: CGFloat
    let onTournament: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var size: CGSize { room.size }
    private var finalHeight: CGFloat { room.pick(188, roomy: 250) }
    /// On a wide window the last final stands beside the next match.
    private var isSplit: Bool { room.isWide && model.next != nil && model.lastFinal != nil }

    var body: some View {
        let layout = isSplit ? AnyLayout(HStackLayout(spacing: 3)) : AnyLayout(VStackLayout(spacing: 3))
        layout {
            if let next = model.next {
                nextMatch(next, width: isSplit ? size.width - sideWidth - 3 : size.width, bleed: isSplit || model.lastFinal == nil ? bleed : 0)
            }
            if let last = model.lastFinal {
                if isSplit { standingFinal(last) } else { lastFinal(last) }
            }
            if model.next == nil, model.lastFinal == nil {
                ProgressView().controlSize(.large).frame(width: size.width, height: size.height)
            }
        }
    }

    private var sideWidth: CGFloat { size.width - room.firstSide(size.width - min(400, size.width * 0.32)) }

    // MARK: Next match

    private func nextMatch(_ next: LiveStageModel.NextMatch, width full: CGFloat, bleed: CGFloat) -> some View {
        let height = room.stageHeight(max(300, size.height - (model.lastFinal == nil || isSplit ? 0 : finalHeight + 3)))
        let width = (full - 3) / 2
        let ball = min(width - 36, height * room.pick(0.42, roomy: 0.5))
        let scale = room.isRoomy ? DuelCard.scale(width: full, height: height) : 1
        func half(_ side: DuelSide, isHome: Bool) -> some View {
            DuelHalf(side: side, isHome: isHome, isStacked: false, isCompact: false, ballSide: ball,
                     hasLost: false, edges: 0...full, scale: scale, bleed: bleed, onPlayer: model.openPlayer)
                .frame(width: width, height: height + bleed)
        }
        return ZStack {
            Button {
                next.duel.isUndecided ? onTournament(next.tournamentID) : model.openMatch(next.duel.id)
            } label: {
                HStack(spacing: 3) {
                    half(next.duel.home, isHome: true)
                    half(next.duel.away, isHome: false)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle(scale: 0.985))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: [next.duel.home.player?.fullName, next.duel.away.player?.fullName, next.tournament, when(next)]
                .compactMap { $0 }.joined(separator: ", ")))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { next.duel.isUndecided ? onTournament(next.tournamentID) : model.openMatch(next.duel.id) }

            countdown(next)
                .position(x: full / 2, y: (height - ball) / 2 + 22 * scale)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .frame(width: full, height: height + bleed)
    }

    private func countdown(_ next: LiveStageModel.NextMatch) -> some View {
        VStack(spacing: 4) {
            if let date = next.duel.date {
                TimelineView(.everyMinute) { context in
                    let calendar = Calendar.current
                    let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: context.date), to: calendar.startOfDay(for: date)).day ?? 0
                    if days > 0 {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(verbatim: "\(days)").font(.stage(room.pick(44, roomy: 64), weight: .black)).tracking(-1)
                            Text(days == 1 ? L10n.SeasonHub.dayToGo : L10n.SeasonHub.daysToGo).font(room.pick(Font.subheadline, roomy: .title3).weight(.bold))
                        }
                    } else if date > context.date {
                        Text(timerInterval: context.date...date, countsDown: true)
                            .font(.stage(room.pick(30, roomy: 44), weight: .black))
                            .monospacedDigit()
                            .multilineTextAlignment(.center)
                    }
                }
            }
            Text(verbatim: next.tournament).font(room.pick(Font.subheadline, roomy: .title3).weight(.bold))
            Text(verbatim: when(next)).font(room.pick(Font.footnote, roomy: .callout).weight(.semibold)).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: room.pick(260, roomy: 360))
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func when(_ next: LiveStageModel.NextMatch) -> String {
        guard let date = next.duel.date else { return RoundName.localized(next.round) }
        let day = AppDateFormatter.display("EEEdMMM").string(from: date)
        let time = AppDateFormatter.display(AppDateFormatter.Template.time).string(from: date)
        return Calendar.current.isDateInToday(date) ? time : "\(day) · \(time)"
    }

    // MARK: Last final

    /// The final as its champion's page: colour, face and score.
    private func standingFinal(_ last: LiveStageModel.LastFinal) -> some View {
        let champion = last.final.champion, ink = champion.style.ink
        let ball = min(sideWidth * 0.62, size.height * 0.34)
        return Button { onTournament(last.tournamentID) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(L10n.LiveStage.lastFinal(last.tournament)).font(.headline.weight(.heavy)).lineLimit(2)
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.7)
                }
                Spacer(minLength: 12)
                PlayerBall(player: champion)
                    .overlay { Circle().strokeBorder(ink.opacity(0.3), lineWidth: 2) }
                    .frame(width: ball, height: ball)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 12)
                HStack(spacing: 6) {
                    Image(systemName: "trophy.fill").font(.callout)
                    Text(verbatim: champion.fullName).font(.title3.weight(.bold))
                }
                Text(verbatim: "\(last.final.championScore) – \(last.final.runnerUpScore)").font(.stage(54, weight: .black)).tracking(-1)
                HStack(spacing: 10) {
                    PlayerBall(player: last.final.runnerUp).frame(width: 44, height: 44).saturation(0.15)
                    Text(verbatim: last.final.runnerUp.fullName).font(.callout.weight(.semibold))
                }
                .padding(.top, 8)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .padding(24)
            .foregroundStyle(ink)
            .frame(width: sideWidth, height: max(300, size.height))
            .padding(.bottom, bleed)
            .background(Color(uiColor: champion.style.fill(on: colorScheme == .dark ? .dark : .light)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.985))
        .accessibilityElement(children: .combine)
    }

    /// In its champion's colour, which runs on under the bar.
    private func lastFinal(_ last: LiveStageModel.LastFinal) -> some View {
        let style = last.final.champion.style, fold = room.isTable ? StageFold.margin : 0
        return Button { onTournament(last.tournamentID) } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(L10n.LiveStage.lastFinal(last.tournament)).font(.headline.weight(.heavy))
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.7)
                }
                HStack(spacing: 14) {
                    PlayerBall(player: last.final.champion)
                        .overlay { Circle().strokeBorder(style.ink.opacity(0.3), lineWidth: 2) }
                        .frame(width: room.pick(88, roomy: 140), height: room.pick(88, roomy: 140))
                    VStack(spacing: 4) {
                        Text(verbatim: "\(last.final.championScore) – \(last.final.runnerUpScore)").font(.stage(room.pick(32, roomy: 48), weight: .black))
                        HStack(spacing: 4) {
                            Image(systemName: "trophy.fill").font(.caption)
                            Text(verbatim: last.final.champion.fullName)
                        }
                        .font(room.pick(Font.subheadline, roomy: .title3).weight(.bold))
                        Text(verbatim: last.final.runnerUp.fullName).font(room.pick(Font.subheadline, roomy: .title3).weight(.medium)).opacity(0.8)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                    PlayerBall(player: last.final.runnerUp).frame(width: room.pick(62, roomy: 100), height: room.pick(62, roomy: 100)).saturation(0.15)
                }
            }
            .padding(.horizontal, 20)
            .frame(width: size.width, height: finalHeight)
            .padding(.top, fold)
            .padding(.bottom, bleed)
            .foregroundStyle(style.ink)
            .background(Color(uiColor: style.fill(on: colorScheme == .dark ? .dark : .light)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityElement(children: .combine)
    }
}
