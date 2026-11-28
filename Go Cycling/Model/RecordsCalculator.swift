//
//  RecordsCalculator.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2026-11-28.
//

import Foundation
import CoreData

// A single ride record: the value, when the ride started and which ride holds it
struct RecordEntry: Equatable {
    let value: Double
    let date: Date
    let rideID: NSManagedObjectID
}

// All-time records, always calculated from the saved rides
struct RideRecords: Equatable {
    var totalDistance: Double = 0.0
    var totalTime: Double = 0.0
    var totalRides: Int = 0
    var longestDistance: RecordEntry?
    var longestTime: RecordEntry?
    var fastestAverageSpeed: RecordEntry?
}

enum RecordsCalculator {
    // Rides must be longer than this (in m) to count for the fastest average speed
    static let minimumDistanceForAverageSpeed: Double = 999

    static func calculate(from rides: [BikeRide]) -> RideRecords {
        var records = RideRecords()
        records.totalRides = rides.count

        for ride in rides {
            records.totalDistance += ride.cyclingDistance
            records.totalTime += ride.cyclingTime

            records.longestDistance = best(records.longestDistance, ride: ride, value: ride.cyclingDistance)
            records.longestTime = best(records.longestTime, ride: ride, value: ride.cyclingTime)

            if let avgSpeed = averageSpeedForRecord(ride: ride) {
                records.fastestAverageSpeed = best(records.fastestAverageSpeed, ride: ride, value: avgSpeed)
            }
        }
        return records
    }

    // The average speed a ride counts with for the fastest average speed record, or nil if it doesn't count.
    // Only rides longer than 1 km count, and only when the average (distance/time) doesn't exceed the top speed
    static func averageSpeedForRecord(ride: BikeRide) -> Double? {
        guard ride.cyclingDistance > minimumDistanceForAverageSpeed else {
            return nil
        }
        let avgSpeed = ride.cyclingDistance/ride.cyclingTime
        let maxSpeed = ride.cyclingSpeeds.max() ?? 0.0
        guard maxSpeed >= avgSpeed, avgSpeed > 0 else {
            return nil
        }
        return avgSpeed
    }

    // Keeps the higher value. On a tie the earlier ride keeps the record, as it did when records were running totals
    private static func best(_ current: RecordEntry?, ride: BikeRide, value: Double) -> RecordEntry? {
        if let current = current {
            if value < current.value || (value == current.value && ride.cyclingStartTime >= current.date) {
                return current
            }
        }
        return RecordEntry(value: value, date: ride.cyclingStartTime, rideID: ride.objectID)
    }
}
