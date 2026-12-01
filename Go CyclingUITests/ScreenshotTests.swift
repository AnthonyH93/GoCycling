//
//  ScreenshotTests.swift
//  Go CyclingUITests
//
//  Created by Anthony Hopkins on 2026-11-29.
//

import XCTest
import CoreLocation

// App Store screenshot scenarios, one test per screen. Each test launches the app in screenshot
// mode (see Go Cycling/Model/ScreenshotMode.swift) with a fresh in-memory store, iCloud sync off,
// and the colour, data and preferences its screenshot in the live App Store set shows, all set
// by launch arguments. It then navigates to its screen and captures it as an attachment named
// after the scenario.
//
// Rides come from Apple's simulated "City Bicycle Ride" in Cupertino, the route the live set was
// recorded on. The capture script extracts it at capture time (fixtures in screenshots.json) and
// passes the folder as SCREENSHOT_FIXTURES. Statistics screens use the sample data generator.
//
// These run from the capture script (AppStoreScreenshots/screenshots.json). They are skipped in
// normal test runs unless SCREENSHOTS=1 is set in the test runner environment.
final class ScreenshotTests: XCTestCase {

    private var app: XCUIApplication!

    private var isPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }

    // MARK: - The live set, as data
    //
    // Route segments are "<from>-<to>@<timer seconds>": points are one per second of the route.
    // The timer is less than the segment's length because the app's auto-pause stops it at the
    // route's long stops (33 s at points 253-285, 91 s at 532-622); a replay doesn't auto-pause.

    // Live 01: 00:05:18, 2.09 km, 26.03 km/h on Homestead Rd
    private static let rideInProgress = "30-375@318"
    private static let rideInProgressEnd = 375
    // Live 04 (dark): the moment a ride starts on De Anza by Infinite Loop: 0.0 km, 22.72 km/h
    private static let rideJustStarted = "854-854@0"
    private static let rideJustStartedPoint = 854
    // Live 04 (light, idle): parked by Stevens Creek Blvd and De Anza Blvd
    private static let idleLocation = CLLocation(latitude: 37.32310, longitude: -122.03220)

    // Live 02/03: the two rides recorded that evening, newest first in History
    private static let historyRides = [
        "31-432@372@2026-07-04 21:12",   // 2.49 km, 6m 12s, 24.05 km/h, top 40.82 km/h (live 03)
        "457-787@247.7@2026-07-04 21:19" // 1.6 km, 4m 7s, 23.23 km/h
    ].joined(separator: ";")

    // The same rides filed under a category named "Category Name", which the live ride detail
    // (iPhone and iPad 03) and iPad History (02) show above the ride's stats. A category also adds
    // the rename button to History, which the live iPhone History (02) doesn't have.
    private static let historyRidesInCategory = historyRides
        .split(separator: ";")
        .map { "\($0)@Category Name" }
        .joined(separator: ";")

    // Live 06/07: five rides in three categories
    private static let categorizedRides = [
        "31-432@372@2026-07-04 21:12@Beach Ride",
        "457-787@247.7@2026-07-04 21:19@Beach Ride",
        "30-375@318@2026-07-03 18:05@Beach Ride",
        "0-240@232@2026-07-02 07:40@City Loop",
        "623-938@294@2026-06-28 10:15@Trail Run"
    ].joined(separator: ";")

    private enum RideData {
        case none, history, historyInCategory, categories, sample
    }

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SCREENSHOTS"] == "1",
                          "Screenshot scenarios only run from the capture script")
        continueAfterFailure = false
        app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
    }

    // MARK: - Cycle

    func testRideInProgress() throws {
        try startRide(Self.rideInProgress, at: Self.rideInProgressEnd)
        capture("ride-in-progress")
    }

    func testCycleIdle() throws {
        try placeSimulator(at: Self.idleLocation)
        launch()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))
        waitForMapTiles()
        capture("cycle-idle")
    }

    func testRideInProgressDark() throws {
        // XCUIDevice.shared.appearance = .dark reported success but the app still rendered light,
        // so screenshot mode applies the colour scheme itself
        try startRide(Self.rideJustStarted, at: Self.rideJustStartedPoint,
                      colour: "green", extraArguments: ["-ScreenshotAppearance", "dark"])
        capture("ride-in-progress-dark")
    }

    func testCategorizeRide() throws {
        try startRide(Self.rideInProgress, at: Self.rideInProgressEnd, data: .categories)
        app.buttons["Stop"].tap()
        // Confirmation alert, then the categorize sheet
        let confirm = app.alerts.buttons["Stop"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["Categorize Your Ride"].waitForExistence(timeout: 10))
        let existing = app.buttons["Use an Existing Category"]
        if existing.waitForExistence(timeout: 3) {
            existing.tap()
        }
        XCTAssertTrue(app.staticTexts["Beach Ride"].waitForExistence(timeout: 5))
        capture("categorize-ride")
    }

    // MARK: - History

    func testHistory() {
        launch(data: isPad ? .historyInCategory : .history)
        showTab("History")
        XCTAssertTrue(app.staticTexts["Cycling History"].waitForExistence(timeout: 10))
        waitForRides(count: 2)
        if isPad {
            // iPad's History is a split view: the live set shows the list with a ride open beside it
            openRide(at: 0)
        }
        capture("history")
    }

    func testRideDetail() {
        launch(data: .historyInCategory)
        showTab("History")
        waitForRides(count: 2)
        // The live set shows the earlier, longer ride (9:12 PM), second in the list
        openRide(at: 1)
        if isPad {
            // The live iPad set shows the ride on its own, with the list hidden
            let sidebarToggle = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sidebar' OR identifier CONTAINS[c] 'sidebar'")).firstMatch
            if sidebarToggle.waitForExistence(timeout: 5) {
                sidebarToggle.tap()
                waitForMapTiles()
            }
        }
        capture("ride-detail")
    }

    func testCategoryFilter() {
        launch(data: .categories)
        showTab("History")
        waitForRides(count: 5)
        openSheet(with: app.buttons["Filter Categories Button"], showing: "Select a Category to View")
        capture("category-filter")
    }

    func testRenameCategories() {
        launch(data: .categories)
        showTab("History")
        waitForRides(count: 5)
        // App bug: the first tap on the pencil after launch opens the filter sheet instead
        // (BikeRideListView's .sheet(isPresented:) closure reads a stale sheetToPresent). Close it
        // and tap again, as a user would; once the bug is fixed this goes straight through.
        let pencil = app.buttons["Rename Categories Button"]
        let filterTitle = app.staticTexts["Select a Category to View"]
        pencil.tap()
        if !app.staticTexts["Rename Your Categories"].waitForExistence(timeout: 4) {
            if filterTitle.exists {
                app.buttons["Cancel"].tap()
                XCTAssertTrue(filterTitle.waitForNonExistence(timeout: 5))
            }
            openSheet(with: pencil, showing: "Rename Your Categories")
        }
        // The live set shows City Loop being renamed
        app.buttons["City Loop"].tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 5))
        capture("rename-categories")
    }

    // MARK: - Statistics

    func testStatistics() {
        // The live set's chart card shows the year to date
        launch(data: .sample, extraArguments: ["-lastChartPeriod", "4"])
        showTab("Statistics")
        XCTAssertTrue(element("Cycling Charts Card").waitForExistence(timeout: 10))
        capture("statistics")
    }

    func testActivityHeatmap() {
        launch(data: .sample)
        showTab("Statistics")
        // "Activity Heatmap" is also the card's title text; the identifier is unambiguous
        let card = element("Activity Heatmap Card")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()
        XCTAssertTrue(app.navigationBars["Activity Heatmap"].waitForExistence(timeout: 10))
        capture("activity-heatmap")
    }

    func testChartPastSevenDays() {
        launch(data: .sample, extraArguments: ["-lastChartPeriod", "0"])
        openCharts()
        XCTAssertTrue(app.navigationBars["Past 7 Days"].waitForExistence(timeout: 10))
        capture("chart-past-7-days")
    }

    func testChartYearToDate() {
        launch(data: .sample, extraArguments: ["-lastChartPeriod", "0"])
        openCharts()
        app.buttons["YTD"].tap()
        XCTAssertTrue(app.navigationBars["Year to Date"].waitForExistence(timeout: 10))
        // The live set compares against the previous year (not saved by the app, so tap it on)
        let comparePrevious = app.switches.firstMatch
        XCTAssertTrue(comparePrevious.waitForExistence(timeout: 5))
        comparePrevious.tap()
        if comparePrevious.value as? String == "0" {
            comparePrevious.switches.firstMatch.tap()
        }
        capture("chart-year-to-date")
    }

    // MARK: - Settings

    func testSettingsSync() {
        launch()
        showTab("Settings")
        let health = app.staticTexts["Upload data to the Health app"]
        for _ in 0..<6 where !health.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(health.isHittable)
        capture("settings-sync")
    }

    func testSettings() {
        // The live set's Settings shot shows the app customized: orange with the Sunset icon
        launch(colour: "orange", extraArguments: ["-iconIndex", "8"])
        showTab("Settings")
        XCTAssertTrue(app.staticTexts["Customization"].waitForExistence(timeout: 10))
        capture("settings")
    }

    // MARK: - Helpers

    private func launch(colour: String = "blue", data: RideData = .none, extraArguments: [String] = []) {
        app.launchArguments = [
            "-ScreenshotMode", "YES",
            // Preferences are UserDefaults backed: these override them for this launch
            "-colour", colour,
            "-metric", "YES",
            "-healthSyncEnabled", "YES",
            "-iCloudOn", "YES",
            "-namedRoutes", "YES",  // ride categories on
            "-lastHeatmapMetric", "0",  // heatmap shows distance
            "-telemetryEnabled", "NO",
            "-ReviewWorthyActionCount", "0",
            "-ScreenshotRouteFile", routeFile
        ]
        switch data {
        case .none: break
        case .history: app.launchArguments += ["-ScreenshotRides", Self.historyRides]
        case .historyInCategory: app.launchArguments += ["-ScreenshotRides", Self.historyRidesInCategory]
        case .categories: app.launchArguments += ["-ScreenshotRides", Self.categorizedRides]
        case .sample: app.launchArguments += ["-ScreenshotSampleData", "YES"]
        }
        app.launchArguments += extraArguments
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
    }

    // Starts a ride: the app replays the route segment when Start is tapped (ScreenshotMode) and
    // holds the timer at the segment's timer value. The simulator is placed at the segment's last
    // point, so the map's location dot sits where the ride has got to.
    private func startRide(_ segment: String, at lastPoint: Int, colour: String = "blue",
                           data: RideData = .none, extraArguments: [String] = []) throws {
        try placeSimulator(at: try routePoint(lastPoint))
        launch(colour: colour, data: data, extraArguments: ["-ScreenshotRideInProgress", segment] + extraArguments)
        let start = app.buttons["Start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10))
        waitForMapTiles()
    }

    // Apple's "City Bicycle Ride", from the capture script's fixtures
    private var routeFile: String {
        (ProcessInfo.processInfo.environment["SCREENSHOT_FIXTURES"] ?? "") + "/route.json"
    }

    private struct RoutePoint: Decodable {
        let latitude: Double
        let longitude: Double
    }

    private func routePoint(_ index: Int) throws -> CLLocation {
        let data = try Data(contentsOf: URL(fileURLWithPath: routeFile))
        let points = try JSONDecoder().decode([RoutePoint].self, from: data)
        XCTAssertLessThan(index, points.count, "The route in \(routeFile) is too short")
        return CLLocation(latitude: points[index].latitude, longitude: points[index].longitude)
    }

    // Sets the simulated location the app (and the map's location dot) sees
    private func placeSimulator(at location: CLLocation) throws {
        guard #available(iOS 16.4, *) else {
            throw XCTSkip("Simulated locations need iOS 16.4 or newer")
        }
        XCUIDevice.shared.location = XCUILocation(location: location)
    }

    // SwiftUI's TabView is a bottom tab bar on iPhone and a top bar on iPad
    private func showTab(_ name: String) {
        let tabBarButton = app.tabBars.buttons[name]
        let button = tabBarButton.waitForExistence(timeout: 5) ? tabBarButton : app.buttons[name].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "No '\(name)' tab")
        button.tap()
    }

    private var rides: XCUIElementQuery {
        app.collectionViews.cells
    }

    // Seeding runs on background contexts at launch; wait until the list shows the rides
    private func waitForRides(count: Int) {
        XCTAssertTrue(rides.element(boundBy: count - 1).waitForExistence(timeout: 20),
                      "Expected \(count) rides in History")
    }

    private func openRide(at index: Int) {
        rides.element(boundBy: index).tap()
        // The detail view has the ride's route map; the list doesn't
        XCTAssertTrue(app.maps.firstMatch.waitForExistence(timeout: 10))
        waitForMapTiles()
    }

    // The History list keeps re-rendering while seeded rides merge in, and a tap made during that
    // can be swallowed without presenting anything, so tap again until the sheet shows
    private func openSheet(with button: XCUIElement, showing title: String) {
        let sheetTitle = app.staticTexts[title]
        for _ in 1...3 {
            button.tap()
            if sheetTitle.waitForExistence(timeout: 4) {
                return
            }
        }
        XCTFail("'\(title)' never appeared")
    }

    private func openCharts() {
        showTab("Statistics")
        // "Cycling Charts" is both the section header and the card's title; the identifier isn't
        let card = element("Cycling Charts Card")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()
    }

    // Any element by accessibility identifier, whatever type SwiftUI gives it
    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    // MapKit loads tiles over the network after the view appears
    private func waitForMapTiles() {
        Thread.sleep(forTimeInterval: 4)
    }

    private func capture(_ name: String) {
        // Let transitions and animations finish, and give iOS time to fade out the home indicator
        // (it hides itself after a moment without touches)
        Thread.sleep(forTimeInterval: 3.0)
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
