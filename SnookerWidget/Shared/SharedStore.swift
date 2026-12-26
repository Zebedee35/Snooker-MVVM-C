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

import CryptoKit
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

/// Photographs by address, each downloaded once and kept for good. A new
/// photograph needs a new address; what an address stands for is never asked again.
nonisolated enum PhotoStore {

    /// Several views often want the same face at once; they share one download.
    private actor Downloads {
        private var running: [String: Task<Data?, Never>] = [:]

        func data(for address: String, patience: TimeInterval) async -> Data? {
            if let task = running[address] { return await task.value }
            let task = Task.detached { await PhotoStore.download(address, patience: patience) }
            running[address] = task
            let data = await task.value
            running[address] = nil
            return data
        }
    }

    private static let downloads = Downloads()

    /// Without a cache of its own: the files here are the cache.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    /// `patience` is how many seconds a download may take. Nil if there is no photograph to be had now.
    @concurrent static func data(for address: String, patience: TimeInterval = 60) async -> Data? {
        if let data = stored(address) { return data }
        return await downloads.data(for: address, patience: patience)
    }

    private static func stored(_ address: String) -> Data? {
        file(for: address).flatMap { try? Data(contentsOf: $0) }
    }

    private static func download(_ address: String, patience: TimeInterval) async -> Data? {
        // It may have arrived while this one was waiting its turn.
        if let data = stored(address) { return data }
        guard let url = URL(string: address),
              let (data, response) = try? await session.data(for: URLRequest(url: url, timeoutInterval: patience)),
              (response as? HTTPURLResponse)?.statusCode == 200, isImage(data) else { return nil }
        if let file = file(for: address) {
            var folder = file.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? folder.setResourceValues(values)
            // The widget reads these while the phone is locked.
            try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        return data
    }

    /// An error page must not be kept as somebody's face.
    private static func isImage(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
        return CGImageSourceGetCount(source) > 0 && CGImageSourceGetStatus(source) == .statusComplete
    }

    private static func file(for address: String) -> URL? {
        let name = SHA256.hash(data: Data(address.utf8)).map { String(format: "%02x", $0) }.joined()
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedStore.group)?
            .appendingPathComponent("photos", isDirectory: true).appendingPathComponent(name)
    }
}

/// Portraits by player name: a Live Activity started by the backend knows
/// nothing else about its players.
nonisolated enum FaceStore {

    private static let side = 240
    /// Gives up quickly: a match without portraits beats an empty widget.
    private static let patience: TimeInterval = 6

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

    /// Makes the portrait unless the one there is from the same address. True when a new one was written.
    @discardableResult
    static func save(_ address: String?, of fullName: String) async -> Bool {
        guard let address, let file = file(for: fullName) else { return false }
        let defaults = UserDefaults(suiteName: SharedStore.group), key = "face_" + file.lastPathComponent
        if defaults?.string(forKey: key) == address, hasImage(of: fullName) { return false }
        guard let data = await PhotoStore.data(for: address, patience: patience), let small = thumbnail(of: data) else { return false }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        // Readable while the phone is locked, which is when it is needed most.
        guard (try? small.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil else { return false }
        defaults?.set(address, forKey: key)
        return true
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
