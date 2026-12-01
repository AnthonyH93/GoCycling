//
//  ScreenshotMode.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2026-11-29.
//

#if DEBUG

import Foundation
import CoreData
import CoreLocation
import SwiftUI

// Debug only support for the App Store screenshot UI tests (Go CyclingUITests/ScreenshotTests).
// Passing -ScreenshotMode YES makes the app start from a known state, set entirely by launch
// arguments, so every capture comes out the same on every run and every device:
//
//   -ScreenshotMode YES            a fresh in-memory store with iCloud sync off, so nothing is
//                                  read from or written to the developer's data or iCloud account
//   -ScreenshotSampleData YES      fill that store with SampleDataGenerator's two years of rides
//   -ScreenshotAppearance dark     force dark (or light) mode for the app's windows. Setting the
//                                  simulator's appearance from the UI test didn't reach the app
//   -ScreenshotRouteFile <path>    a recorded route: a JSON list of {t, latitude, longitude, speed,
//                                  course} points, one per second (the capture script extracts it
//                                  from Apple's simulated "City Bicycle Ride")
//   -ScreenshotRideInProgress <from>-<to>@<seconds>
//                                  when Start is tapped, replay route points <from>...<to> through
//                                  the normal location pipeline, as if they had just been ridden,
//                                  and hold the timer at <seconds> (the moving time: a real ride's
//                                  timer auto-pauses at stops, which a replay doesn't)
//   -ScreenshotRides <from>-<to>@<seconds>@<yyyy-MM-dd HH:mm>[@<category>];...
//                                  completed rides cut from the same route, saved through
//                                  PersistenceController.storeBikeRide, optionally categorized
//
// Preferences live in UserDefaults, so the tests set those directly with launch arguments, which
// override UserDefaults for that launch: -colour orange, -iconIndex 8, -telemetryEnabled NO,
// -ReviewWorthyActionCount 0, and so on. The whole file is compiled out of release builds.
enum ScreenshotMode {

    static var isActive: Bool {
        UserDefaults.standard.bool(forKey: "ScreenshotMode")
    }

    static var seedsSampleData: Bool {
        isActive && UserDefaults.standard.bool(forKey: "ScreenshotSampleData")
    }

    // nil follows the system setting
    static var colorScheme: ColorScheme? {
        guard isActive else { return nil }
        switch UserDefaults.standard.string(forKey: "ScreenshotAppearance") {
        case "dark": return .dark
        case "light": return .light
        default: return nil
        }
    }

    // Call at the end of GoCyclingApp.init, once the (in-memory) store has loaded
    static func prepareLaunch() {
        guard isActive else { return }
        if seedsSampleData {
            SampleDataGenerator.generate { count in
                print("Screenshot mode: seeded \(count) sample rides")
            }
        }
        seedRecordedRides()
    }

    // MARK: - The recorded route

    struct RoutePoint: Decodable {
        let t: TimeInterval
        let latitude: CLLocationDegrees
        let longitude: CLLocationDegrees
        let speed: CLLocationSpeed
        let course: CLLocationDirection
    }

    static let route: [RoutePoint] = {
        guard isActive, let path = UserDefaults.standard.string(forKey: "ScreenshotRouteFile") else { return [] }
        do {
            return try JSONDecoder().decode([RoutePoint].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        } catch {
            print("Screenshot mode: couldn't read the route at \(path): \(error)")
            return []
        }
    }()

    // A stretch of the route, and the time the app should show for it
    struct Segment {
        let points: ArraySlice<RoutePoint>
        let seconds: TimeInterval

        // Parses "<from>-<to>@<seconds>"
        init?(_ spec: String) {
            let parts = spec.split(separator: "@")
            let range = parts.first?.split(separator: "-").compactMap { Int($0) } ?? []
            guard parts.count >= 2, range.count == 2, let seconds = TimeInterval(parts[1]),
                  range[0] >= 0, range[0] <= range[1], range[1] < ScreenshotMode.route.count else {
                print("Screenshot mode: bad route segment '\(spec)' for a route of \(ScreenshotMode.route.count) points")
                return nil
            }
            points = ScreenshotMode.route[range[0]...range[1]]
            self.seconds = seconds
        }

        // The points as CLLocations, the first one at `start`. Altitude is marked invalid
        // (vertical accuracy -1), as it is in Apple's simulated routes.
        func locations(startingAt start: Date) -> [CLLocation] {
            guard let first = points.first else { return [] }
            return points.map { point in
                CLLocation(coordinate: CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude),
                           altitude: 0, horizontalAccuracy: 5, verticalAccuracy: -1,
                           course: point.course, speed: point.speed,
                           timestamp: start.addingTimeInterval(point.t - first.t))
            }
        }

        var wallTime: TimeInterval {
            (points.last?.t ?? 0) - (points.first?.t ?? 0)
        }
    }

    // MARK: - Ride in progress

    static let rideInProgress: Segment? = {
        guard isActive, let spec = UserDefaults.standard.string(forKey: "ScreenshotRideInProgress") else { return nil }
        return Segment(spec)
    }()

    // What the timer shows during the ride in progress, instead of counting
    static var rideInProgressDuration: TimeInterval? {
        rideInProgress?.seconds
    }

    // The ride in progress as CLLocations, timestamped as if it had just been ridden
    static func rideInProgressLocations() -> [CLLocation] {
        guard let ride = rideInProgress else { return [] }
        return ride.locations(startingAt: Date().addingTimeInterval(-ride.wallTime))
    }

    // MARK: - Completed rides

    private static func seedRecordedRides() {
        guard let specs = UserDefaults.standard.string(forKey: "ScreenshotRides") else { return }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"

        for spec in specs.split(separator: ";") {
            // <from>-<to>@<seconds>@<date>[@<category>]
            let parts = spec.split(separator: "@", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count >= 3, let segment = Segment("\(parts[0])@\(parts[1])"),
                  let start = formatter.date(from: parts[2]) else {
                print("Screenshot mode: bad ride '\(spec)'")
                continue
            }
            let category = parts.count > 3 ? parts[3] : nil
            let locations = segment.locations(startingAt: start)
            // Distance the way the app adds it up while recording: point to point
            let distance = zip(locations, locations.dropFirst()).reduce(0.0) { $0 + $1.1.distance(from: $1.0) }

            PersistenceController.shared.storeBikeRide(
                locations: locations,
                speeds: locations.map { $0.speed },
                distance: distance,
                elevations: locations.map { _ in nil },
                startTime: start,
                time: segment.seconds,
                elapsedTime: segment.wallTime) {
                    if let category {
                        setCategory(category, forRideStartingAt: start)
                    }
                }
        }
    }

    private static func setCategory(_ category: String, forRideStartingAt start: Date) {
        PersistenceController.shared.container.performBackgroundTask { context in
            let request: NSFetchRequest<BikeRide> = BikeRide.fetchRequest()
            request.predicate = NSPredicate(format: "cyclingStartTime == %@", start as NSDate)
            guard let ride = try? context.fetch(request).first else { return }
            ride.cyclingRouteName = category
            try? context.save()
        }
    }
}

#endif
