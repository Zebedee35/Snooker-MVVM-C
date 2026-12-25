//
//  SharedStore.swift
//  Snooker
//
//  SHARED between the app and the widget extension.
//
//  The two run in separate sandboxes; the App Group is the only place both can
//  read. The app leaves its settings here, and whoever downloads a portrait
//  leaves a small copy, because a Live Activity cannot use the network.
//

import Foundation
import ImageIO
import UIKit
import UniformTypeIdentifiers

nonisolated enum SharedStore {

    static let group = "group.coders35.Snooker"

    private static var defaults: UserDefaults? { UserDefaults(suiteName: group) }

    private enum Keys {
        static let backendURL = "backend_url"
        static let backendKey = "backend_key"
        static let language = "app_language"
        static let classic = "use_classic_ui"
    }

    /// Written by the app on every launch and whenever one of these changes.
    static func publish(backendURL: URL, backendKey: String, language: String, usesClassic: Bool) {
        defaults?.set(backendURL.absoluteString, forKey: Keys.backendURL)
        defaults?.set(backendKey, forKey: Keys.backendKey)
        defaults?.set(language, forKey: Keys.language)
        defaults?.set(usesClassic, forKey: Keys.classic)
    }

    /// Nil until the app has been opened once.
    static var backend: (url: URL, key: String)? {
        guard let url = defaults?.string(forKey: Keys.backendURL).flatMap(URL.init(string:)),
              let key = defaults?.string(forKey: Keys.backendKey) else { return nil }
        return (url, key)
    }

    static var language: String? { defaults?.string(forKey: Keys.language) }
    static var usesClassic: Bool { defaults?.bool(forKey: Keys.classic) ?? false }
}

/// Portraits by player name: a Live Activity started by the backend knows
/// nothing else about its players.
nonisolated enum FaceStore {

    private static let side = 240
    private static let lifetime: TimeInterval = 30 * 86400

    /// Gives up quickly: a match without portraits beats an empty widget.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForResource = 6
        return URLSession(configuration: configuration)
    }()

    static func hasImage(of fullName: String) -> Bool {
        file(for: fullName).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
    }

    /// Exactly as large as it is drawn: the Dynamic Island shows a grey blank
    /// instead of any image bigger than its place.
    static func image(of fullName: String, side: CGFloat) -> UIImage? {
        guard let file = file(for: fullName), let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = thumbnail(of: source, pixels: Int(side * 3)) else { return nil }
        return UIImage(cgImage: image, scale: 3, orientation: .up)
    }

    /// Downloads the portrait unless a recent copy is there. True when a new one was written.
    @discardableResult
    static func save(_ address: String?, of fullName: String) async -> Bool {
        guard let address, let url = URL(string: address), let file = file(for: fullName) else { return false }
        let written = try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date
        if let written, Date().timeIntervalSince(written) < lifetime { return false }
        guard let (data, _) = try? await session.data(from: url), let small = thumbnail(of: data) else { return false }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Readable while the phone is locked, which is when it is needed most.
        return (try? small.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
    }

    private static func file(for fullName: String) -> URL? {
        let name = fullName.lowercased().unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? String($0) : "-" }.joined()
        guard !name.isEmpty else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedStore.group)?
            .appendingPathComponent("faces", isDirectory: true).appendingPathComponent(name + ".png")
    }

    /// Never decodes the full photograph: widgets have very little memory.
    private static func thumbnail(of source: CGImageSource, pixels: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels
        ] as CFDictionary)
    }

    private static func thumbnail(of data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = thumbnail(of: source, pixels: side) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
}

/// The address a tap on a widget or Live Activity opens in the app.
nonisolated enum MatchLink {
    static func url(for matchID: String) -> URL? { URL(string: "snooker://match/\(matchID)") }

    static func matchID(from url: URL) -> String? {
        guard url.scheme == "snooker", url.host() == "match", url.pathComponents.count > 1 else { return nil }
        return url.pathComponents[1]
    }
}
