import XCTest

final class PlantQuestUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testFlagshipQuestCompletesFromBriefingToJournal() throws {
        let app = XCUIApplication()
        app.launch()

        tap("开始调查", in: app)
        tap("前往现场", in: app)

        let liveAR = app.buttons["进入现场 AR"]
        if liveAR.waitForExistence(timeout: 1) {
            tap("使用预置现场", in: app)
        } else if app.buttons["进入镜头观察模式"].waitForExistence(timeout: 1) {
            tap("使用预置现场", in: app)
        } else {
            tap("使用预置现场", in: app)
        }

        tap("收集这条证据", in: app)
        tap("吻合并收集", in: app)

        for _ in 0..<3 {
            tap("收集这条证据", in: app)
        }

        tap("开始推理", in: app)

        let slugSuspect = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "蜗牛或蛞蝓")
        ).firstMatch
        scrollUntilHittable(slugSuspect, in: app)
        slugSuspect.tap()

        tap("提交推理", in: app)
        tap("收入探植手账", in: app)
        tap("返回调查局", in: app)

        XCTAssertTrue(app.buttons["开始调查"].waitForExistence(timeout: 2))
    }

    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }

    private func tap(_ label: String, in app: XCUIApplication) {
        let element = app.buttons[label]
        scrollUntilHittable(element, in: app)
        element.tap()
    }

    private func scrollUntilHittable(
        _ element: XCUIElement,
        in app: XCUIApplication,
        attempts: Int = 5
    ) {
        var remainingAttempts = attempts
        while !element.isHittable && remainingAttempts > 0 {
            app.swipeUp()
            remainingAttempts -= 1
        }
        XCTAssertTrue(element.waitForExistence(timeout: 2))
        XCTAssertTrue(element.isHittable)
    }
}
