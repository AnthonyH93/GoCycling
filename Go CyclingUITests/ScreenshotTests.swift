//
//  ScreenshotTests.swift
//  Go CyclingUITests
//
//  Created by Anthony Hopkins on 2026-11-29.
//

import XCTest
import CoreLocation

// App Store screenshot scenarios, one test per screen. Each test launches the app in screenshot
// mode (see Go Cycling/Model/ScreenshotMode.swift): a fresh in-memory store filled with the
// sample data generator's two years of rides, iCloud sync off, and preferences set by launch
// arguments. The test then navigates to its screen and captures it as an attachment named after
// the scenario.
//
// These run from the capture script (AppStoreScreenshots/screenshots.json), which erases the
// simulators, sets the status bar and locale, and exports the attachments. They are skipped in
// normal test runs unless SCREENSHOTS=1 is set in the test runner environment.
final class ScreenshotTests: XCTestCase {

    private var app: XCUIApplication!

    private var isPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }

    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SCREENSHOTS"] == "1",
                          "Screenshot scenarios only run from the capture script")
        continueAfterFailure = false
        app = XCUIApplication()
        XCUIDevice.shared.orientation = .portrait
    }

    // MARK: - Cycle

    func testCycleIdle() throws {
        let route = try recordedRoute()
        try placeSimulator(at: route.first!)
        launch()
        XCTAssertTrue(app.buttons["Start"].waitForExistence(timeout: 10))
        waitForMapTiles()
        capture("cycle-idle")
    }

    func testRideInProgress() throws {
        try startRecordedRide()
        capture("ride-in-progress")
    }

    func testRideInProgressDark() throws {
        // XCUIDevice.shared.appearance = .dark reported success but the app still rendered light,
        // so screenshot mode applies the colour scheme itself
        try startRecordedRide(["-ScreenshotAppearance", "dark"])
        capture("ride-in-progress-dark")
    }

    func testCategorizeRide() throws {
        try startRecordedRide()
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
        capture("categorize-ride")
    }

    // MARK: - History

    func testCategoryFilter() {
        launch()
        showTab("History")
        waitForRides()
        openSheet(with: app.buttons["Filter Categories Button"], showing: "Select a Category to View")
        capture("category-filter")
    }

    func testRenameCategories() {
        launch()
        showTab("History")
        waitForRides()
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
        capture("rename-categories")
    }

    // The History list keeps re-rendering while the seeded rides merge in, and a tap made during
    // that can be swallowed without presenting anything, so tap again until the sheet shows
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

    func testHistory() {
        launch()
        showTab("History")
        XCTAssertTrue(app.staticTexts["Cycling History"].waitForExistence(timeout: 10))
        waitForRides()
        if isPad {
            // iPad's History is a split view: the live set shows the list with a ride open beside it
            openFirstRide()
        }
        capture("history")
    }

    func testRideDetail() {
        launch()
        showTab("History")
        waitForRides()
        openFirstRide()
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

    private func openFirstRide() {
        firstRide.tap()
        // The detail view has the ride's route map; the list doesn't
        XCTAssertTrue(app.maps.firstMatch.waitForExistence(timeout: 10))
        waitForMapTiles()
    }

    // MARK: - Statistics

    func testStatistics() {
        launch()
        showTab("Statistics")
        XCTAssertTrue(app.staticTexts["Cycling Charts"].waitForExistence(timeout: 10))
        capture("statistics")
    }

    func testActivityHeatmap() {
        launch()
        showTab("Statistics")
        // "Activity Heatmap" is also the card's title text; the identifier is unambiguous
        let card = element("Activity Heatmap Card")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.tap()
        XCTAssertTrue(app.navigationBars["Activity Heatmap"].waitForExistence(timeout: 10))
        capture("activity-heatmap")
    }

    func testChartPastSevenDays() {
        launch()
        openCharts()
        XCTAssertTrue(app.navigationBars["Past 7 Days"].waitForExistence(timeout: 10))
        capture("chart-past-7-days")
    }

    func testChartYearToDate() {
        launch()
        openCharts()
        app.buttons["YTD"].tap()
        XCTAssertTrue(app.navigationBars["Year to Date"].waitForExistence(timeout: 10))
        capture("chart-year-to-date")
    }

    // MARK: - Settings

    func testSettings() {
        launch()
        showTab("Settings")
        XCTAssertTrue(app.staticTexts["Customization"].waitForExistence(timeout: 10))
        capture("settings")
    }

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

    func testHealthAccess() {
        // Health sync starts off; switching it on is what asks for Health access
        launch(["-healthSyncEnabled", "NO"])
        showTab("Settings")
        // A SwiftUI Toggle with a Label is an outer switch (the whole row, labelled with both lines
        // of text) around the actual switch control. Tapping the row's centre lands on the label,
        // which doesn't toggle, so tap the inner switch.
        let health = app.switches.matching(NSPredicate(format: "label CONTAINS 'Upload data to the Health app'")).firstMatch
        for _ in 0..<6 where !health.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(health.isHittable, "Health switch not found")
        // The system's Health access sheet, presented over the app. On a freshly erased simulator
        // Health's services are still starting and the first request sometimes shows nothing, so
        // switch off and on again to ask again.
        let sheetTitle = app.staticTexts["Health Access"]
        health.switches.firstMatch.tap()
        for _ in 1...2 where !sheetTitle.waitForExistence(timeout: 15) {
            health.switches.firstMatch.tap()  // off
            health.switches.firstMatch.tap()  // on: requests access again
        }
        XCTAssertTrue(sheetTitle.waitForExistence(timeout: 15), "No Health access sheet")
        capture("health-access")
    }

    // MARK: - Helpers

    // Apple's "City Bicycle Ride" route, extracted by the capture script (fixtures in
    // screenshots.json) into the folder it passes as SCREENSHOT_FIXTURES
    private var rideFile: String {
        (ProcessInfo.processInfo.environment["SCREENSHOT_FIXTURES"] ?? "") + "/ride.json"
    }

    private struct RoutePoint: Decodable {
        let latitude: Double
        let longitude: Double
    }

    private func recordedRoute() throws -> [CLLocation] {
        let data = try Data(contentsOf: URL(fileURLWithPath: rideFile))
        let points = try JSONDecoder().decode([RoutePoint].self, from: data)
        XCTAssertFalse(points.isEmpty, "Empty route in \(rideFile)")
        return points.map { CLLocation(latitude: $0.latitude, longitude: $0.longitude) }
    }

    // Starts a ride: the app replays the recorded route when Start is tapped (ScreenshotMode)
    // and holds the timer at the route's length. The simulator is placed at the route's end, so
    // the map's location dot sits where the route stops.
    private func startRecordedRide(_ extraArguments: [String] = []) throws {
        let route = try recordedRoute()
        try placeSimulator(at: route.last!)
        launch(["-ScreenshotRideFile", rideFile] + extraArguments)
        let start = app.buttons["Start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 10))
        waitForMapTiles()
    }

    // Sets the simulated location the app (and the map's location dot) sees
    private func placeSimulator(at location: CLLocation) throws {
        guard #available(iOS 16.4, *) else {
            throw XCTSkip("Simulated locations need iOS 16.4 or newer")
        }
        XCUIDevice.shared.location = XCUILocation(location: location)
    }

    private func launch(_ extraArguments: [String] = []) {
        app.launchArguments = [
            "-ScreenshotMode", "YES",
            "-ScreenshotSampleData", "YES",
            // Preferences are UserDefaults backed: these override them for this launch
            "-colour", "orange",
            "-iconIndex", "8",  // Sunset
            "-metric", "YES",
            "-healthSyncEnabled", "YES",
            "-iCloudOn", "YES",
            "-namedRoutes", "YES",  // ride categories on
            "-lastChartPeriod", "0",  // charts open on Past 7 Days
            "-lastHeatmapMetric", "0",  // heatmap shows distance
            "-telemetryEnabled", "NO",
            "-ReviewWorthyActionCount", "0"
        ] + extraArguments
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
    }

    // SwiftUI's TabView is a bottom tab bar on iPhone and a top bar on iPad
    private func showTab(_ name: String) {
        let tabBarButton = app.tabBars.buttons[name]
        let button = tabBarButton.waitForExistence(timeout: 5) ? tabBarButton : app.buttons[name].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "No '\(name)' tab")
        button.tap()
    }

    private var firstRide: XCUIElement {
        app.collectionViews.cells.firstMatch
    }

    // Seeding runs on a background context at launch; wait until the list shows rides
    private func waitForRides() {
        XCTAssertTrue(firstRide.waitForExistence(timeout: 20), "The seeded rides never appeared")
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
