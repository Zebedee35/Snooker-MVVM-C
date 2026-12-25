//
//  LiveQuietView.swift
//  Snooker
//
//  The Live screen while nobody is playing: who is next, and who won last.
//

import SwiftUI

struct LiveQuietView: View {
    let model: LiveStageModel
    let size: CGSize
    let onTournament: (String) -> Void

    private static let finalHeight: CGFloat = 188

    var body: some View {
        VStack(spacing: 0) {
            if let next = model.next {
                nextMatch(next)
            }
            if let last = model.lastFinal {
                lastFinal(last)
            }
            if model.next == nil, model.lastFinal == nil {
                ProgressView().controlSize(.large).frame(width: size.width, height: size.height)
            }
        }
    }

    // MARK: Next match

    private func nextMatch(_ next: LiveStageModel.NextMatch) -> some View {
        let height = max(300, size.height - (model.lastFinal == nil ? 0 : Self.finalHeight))
        let width = (size.width - 3) / 2
        let ball = min(width - 36, height * 0.42)
        func half(_ side: DuelSide, isHome: Bool) -> some View {
            DuelHalf(side: side, isHome: isHome, isStacked: false, isCompact: false, ballSide: ball,
                     hasLost: false, edges: 0...size.width, onPlayer: model.openPlayer)
                .frame(width: width, height: height)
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
                .position(x: size.width / 2, y: (height - ball) / 2 + 22)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .frame(width: size.width, height: height)
    }

    private func countdown(_ next: LiveStageModel.NextMatch) -> some View {
        VStack(spacing: 4) {
            if let date = next.duel.date {
                TimelineView(.everyMinute) { context in
                    let calendar = Calendar.current
                    let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: context.date), to: calendar.startOfDay(for: date)).day ?? 0
                    if days > 0 {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(verbatim: "\(days)").font(.stage(44, weight: .black)).tracking(-1)
                            Text(days == 1 ? L10n.SeasonHub.dayToGo : L10n.SeasonHub.daysToGo).font(.subheadline.weight(.bold))
                        }
                    } else if date > context.date {
                        Text(timerInterval: context.date...date, countsDown: true)
                            .font(.stage(30, weight: .black))
                            .monospacedDigit()
                            .multilineTextAlignment(.center)
                    }
                }
            }
            Text(verbatim: next.tournament).font(.subheadline.weight(.bold))
            Text(verbatim: when(next)).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: 260)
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

    private func lastFinal(_ last: LiveStageModel.LastFinal) -> some View {
        Button { onTournament(last.tournamentID) } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(L10n.LiveStage.lastFinal(last.tournament)).font(.headline.weight(.heavy))
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                }
                HStack(spacing: 14) {
                    PlayerBall(player: last.final.champion).frame(width: 88, height: 88)
                    VStack(spacing: 4) {
                        Text(verbatim: "\(last.final.championScore) – \(last.final.runnerUpScore)").font(.stage(32, weight: .black))
                        HStack(spacing: 4) {
                            Image(systemName: "trophy.fill").font(.caption)
                            Text(verbatim: last.final.champion.fullName)
                        }
                        .font(.subheadline.weight(.bold))
                        Text(verbatim: last.final.runnerUp.fullName).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                    PlayerBall(player: last.final.runnerUp).frame(width: 62, height: 62).saturation(0.15)
                }
            }
            .padding(.horizontal, 20)
            .frame(width: size.width, height: Self.finalHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityElement(children: .combine)
    }
}
