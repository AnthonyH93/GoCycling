//
//  Go_CyclingTests.swift
//  Go CyclingTests
//
//  Created by Anthony Hopkins on 2021-03-14.
//

import XCTest
@testable import Go_Cycling

class Go_CyclingTests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testExample() throws {
        // This is an example of a functional test case.
        // Use XCTAssert and related functions to verify your tests produce the correct results.
    }

    func testPerformanceExample() throws {
        // This is an example of a performance test case.
        self.measure {
            // Put the code you want to measure the time of here.
        }
    }

    // MARK: CategoryName

    func testCategoryNameTrimsWhitespace() {
        XCTAssertEqual(CategoryName.normalized("  Commute \n"), "Commute")
    }

    func testCategoryNameRejectsEmptyAndWhitespace() {
        XCTAssertEqual(CategoryName.validate("", existing: []), .empty)
        XCTAssertEqual(CategoryName.validate("   ", existing: []), .empty)
    }

    func testCategoryNameRejectsReservedNamesInAnyCase() {
        XCTAssertEqual(CategoryName.validate("All", existing: []), .reserved)
        XCTAssertEqual(CategoryName.validate("uncategorized", existing: []), .reserved)
        XCTAssertEqual(CategoryName.validate(" ALL ", existing: []), .reserved)
    }

    func testCategoryNameFindsDuplicatesCaseInsensitively() {
        let existing = ["Loop B", "River Loop"]
        XCTAssertEqual(CategoryName.validate("loop b ", existing: existing), .duplicate("Loop B"))
        XCTAssertEqual(CategoryName.validate("Hill Climb", existing: existing), .valid)
    }

    func testCategoryNameAllowsKeepingOrRecasingOwnName() {
        let existing = ["Loop A", "Loop B"]
        XCTAssertEqual(CategoryName.validate("loop a", existing: existing, excluding: "Loop A"), .valid)
        XCTAssertEqual(CategoryName.validate("Loop B", existing: existing, excluding: "Loop A"), .duplicate("Loop B"))
    }

    // MARK: Category stats

    private func ride(_ category: String = "Loop", distance: Double, time: Double = 1000, speed: Double = 5, day: Double = 0) -> CategoryRide {
        CategoryRide(category: category, distance: distance, time: time, averageSpeed: speed, startTime: Date(timeIntervalSince1970: day * 86_400))
    }

    func testCategorySummariesGroupTotalAndSortCategories() {
        let rides = [
            ride("river loop", distance: 10_000, time: 1_800, day: 3),
            ride("Commute", distance: 5_000, time: 900, day: 1),
            ride(CategoryName.uncategorized, distance: 20_000, time: 3_600, day: 2),
            ride("river loop", distance: 12_000, time: 2_000, day: 5)
        ]
        let summaries = CategorySummary.summaries(from: rides)
        XCTAssertEqual(summaries.map { $0.name }, ["Commute", "river loop"])
        let loop = summaries[1]
        XCTAssertEqual(loop.rideCount, 2)
        XCTAssertEqual(loop.totalDistance, 22_000)
        XCTAssertEqual(loop.totalTime, 3_800)
        XCTAssertEqual(loop.firstRideDate, Date(timeIntervalSince1970: 3 * 86_400))
        XCTAssertEqual(loop.lastRideDate, Date(timeIntervalSince1970: 5 * 86_400))
    }

    func testCategorySummariesEmptyWithoutCategories() {
        XCTAssertTrue(CategorySummary.summaries(from: []).isEmpty)
        XCTAssertTrue(CategorySummary.summaries(from: [ride(CategoryName.uncategorized, distance: 1_000)]).isEmpty)
    }

    func testMedianOddEvenAndEmpty() {
        XCTAssertNil(CategoryPersonalBests.median([]))
        XCTAssertEqual(CategoryPersonalBests.median([3, 1, 2]), 2)
        XCTAssertEqual(CategoryPersonalBests.median([4, 1, 3, 2]), 2.5)
        XCTAssertEqual(CategoryPersonalBests.median([7]), 7)
    }

    func testMedianDistanceIgnoresRidesWithoutDistance() {
        let rides = [ride(distance: 0), ride(distance: 10_000), ride(distance: 12_000), ride(distance: 0)]
        XCTAssertEqual(CategoryPersonalBests.medianDistance(of: rides), 11_000)
    }

    func testFastestTimeIgnoresMuchShorterRides() {
        let rides = [
            ride(distance: 10_000, time: 1_800),
            ride(distance: 10_500, time: 1_700),
            ride(distance: 2_000, time: 300),   // Short ride with the lowest time, outside the ±10% window
            ride(distance: 9_600, time: 1_750)
        ]
        // Median is 9_800 m, so the window is 8_820...10_780 m
        XCTAssertEqual(CategoryPersonalBests.fastestTimeEligibleIndices(in: rides), [0, 1, 3])
        XCTAssertEqual(CategoryPersonalBests.fastestTimeIndex(in: rides), 1)
    }

    func testFastestTimeWindowIsInclusive() {
        let rides = [ride(distance: 9_000, time: 900), ride(distance: 10_000, time: 1_000), ride(distance: 11_000, time: 1_200)]
        // Both ends are exactly 10% from the 10 km median
        XCTAssertEqual(CategoryPersonalBests.fastestTimeEligibleIndices(in: rides), [0, 1, 2])
        XCTAssertEqual(CategoryPersonalBests.fastestTimeIndex(in: rides), 0)
    }

    func testFastestTimeSkipsRidesWithoutTime() {
        let rides = [ride(distance: 10_000, time: 0), ride(distance: 10_000, time: 1_500)]
        XCTAssertEqual(CategoryPersonalBests.fastestTimeIndex(in: rides), 1)
        XCTAssertNil(CategoryPersonalBests.fastestTimeIndex(in: []))
    }

    func testPersonalBestsSpeedAndDistanceUseAllRides() {
        let rides = [
            ride(distance: 10_000, speed: 6),
            ride(distance: 2_000, speed: 9),    // Short but fastest average speed
            ride(distance: 25_000, speed: 5)    // Longest, outside the fastest time window
        ]
        let bests = CategoryPersonalBests(rides: rides)
        XCTAssertEqual(bests.fastestAverageSpeedIndex, 1)
        XCTAssertEqual(bests.longestDistanceIndex, 2)
        XCTAssertEqual(bests.fastestTimeIndex, 0)
    }

    func testPersonalBestsEmpty() {
        let bests = CategoryPersonalBests(rides: [])
        XCTAssertNil(bests.fastestTimeIndex)
        XCTAssertNil(bests.fastestAverageSpeedIndex)
        XCTAssertNil(bests.longestDistanceIndex)
    }

    func testSpeedComparisonUsesMostRecentRides() throws {
        let rides = (0..<7).map { ride(distance: 10_000, speed: Double($0 + 1), day: Double($0)) }
        let comparison = try XCTUnwrap(CategorySpeedComparison(rides: rides))
        // The last five rides have speeds 3...7, all seven have 1...7
        XCTAssertEqual(comparison.recentRideCount, 5)
        XCTAssertEqual(comparison.recentAverageSpeed, 5, accuracy: 0.0001)
        XCTAssertEqual(comparison.overallAverageSpeed, 4, accuracy: 0.0001)
        XCTAssertNil(CategorySpeedComparison(rides: [ride(distance: 1_000, speed: 0)]))
    }

    func testCategoryConfirmationText() {
        XCTAssertEqual(CategoriesViewModel.mergeConfirmationTitle(source: "A", target: "B"), "Merge 'A' into 'B'?")
        XCTAssertEqual(CategoriesViewModel.mergeConfirmationMessage(rideCount: 3, target: "B"), "All 3 rides will move to 'B'.")
        XCTAssertEqual(CategoriesViewModel.removeConfirmationTitle(name: "X"), "Remove 'X'?")
        XCTAssertEqual(CategoriesViewModel.removeConfirmationMessage(rideCount: 4), "Its 4 rides become Uncategorized. The rides aren't deleted.")
    }
}
