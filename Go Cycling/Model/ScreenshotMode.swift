//
//  ScreenshotMode.swift
//  Go Cycling
//
//  Created by Anthony Hopkins on 2026-11-29.
//

#if DEBUG

import Foundation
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
//   -ScreenshotRideFile <path>     when Start is tapped, replay this recorded route through the
//                                  normal location pipeline and show the ride in progress with
//                                  the timer held at the route's length. The file is a JSON list
//                                  of {t, latitude, longitude, speed, course} points (the capture
//                                  script extracts it from one of Apple's simulated routes)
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
        guard seedsSampleData else { return }
        SampleDataGenerator.generate { count in
            print("Screenshot mode: seeded \(count) sample rides")
        }
    }

    // MARK: - Ride in progress

    struct RoutePoint: Decodable {
        let t: TimeInterval
        let latitude: CLLocationDegrees
        let longitude: CLLocationDegrees
        let speed: CLLocationSpeed
        let course: CLLocationDirection
    }

    // The route to show as the ride in progress, if this launch asked for one
    static let rideInProgress: [RoutePoint]? = {
        guard isActive, let path = UserDefaults.standard.string(forKey: "ScreenshotRideFile") else { return nil }
        do {
            let points = try JSONDecoder().decode([RoutePoint].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
            return points.isEmpty ? nil : points
        } catch {
            print("Screenshot mode: couldn't read the ride at \(path): \(error)")
            return nil
        }
    }()

    // How long the ride in progress has been going, which the timer shows instead of counting
    static var rideInProgressDuration: TimeInterval? {
        rideInProgress?.last?.t
    }

    // The route as CLLocations, timestamped as if the ride started `duration` seconds ago.
    // Altitude is marked invalid (vertical accuracy -1), as in Apple's simulated routes.
    static func rideInProgressLocations() -> [CLLocation] {
        guard let points = rideInProgress, let duration = rideInProgressDuration else { return [] }
        let start = Date().addingTimeInterval(-duration)
        return points.map { point in
            CLLocation(coordinate: CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude),
                       altitude: 0, horizontalAccuracy: 5, verticalAccuracy: -1,
                       course: point.course, speed: point.speed,
                       timestamp: start.addingTimeInterval(point.t))
        }
    }
}

#endif
