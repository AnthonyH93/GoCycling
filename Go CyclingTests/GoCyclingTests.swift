//
//  Go_CyclingTests.swift
//  Go CyclingTests
//
//  Created by Anthony Hopkins on 2021-03-14.
//

import XCTest
import CoreData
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

    // MARK: RecordsCalculator

    // Rides live in a scratch context that is never saved
    private lazy var scratchContext: NSManagedObjectContext = {
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = PersistenceController.shared.container.persistentStoreCoordinator
        return context
    }()

    private func makeRide(distance: Double, time: Double, speeds: [Double], daysAgo: Double = 0) -> BikeRide {
        let ride = BikeRide(context: scratchContext)
        ride.cyclingDistance = distance
        ride.cyclingTime = time
        ride.cyclingSpeeds = speeds
        ride.cyclingStartTime = Date(timeIntervalSince1970: 1_700_000_000 - daysAgo * 86_400)
        ride.cyclingLatitudes = []
        ride.cyclingLongitudes = []
        ride.cyclingElevations = []
        ride.cyclingRouteName = CategoryName.uncategorized
        return ride
    }

    func testRecordsFromNoRidesAreEmpty() {
        let records = RecordsCalculator.calculate(from: [])
        XCTAssertEqual(records, RideRecords())
        XCTAssertNil(records.longestDistance)
    }

    func testRecordsTotalsAndLongest() {
        let short = makeRide(distance: 5_000, time: 1_200, speeds: [5, 6], daysAgo: 3)
        let long = makeRide(distance: 20_000, time: 3_000, speeds: [8, 9], daysAgo: 2)
        let slow = makeRide(distance: 8_000, time: 4_000, speeds: [3, 4], daysAgo: 1)
        let records = RecordsCalculator.calculate(from: [short, long, slow])

        XCTAssertEqual(records.totalRides, 3)
        XCTAssertEqual(records.totalDistance, 33_000)
        XCTAssertEqual(records.totalTime, 8_200)
        XCTAssertEqual(records.longestDistance?.value, 20_000)
        XCTAssertEqual(records.longestDistance?.rideID, long.objectID)
        XCTAssertEqual(records.longestDistance?.date, long.cyclingStartTime)
        XCTAssertEqual(records.longestTime?.value, 4_000)
        XCTAssertEqual(records.longestTime?.rideID, slow.objectID)
    }

    func testFastestAverageSpeedNeedsMoreThan999Metres() {
        let tooShort = makeRide(distance: 999, time: 60, speeds: [30])
        let records = RecordsCalculator.calculate(from: [tooShort])
        XCTAssertNil(records.fastestAverageSpeed)

        let justLongEnough = makeRide(distance: 1_000, time: 100, speeds: [20])
        XCTAssertEqual(RecordsCalculator.calculate(from: [tooShort, justLongEnough]).fastestAverageSpeed?.value, 10)
    }

    func testFastestAverageSpeedIgnoresAverageAboveTopSpeed() {
        // 10 m/s average with a 9 m/s top speed is invalid, so the slower ride holds the record
        let invalid = makeRide(distance: 10_000, time: 1_000, speeds: [9])
        let valid = makeRide(distance: 10_000, time: 2_000, speeds: [5])
        let noSpeeds = makeRide(distance: 10_000, time: 500, speeds: [])
        let records = RecordsCalculator.calculate(from: [invalid, valid, noSpeeds])
        XCTAssertEqual(records.fastestAverageSpeed?.value, 5)
        XCTAssertEqual(records.fastestAverageSpeed?.rideID, valid.objectID)
    }

    func testFastestAverageSpeedIsDistanceOverTime() {
        let ride = makeRide(distance: 12_000, time: 1_500, speeds: [10, 12])
        XCTAssertEqual(RecordsCalculator.calculate(from: [ride]).fastestAverageSpeed?.value, 8)
    }

    func testRecordTieKeepsEarlierRide() {
        let later = makeRide(distance: 10_000, time: 1_000, speeds: [12], daysAgo: 1)
        let earlier = makeRide(distance: 10_000, time: 1_000, speeds: [12], daysAgo: 5)
        let records = RecordsCalculator.calculate(from: [later, earlier])
        XCTAssertEqual(records.longestDistance?.rideID, earlier.objectID)
        XCTAssertEqual(records.fastestAverageSpeed?.rideID, earlier.objectID)
    }

    func testDeletingLongestRideMovesRecord() {
        let longest = makeRide(distance: 30_000, time: 3_000, speeds: [12])
        let next = makeRide(distance: 20_000, time: 2_000, speeds: [12])
        XCTAssertEqual(RecordsCalculator.calculate(from: [longest, next]).longestDistance?.rideID, longest.objectID)
        XCTAssertEqual(RecordsCalculator.calculate(from: [next]).longestDistance?.rideID, next.objectID)
    }

    // MARK: Awards

    private func records(longest: Double, total: Double) -> RideRecords {
        var records = RideRecords()
        records.totalDistance = total
        if longest > 0 {
            let ride = makeRide(distance: longest, time: 1_000, speeds: [])
            records.longestDistance = RecordEntry(value: longest, date: ride.cyclingStartTime, rideID: ride.objectID)
        }
        return records
    }

    func testAwardsKeepOriginalSixFirst() {
        let firstSix = Array(Awards.all.prefix(6))
        XCTAssertEqual(firstSix.map { $0.id }, Awards.legacyOrder)
        XCTAssertEqual(firstSix.map { $0.threshold }, [10_000, 25_000, 50_000, 100_000, 250_000, 500_000])
        XCTAssertEqual(firstSix.map { $0.medal }, [.bronze, .silver, .gold, .bronze, .silver, .gold])
        XCTAssertEqual(firstSix.map { $0.unlocksIcon }, ["Bronze Inverted", "Silver Inverted", "Gold Inverted", "Bronze", "Silver", "Gold"])
        XCTAssertEqual(Set(Awards.all.map { $0.id }).count, Awards.all.count)
    }

    func testAwardProgress() {
        let single10 = Awards.award(id: "single-10km")!
        let total100 = Awards.award(id: "total-100km")!
        let current = records(longest: 5_000, total: 150_000)

        XCTAssertEqual(single10.progress(current), 0.5, accuracy: 0.0001)
        XCTAssertFalse(single10.isMet(by: current))
        XCTAssertEqual(total100.progress(current), 1.0)
        XCTAssertTrue(total100.isMet(by: current))
        XCTAssertEqual(single10.progress(RideRecords()), 0.0)
    }

    func testAwardTitlesFollowUnits() {
        let single10 = Awards.award(id: "single-10km")!
        let total100 = Awards.award(id: "total-100km")!
        XCTAssertEqual(single10.title(usingMetric: true), "Cycle at least \(MetricsFormatting.formatDistance(distance: 10_000, usingMetric: true)) in a single ride")
        XCTAssertEqual(total100.title(usingMetric: false), "Cycle a total of at least \(MetricsFormatting.formatDistance(distance: 100_000, usingMetric: false))")
        XCTAssertNotEqual(single10.title(usingMetric: true), single10.title(usingMetric: false))
    }

    func testAwardProgressStrings() {
        let states = ActivityAwardsViewModel.states(rideRecords: records(longest: 12_345, total: 0), unlockedAwards: ["total-500km": Date()])
        XCTAssertEqual(states.first { $0.id == "single-10km" }?.progressString, "100% Complete")
        XCTAssertEqual(states.first { $0.id == "single-25km" }?.progressString, "49.38% Complete")
        // Unlocked awards stay complete even with no rides left
        XCTAssertEqual(states.first { $0.id == "total-500km" }?.progress, 1.0)
    }

    func testIconsUnlockFromAwards() {
        XCTAssertEqual(Awards.award(unlockingIcon: "Gold Inverted")?.id, "single-50km")
        XCTAssertEqual(Awards.award(unlockingIcon: "Silver")?.id, "total-250km")
        XCTAssertNil(Awards.award(unlockingIcon: "Ocean"))
        XCTAssertNil(Awards.award(unlockingIcon: nil))
    }

    // MARK: AwardStore

    private var testSuites: [String] = []

    private func makeDefaults() -> UserDefaults {
        let name = "GoCyclingTests.\(UUID().uuidString)"
        testSuites.append(name)
        return UserDefaults(suiteName: name)!
    }

    override func tearDown() {
        for name in testSuites {
            UserDefaults().removePersistentDomain(forName: name)
        }
        testSuites = []
        scratchContext.reset()
        super.tearDown()
    }

    func testAwardStoreUnlocksMetAwardsAndNeverRemoves() {
        let local = makeDefaults()
        let store = AwardStore(local: local, cloud: nil)
        XCTAssertTrue(store.unlockedAwards.isEmpty)

        let unlocked = store.unlockAwards(metBy: records(longest: 26_000, total: 120_000))
        XCTAssertEqual(Set(unlocked.map { $0.id }), ["single-10km", "single-25km", "total-100km"])
        XCTAssertEqual(local.array(forKey: AwardStore.legacyUnlockedIconsKey) as? [Bool], [true, true, false, true, false, false])

        // Rides deleted: nothing is taken away, and nothing new is unlocked
        XCTAssertTrue(store.unlockAwards(metBy: RideRecords()).isEmpty)
        XCTAssertEqual(store.unlockedAwards.count, 3)

        // A new store reads what was saved
        XCTAssertEqual(Set(AwardStore(local: local, cloud: nil).unlockedAwards.keys), ["single-10km", "single-25km", "total-100km"])
    }

    func testAwardStoreKeepsFirstUnlockDate() {
        let store = AwardStore(local: makeDefaults(), cloud: nil)
        let first = Date(timeIntervalSince1970: 1_000)
        store.unlockAwards(metBy: records(longest: 11_000, total: 0), date: first)
        store.unlockAwards(metBy: records(longest: 60_000, total: 0), date: Date(timeIntervalSince1970: 2_000))
        XCTAssertEqual(store.unlockedAwards["single-10km"], first)
        XCTAssertEqual(store.unlockedAwards["single-50km"], Date(timeIntervalSince1970: 2_000))
    }

    func testAwardStoreMigratesLegacyBoolArray() {
        let local = makeDefaults()
        local.set([true, false, false, true, true, false], forKey: AwardStore.legacyUnlockedIconsKey)
        let migrationDate = Date(timeIntervalSince1970: 5_000)
        let store = AwardStore(local: local, cloud: nil, now: migrationDate)

        XCTAssertEqual(Set(store.unlockedAwards.keys), ["single-10km", "total-100km", "total-250km"])
        XCTAssertEqual(store.unlockedAwards["total-250km"], migrationDate)
        XCTAssertEqual((local.dictionary(forKey: AwardStore.unlockedAwardsKey) ?? [:]).count, 3)
        // The legacy key keeps the same unlocks for a downgrade
        XCTAssertEqual(local.array(forKey: AwardStore.legacyUnlockedIconsKey) as? [Bool], [true, false, false, true, true, false])
    }

    func testAwardStoreMergesLegacyRecordsEntityIcons() {
        let store = AwardStore(local: makeDefaults(), cloud: nil)
        store.mergeLegacyUnlockedIcons([false, true, false, false, false, true])
        XCTAssertEqual(Set(store.unlockedAwards.keys), ["single-25km", "total-500km"])
    }

    func testAwardStoreMergesCloud() {
        let local = makeDefaults()
        let cloud = makeDefaults()
        local.set(["single-10km": Date(timeIntervalSince1970: 3_000)], forKey: AwardStore.unlockedAwardsKey)
        cloud.set(["single-10km": Date(timeIntervalSince1970: 1_000), "total-100km": Date(timeIntervalSince1970: 2_000)], forKey: AwardStore.unlockedAwardsKey)
        // An older version on another device only knows the legacy key
        cloud.set([false, false, true, false, false, false], forKey: AwardStore.legacyUnlockedIconsKey)

        let store = AwardStore(local: local, cloud: cloud)
        XCTAssertEqual(Set(store.unlockedAwards.keys), ["single-10km", "single-50km", "total-100km"])
        XCTAssertEqual(store.unlockedAwards["single-10km"], Date(timeIntervalSince1970: 1_000))
        XCTAssertEqual(Set((cloud.dictionary(forKey: AwardStore.unlockedAwardsKey) ?? [:]).keys), ["single-10km", "single-50km", "total-100km"])

        cloud.set(["total-500km": Date(timeIntervalSince1970: 4_000)], forKey: AwardStore.unlockedAwardsKey)
        store.mergeFromCloud()
        XCTAssertEqual(store.unlockedAwards.count, 4)
    }

    func testAwardStoreMigratesLegacyAlertFlags() {
        let local = makeDefaults()
        local.set([true, true, false, true, false, false], forKey: AwardStore.legacyUnlockedIconsKey)
        local.set(true, forKey: "alertedBronze1")
        local.set(true, forKey: "alertedBronze2")
        let store = AwardStore(local: local, cloud: nil)

        XCTAssertEqual(store.alertedAwardIDs, ["single-10km", "total-100km"])
        // Only the award unlocked without an alert is still to be alerted
        XCTAssertEqual(store.unalertedAwards().map { $0.id }, ["single-25km"])

        store.markAlerted(store.unalertedAwards())
        XCTAssertTrue(store.unalertedAwards().isEmpty)
        XCTAssertTrue(AwardStore(local: local, cloud: nil).unalertedAwards().isEmpty)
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

    func testCategorySortChoices() {
        func summary(_ name: String, rides: Int, lastRideDay: Double?) -> CategorySummary {
            CategorySummary(name: name, rideCount: rides, totalDistance: 0, totalTime: 0, firstRideDate: nil,
                            lastRideDate: lastRideDay.map { Date(timeIntervalSince1970: $0 * 86_400) })
        }
        let summaries = [
            summary("river loop", rides: 3, lastRideDay: 2),
            summary("Commute", rides: 8, lastRideDay: 1),
            summary("Beach", rides: 3, lastRideDay: 5),
            summary("Hills", rides: 1, lastRideDay: nil)
        ]
        XCTAssertEqual(CategorySortChoice.name.sorted(summaries).map { $0.name }, ["Beach", "Commute", "Hills", "river loop"])
        // Beach and river loop tie on rides, so they fall back to the name
        XCTAssertEqual(CategorySortChoice.mostRides.sorted(summaries).map { $0.name }, ["Commute", "Beach", "river loop", "Hills"])
        // A category without a ride date goes last
        XCTAssertEqual(CategorySortChoice.recentlyRidden.sorted(summaries).map { $0.name }, ["Beach", "river loop", "Commute", "Hills"])
    }

    func testCategoryConfirmationText() {
        XCTAssertEqual(CategoriesViewModel.mergeConfirmationTitle(source: "A", target: "B"), "Merge 'A' into 'B'?")
        XCTAssertEqual(CategoriesViewModel.mergeConfirmationMessage(rideCount: 3, target: "B"), "All 3 rides will move to 'B'.")
        XCTAssertEqual(CategoriesViewModel.removeConfirmationTitle(name: "X"), "Remove 'X'?")
        XCTAssertEqual(CategoriesViewModel.removeConfirmationMessage(rideCount: 4), "Its 4 rides become Uncategorized. The rides aren't deleted.")
    }
}
