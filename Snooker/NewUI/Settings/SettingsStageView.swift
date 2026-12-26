//
//  SettingsStageView.swift
//  Snooker
//
//  Settings, with its symbols on balls. The rows themselves stay the
//  system's own, so they behave the way settings do everywhere else.
//

import AuthenticationServices
import SwiftUI

struct SettingsStageView: View {
    let model: SettingsStageModel

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            let room = StageRoom(proxy.size)
            let margin = max(16, (proxy.size.width - 720) / 2)
            List {
                Section {
                    EmptyView()
                } header: {
                    Text(L10n.Settings.title)
                        .font(.stage(room.pick(30, roomy: 44)))
                        .tracking(-0.6)
                        .foregroundStyle(Color.primary)
                        .textCase(nil)
                        .listRowInsets(EdgeInsets(top: 8, leading: 4, bottom: 0, trailing: 0))
                        .accessibilityAddTraits(.isHeader)
                }
                ForEach(model.sections, id: \.title) { section in
                    Section {
                        ForEach(section.items, id: \.id) { row($0) }
                    } header: {
                        Text(verbatim: section.title).font(.headline).foregroundStyle(Color.primary).textCase(nil)
                    } footer: {
                        if section.title == L10n.Settings.Section.about { credits }
                    }
                }
            }
            .listStyle(.insetGrouped)
            // A row's two ends stay close enough to be read as one.
            .contentMargins(.leading, proxy.safeAreaInsets.leading + margin, for: .scrollContent)
            // The list itself reaches under a bar at the side; its rows must not.
            .contentMargins(.trailing, proxy.safeAreaInsets.trailing + margin, for: .scrollContent)
        }
        .background(Color(.systemGroupedBackground))
    }

    private var credits: some View {
        VStack(spacing: 4) {
            Text(L10n.Settings.byAuthor("Tayfun Susamcioglu"))
            Text(L10n.Settings.version(model.version))
        }
        .font(.footnote)
        .foregroundStyle(Color.secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }

    // MARK: Rows

    @ViewBuilder private func row(_ item: SettingsItem) -> some View {
        switch item.type {
        case .toggle:
            Toggle(isOn: Binding { item.isOn } set: { model.toggle(item, isOn: $0) }) { label(item) }
                .tint(.green)
        case .appleSignIn:
            AppleButton(isDark: colorScheme == .dark) { model.select(item) }
                .frame(height: 50)
                // Its two styles are fixed when it is made.
                .id(colorScheme)
                .listRowInsets(EdgeInsets())
        case .profile:
            Button { model.select(item) } label: { profile(item) }
        case .app:
            Button { model.select(item) } label: { app(item) }
        case .navigation, .radio, .action:
            Button { model.select(item) } label: {
                HStack {
                    label(item)
                    Spacer(minLength: 8)
                    if item.type == .navigation {
                        if let subtitle = item.subtitle { Text(verbatim: subtitle).foregroundStyle(Color.secondary) }
                        chevron
                    } else if item.isSelected {
                        Image(systemName: "checkmark").font(.body.weight(.bold)).foregroundStyle(.green)
                    }
                }
                .contentShape(Rectangle())
            }
            .accessibilityAddTraits(item.isSelected ? .isSelected : [])
        }
    }

    private var chevron: some View { Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Color(.tertiaryLabel)).accessibilityHidden(true) }

    private func label(_ item: SettingsItem) -> some View {
        HStack(spacing: 14) {
            if let icon = item.icon {
                let color = item.iconColor ?? .systemGray
                Circle().fill(Color(uiColor: color))
                    .frame(width: 32, height: 32)
                    .overlay {
                        Image(systemName: icon)
                            .font(.system(size: 14, weight: .bold))
                            // White would be lost on the yellow ball.
                            .foregroundStyle(color == .systemYellow ? Color.black : .white)
                    }
                    .accessibilityHidden(true)
            }
            Text(verbatim: item.title).foregroundStyle(item.isDestructive ? Color.red : .primary)
        }
        .padding(.vertical, 2)
    }

    private func profile(_ item: SettingsItem) -> some View {
        HStack(spacing: 14) {
            Circle().fill(PlayerStyle.table.color)
                .frame(width: 52, height: 52)
                .overlay { Text(verbatim: initials(item)).font(.stage(18)).foregroundStyle(.white) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.title).font(.headline).foregroundStyle(Color.primary)
                if let mail = item.subtitle, !mail.isEmpty { Text(verbatim: mail).font(.subheadline).foregroundStyle(Color.secondary) }
                if let nickname = model.nickname, !nickname.isEmpty { Text(verbatim: "@\(nickname)").font(.subheadline).foregroundStyle(Color.secondary) }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            chevron
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func initials(_ item: SettingsItem) -> String {
        let words = item.title.split(separator: " ")
        return [words.first, words.count > 1 ? words.last : nil].compactMap { $0?.first.map(String.init) }.joined().uppercased()
    }

    private func app(_ item: SettingsItem) -> some View {
        HStack(spacing: 14) {
            if let name = item.appIconName, let icon = UIImage(named: name) {
                Image(uiImage: icon).resizable().scaledToFill()
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.title).font(.headline).foregroundStyle(Color.primary)
                if let subtitle = item.subtitle { Text(verbatim: subtitle).font(.subheadline).foregroundStyle(Color.secondary) }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}

/// Apple's own button; the sign-in behind it belongs to the coordinator.
private struct AppleButton: UIViewRepresentable {
    let isDark: Bool
    let action: () -> Void

    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = ASAuthorizationAppleIDButton(type: .signIn, style: isDark ? .white : .black)
        button.cornerRadius = 25
        button.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return button
    }

    func updateUIView(_ button: ASAuthorizationAppleIDButton, context: Context) {}
}
