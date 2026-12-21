//
//  PairingUITests.swift
//  End to end over wifi: run tools/mock_console.py first, on the same Mac.
//

import XCTest

final class PairingUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    @MainActor
    func testPairWithMockConsoleAndSyncItsWalks() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-resetState"]
        app.launch()

        // Step 1: Bonjour finds the mock console.
        let console = app.buttons.containing(.staticText, identifier: "Mock console").firstMatch
        guard console.waitForExistence(timeout: 20) else {
            throw XCTSkip("No mock console on the network. Start tools/mock_console.py.")
        }
        console.tap()

        // Step 2: the code, then Allow on the console (the mock allows after 2 s).
        let pair = app.buttons["Codes match, pair"]
        XCTAssert(pair.waitForExistence(timeout: 15))
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Pairing as'")).count, 1)
        pair.tap()

        // Step 3: paired, then Health's own sheet.
        let continueButton = app.buttons["Continue"]
        XCTAssert(continueButton.waitForExistence(timeout: 20))
        continueButton.tap()
        grantHealth(app)

        // The mock's walks arrive and are saved.
        XCTAssert(app.staticTexts["Mock hill"].waitForExistence(timeout: 40))
        let saved = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'In Apple Health'")).firstMatch
        XCTAssert(saved.waitForExistence(timeout: 40))
    }

    @MainActor
    private func grantHealth(_ app: XCUIApplication) {
        let turnOnAll = app.staticTexts["Turn On All"]
        if turnOnAll.waitForExistence(timeout: 10) {
            turnOnAll.tap()
            let allow = app.buttons["Allow"]
            if allow.waitForExistence(timeout: 5) { allow.tap() }
        }
    }
}
