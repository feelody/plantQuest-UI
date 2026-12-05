import XCTest

final class PlantQuestUITests: XCTestCase {
    func testGardenLaunches() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["拍照探索"].waitForExistence(timeout: 5))
    }
}
