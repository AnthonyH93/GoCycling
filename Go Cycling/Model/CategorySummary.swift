//
//  CategorySummary.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2026-11-28.
//

import Foundation
import CoreLocation

// The values the category stats need from one ride, kept as plain values so the logic can be unit tested without Core Data
struct CategoryRide: Equatable {
    let category: String
    let distance: CLLocationDistance
    let time: TimeInterval
    let averageSpeed: CLLocationSpeed
    let startTime: Date
}

extension CategoryRide {
    init(_ bikeRide: BikeRide) {
        self.init(
            category: bikeRide.cyclingRouteName,
            distance: bikeRide.cyclingDistance,
            time: bikeRide.cyclingTime,
            averageSpeed: bikeRide.resolvedAverageSpeed,
            startTime: bikeRide.cyclingStartTime
        )
    }
}

// Totals for one route category, shown in the Manage Categories list and the category detail summary
struct CategorySummary: Identifiable, Equatable {
    let name: String
    let rideCount: Int
    let totalDistance: CLLocationDistance
    let totalTime: TimeInterval
    let firstRideDate: Date?
    let lastRideDate: Date?

    // Category names are unique, so the name is a stable identity across reloads
    var id: String { name }

    // Builds a summary for every user category, sorted case-insensitively like the other category lists.
    // Uncategorized rides aren't a category, so they're left out
    static func summaries(from rides: [CategoryRide]) -> [CategorySummary] {
        var ridesByName: [String: [CategoryRide]] = [:]
        for ride in rides where ride.category != CategoryName.uncategorized {
            ridesByName[ride.category, default: []].append(ride)
        }
        return ridesByName
            .map { summary(name: $0.key, rides: $0.value) }
            .sorted { $0.name.lowercased() < $1.name.lowercased() }
    }

    static func summary(name: String, rides: [CategoryRide]) -> CategorySummary {
        let dates = rides.map { $0.startTime }
        return CategorySummary(
            name: name,
            rideCount: rides.count,
            totalDistance: rides.reduce(0) { $0 + $1.distance },
            totalTime: rides.reduce(0) { $0 + $1.time },
            firstRideDate: dates.min(),
            lastRideDate: dates.max()
        )
    }
}

// Personal bests within one category. Each value is an index into the rides the bests were built from,
// so the view can open the matching ride
struct CategoryPersonalBests: Equatable {
    let fastestTimeIndex: Int?
    let fastestAverageSpeedIndex: Int?
    let longestDistanceIndex: Int?

    // A ride only competes for the fastest time if its distance is within this fraction of the category's median distance.
    // Otherwise one short ride would always "win"
    static let fastestTimeDistanceTolerance = 0.10

    init(rides: [CategoryRide]) {
        self.fastestTimeIndex = CategoryPersonalBests.fastestTimeIndex(in: rides)
        self.fastestAverageSpeedIndex = rides.indices
            .filter { rides[$0].averageSpeed > 0 }
            .max { rides[$0].averageSpeed < rides[$1].averageSpeed }
        self.longestDistanceIndex = rides.indices
            .filter { rides[$0].distance > 0 }
            .max { rides[$0].distance < rides[$1].distance }
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        if sorted.count % 2 == 0 {
            return (sorted[middle - 1] + sorted[middle]) / 2
        }
        return sorted[middle]
    }

    // The median distance of the rides that have one, used as the category's usual distance
    static func medianDistance(of rides: [CategoryRide]) -> CLLocationDistance? {
        median(rides.map { $0.distance }.filter { $0 > 0 })
    }

    // Indices of the rides close enough to the median distance to compare their times
    static func fastestTimeEligibleIndices(in rides: [CategoryRide]) -> [Int] {
        guard let median = medianDistance(of: rides) else { return [] }
        let tolerance = median * fastestTimeDistanceTolerance
        return rides.indices.filter { index in
            let ride = rides[index]
            return ride.distance > 0 && ride.time > 0 && abs(ride.distance - median) <= tolerance
        }
    }

    static func fastestTimeIndex(in rides: [CategoryRide]) -> Int? {
        fastestTimeEligibleIndices(in: rides).min { rides[$0].time < rides[$1].time }
    }
}

// How the Manage Categories list is ordered. The raw values are saved as the user's choice, so don't change them
enum CategorySortChoice: String, CaseIterable, Identifiable {
    case mostRides
    case recentlyRidden
    case name

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mostRides: return "Most Rides"
        case .recentlyRidden: return "Recently Ridden"
        case .name: return "Name"
        }
    }

    // Ties fall back to the name, so the order doesn't shuffle between reloads
    func sorted(_ summaries: [CategorySummary]) -> [CategorySummary] {
        summaries.sorted { a, b in
            switch self {
            case .mostRides:
                if a.rideCount != b.rideCount {
                    return a.rideCount > b.rideCount
                }
            case .recentlyRidden:
                let aDate = a.lastRideDate ?? .distantPast
                let bDate = b.lastRideDate ?? .distantPast
                if aDate != bDate {
                    return aDate > bDate
                }
            case .name:
                break
            }
            let aName = a.name.lowercased()
            let bName = b.name.lowercased()
            return aName != bName ? aName < bName : a.name < b.name
        }
    }
}
