//
//  Award.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2026-11-28.
//

import Foundation

// An activity award, unlocked once the user's records reach its threshold
struct Award: Identifiable, Equatable {
    enum Kind {
        case singleRideDistance
        case totalDistance
    }

    // Stable identifier used to store the award as unlocked, never change it for an existing award
    let id: String
    let kind: Kind
    // Thresholds are always metric (m for distances)
    let threshold: Double
    let medal: Medal
    // Alternate app icon this award unlocks, or nil for a badge only
    let unlocksIcon: String?

    // The user's current value for this award's kind
    func value(_ records: RideRecords) -> Double {
        switch kind {
        case .singleRideDistance:
            return records.longestDistance?.value ?? 0.0
        case .totalDistance:
            return records.totalDistance
        }
    }

    // Progress towards the threshold, from 0 to 1
    func progress(_ records: RideRecords) -> Double {
        guard threshold > 0 else { return 1.0 }
        return min(max(value(records)/threshold, 0.0), 1.0)
    }

    func isMet(by records: RideRecords) -> Bool {
        return value(records) >= threshold
    }

    func title(usingMetric: Bool) -> String {
        switch kind {
        case .singleRideDistance:
            let distanceString = MetricsFormatting.formatDistance(distance: threshold, usingMetric: usingMetric)
            return "Cycle at least \(distanceString) in a single ride"
        case .totalDistance:
            let distanceString = MetricsFormatting.formatDistance(distance: threshold, usingMetric: usingMetric)
            return "Cycle a total of at least \(distanceString)"
        }
    }
}

enum Awards {
    // The order awards are shown in. The original six come first
    static let all: [Award] = [
        Award(id: "single-10km", kind: .singleRideDistance, threshold: 10.0 * 1000, medal: .bronze, unlocksIcon: "Bronze Inverted"),
        Award(id: "single-25km", kind: .singleRideDistance, threshold: 25.0 * 1000, medal: .silver, unlocksIcon: "Silver Inverted"),
        Award(id: "single-50km", kind: .singleRideDistance, threshold: 50.0 * 1000, medal: .gold, unlocksIcon: "Gold Inverted"),
        Award(id: "total-100km", kind: .totalDistance, threshold: 100.0 * 1000, medal: .bronze, unlocksIcon: "Bronze"),
        Award(id: "total-250km", kind: .totalDistance, threshold: 250.0 * 1000, medal: .silver, unlocksIcon: "Silver"),
        Award(id: "total-500km", kind: .totalDistance, threshold: 500.0 * 1000, medal: .gold, unlocksIcon: "Gold")
    ]

    // Award IDs in the order of the legacy unlockedIcons [Bool] (index 0-2 single ride, 3-5 total distance)
    static let legacyOrder: [String] = ["single-10km", "single-25km", "single-50km", "total-100km", "total-250km", "total-500km"]

    // Award IDs for the legacy per-award "new icon" alert flags
    static let legacyAlertKeys: [String: String] = [
        "alertedBronze1": "single-10km",
        "alertedSilver1": "single-25km",
        "alertedGold1": "single-50km",
        "alertedBronze2": "total-100km",
        "alertedSilver2": "total-250km",
        "alertedGold2": "total-500km"
    ]

    static func award(id: String) -> Award? {
        return all.first { $0.id == id }
    }

    // The award that unlocks the given alternate app icon, or nil if the icon is always available
    static func award(unlockingIcon iconName: String?) -> Award? {
        guard let iconName = iconName else { return nil }
        return all.first { $0.unlocksIcon == iconName }
    }
}
