//
//  PlayerBall.swift
//  Snooker
//
//  A player's portrait as a ball. Falls back to initials in their colour.
//

import SwiftUI

struct PlayerBall: View {
    let player: StagePlayer
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                player.style.color
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                } else {
                    Text(verbatim: player.initials)
                        .font(.stage(proxy.size.width * 0.32))
                        .foregroundStyle(player.style.ink)
                }
            }
        }
        .clipShape(Circle())
        .aspectRatio(1, contentMode: .fit)
        .task(id: player.photoURL) {
            image = PortraitStore.cached(player.photoURL)
            if image == nil { image = await PortraitStore.load(player.photoURL) }
        }
        .accessibilityHidden(true)
    }
}

/// Decoded portraits, kept in memory; URLSession's own cache covers the disk.
enum PortraitStore {
    private static let cache = NSCache<NSString, UIImage>()

    static func cached(_ address: String?) -> UIImage? {
        address.flatMap { cache.object(forKey: $0 as NSString) }
    }

    /// A copy sized for a small view, so a ring of 32 faces doesn't hold and
    /// scale down 32 full photographs on every frame.
    static func thumbnail(_ address: String?, side: CGFloat) async -> UIImage? {
        var image = cached(address)
        if image == nil { image = await load(address) }
        guard let image, image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = side / min(image.size.width, image.size.height)
        guard scale < 1 else { return image }
        return await image.byPreparingThumbnail(ofSize: CGSize(width: image.size.width * scale, height: image.size.height * scale))
    }

    static func load(_ address: String?) async -> UIImage? {
        guard let address, let url = URL(string: address),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let image = UIImage(data: data) else { return nil }
        let ready = await image.byPreparingForDisplay() ?? image
        cache.setObject(ready, forKey: address as NSString)
        return ready
    }
}
