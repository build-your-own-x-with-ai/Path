import XCTest

final class PathUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testShowsSeededDailyRoute() {
        let app = XCUIApplication()
        app.launchArguments.append("-ui-testing")
        app.launch()

        XCTAssertTrue(app.navigationBars["轨迹定位"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.otherElements["statusCard"].exists)
        XCTAssertTrue(app.otherElements["routeMap"].exists)
        XCTAssertTrue(app.otherElements["summaryCard"].exists)
        XCTAssertTrue(app.staticTexts["summary-point-count-value"].exists)
    }

    func testCanSwitchDay() {
        let app = XCUIApplication()
        app.launchArguments.append("-ui-testing")
        app.launch()

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"

        let calendar = Calendar.current
        let todayDate = calendar.startOfDay(for: .now)
        let yesterdayDate = calendar.date(byAdding: .day, value: -1, to: todayDate) ?? .now

        let todayButton = app.buttons["day-\(formatter.string(from: todayDate))"]
        let yesterdayButton = app.buttons["day-\(formatter.string(from: yesterdayDate))"]

        XCTAssertTrue(todayButton.waitForExistence(timeout: 5))
        XCTAssertTrue(yesterdayButton.exists)

        yesterdayButton.tap()
        XCTAssertEqual(app.staticTexts["summary-date-value"].label, yesterdayDate.formatted(.dateTime.month().day()))

        todayButton.tap()
        XCTAssertEqual(app.staticTexts["summary-date-value"].label, todayDate.formatted(.dateTime.month().day()))
    }
}
