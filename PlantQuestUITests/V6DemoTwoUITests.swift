import XCTest

/// One walkthrough for an iPhone or simulator. It changes only
/// the in-memory demo and keeps the user's formal garden untouched.
final class V6DemoTwoUITests: XCTestCase {
    @MainActor
    func testShopPlacementAndRetainedEnvironmentLetters() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launch()
        let demoEntry = app.buttons["进入演示花园"]
        XCTAssertTrue(demoEntry.waitForExistence(timeout: 5))
        if !demoEntry.isHittable { app.scrollViews.firstMatch.swipeUp() }
        demoEntry.tap()
        let demoTwo = app.buttons["demo-choice-demoTwo"]
        XCTAssertTrue(demoTwo.waitForExistence(timeout: 5))
        demoTwo.tap()
        XCTAssertTrue(app.buttons["花园信箱，有新来信"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["9,999"].exists)
        screenshot(app, "演示2初始布置")

        app.buttons["小鸟驿站"].tap()
        XCTAssertTrue(app.buttons["装饰"].waitForExistence(timeout: 5))
        app.buttons["装饰"].tap()
        app.buttons["花园长椅，90积分"].tap()
        app.buttons["90★ 兑换 · 放入家具背包"].tap()
        XCTAssertTrue(app.buttons["确认兑换 · 90 积分"].waitForExistence(timeout: 3))
        app.buttons["确认兑换 · 90 积分"].tap()
        XCTAssertTrue(app.staticTexts["剩余积分 9,909"].waitForExistence(timeout: 5))
        screenshot(app, "商店兑换成功")
        app.buttons["收起小鸟商店"].tap()
        app.buttons["打开背包"].tap()
        app.buttons["家具"].tap()
        XCTAssertTrue(app.buttons["garden-inventory-bench"].waitForExistence(timeout: 3))
        app.buttons["garden-inventory-bench"].tap()
        XCTAssertTrue(app.staticTexts["点选花园里的空位摆放 花台长椅"].waitForExistence(timeout: 3))
        tapReference(app, x: 196, y: 610) // Center of a free 3×3 plot at (11,11).
        XCTAssertTrue(app.buttons["花台长椅"].waitForExistence(timeout: 3))
        screenshot(app, "兑换后布置长椅")

        app.buttons["花园信箱，有新来信"].tap()
        XCTAssertTrue(app.buttons["打开向日葵来信"].waitForExistence(timeout: 3))
        app.buttons["打开向日葵来信"].tap()
        XCTAssertTrue(app.buttons["去看看向日葵"].waitForExistence(timeout: 3))
        screenshot(app, "第一封环境来信")
        app.buttons["去看看向日葵"].tap()
        app.buttons["选择移栽工具 →"].tap()
        tapReference(app, x: 268, y: 550) // A dry cell at (11,8), clear of the bench.
        XCTAssertTrue(app.buttons["收下奖励"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["积分 +20"].exists)
        XCTAssertTrue(app.staticTexts["经验 +20"].exists)
        screenshot(app, "有效移栽奖励")
        app.buttons["收下奖励"].tap()
        XCTAssertTrue(app.buttons["花园信箱，有新来信"].waitForExistence(timeout: 25))
        screenshot(app, "恢复后第二封未读信")
        app.buttons["花园信箱，有新来信"].tap()
        app.buttons["打开向日葵来信"].tap()
        XCTAssertTrue(app.staticTexts["搬家后，我又精神啦！"].waitForExistence(timeout: 3))
        screenshot(app, "恢复来信")
        app.buttons["收好这封信"].tap()
        XCTAssertTrue(app.buttons["花园信箱"].waitForExistence(timeout: 3))
        app.buttons["花园信箱"].tap()
        let original = app.buttons.containing(.staticText, identifier: "我的脚下总是湿湿的").firstMatch
        XCTAssertTrue(original.waitForExistence(timeout: 3))
        original.tap()
        XCTAssertTrue(app.buttons["去看看向日葵"].waitForExistence(timeout: 3))
        app.buttons["返回信箱"].tap()
        XCTAssertTrue(app.buttons.containing(.staticText, identifier: "搬家后，我又精神啦！").firstMatch.exists)
        XCTAssertFalse(app.buttons["收下奖励"].exists)
        screenshot(app, "两封已读信保留")
        app.buttons["返回花园"].tap()
        XCTAssertTrue(app.staticTexts["9,929"].waitForExistence(timeout: 3))
    }

    @MainActor
    private func tapReference(_ app: XCUIApplication, x: CGFloat, y: CGFloat) {
        let size = app.frame.size
        let scale = max(size.width / 393, size.height / 852)
        let point = CGVector(dx: (size.width - 393 * scale) / 2 + x * scale,
                             dy: (size.height - 852 * scale) / 2 + y * scale)
        app.coordinate(withNormalizedOffset: .zero).withOffset(point).tap()
    }

    @MainActor
    private func screenshot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
