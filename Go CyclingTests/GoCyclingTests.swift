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
}
