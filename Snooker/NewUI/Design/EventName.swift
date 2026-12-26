//
//  EventName.swift
//  Snooker
//

import Foundation

enum EventName {

    /// The backend's names carry a sponsor and a year ("Johnstone's Paint
    /// Masters 2027"). Known events drop both; others only lose the year.
    static func names(for name: String) -> (full: String, short: String) {
        let lower = name.lowercased()
        if let known = knownEvents.first(where: { lower.contains($0.full.lowercased()) }) { return known }
        // Played in many groups, each an event of its own.
        if lower.contains("championship league") {
            let group = name.firstMatch(of: /\(([^)]+)\)/).map { " · \($0.1)" } ?? ""
            return ("Championship League\(group)", "Championship League\(group)")
        }
        let plain = name.replacing(/\s+20\d\d$/, with: "")
        return (plain, plain)
    }

    /// Brand names, so not translated. "Masters" comes last: it is part of others.
    private static let knownEvents: [(full: String, short: String)] = [
        ("Champion of Champions", "Champions"), ("Shanghai Masters", "Shanghai"), ("German Masters", "German"),
        ("European Masters", "European"), ("Saudi Arabia Snooker Masters", "Saudi Arabia"),
        ("Northern Ireland Open", "N. Ireland"), ("International Championship", "International"),
        ("World Grand Prix", "Grand Prix"), ("Xi'an Grand Prix", "Xi'an"),
        ("Riyadh Season Snooker Championship", "Riyadh"), ("Players Championship", "Players"), ("Tour Championship", "Tour"),
        ("UK Championship", "UK"), ("World Championship", "World"), ("World Open", "World Open"),
        ("Shoot Out", "Shoot Out"), ("China Open", "China"), ("Wuhan Open", "Wuhan"), ("British Open", "British"),
        ("English Open", "English"), ("Scottish Open", "Scottish"), ("Welsh Open", "Welsh"),
        ("Shenzhen Open", "Shenzhen"), ("Masters", "Masters")
    ]
}
