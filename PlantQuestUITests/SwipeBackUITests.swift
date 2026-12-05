import XCTest

/// Uses only local screens: no real email, account creation or destructive reset.
final class SwipeBackUITests: XCTestCase {
    override func setUp() { super.setUp();continueAfterFailure = false }
    private func dragBack(_ app: XCUIApplication, distance: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx:0.004,dy:0.48))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx:distance,dy:0.48))
        start.press(forDuration:0.1,thenDragTo:end,withVelocity:.slow,thenHoldForDuration:0.2)
    }

    func testRegistrationAndGuardianBackCancelAndCommit() {
        let app=XCUIApplication();app.launch()
        XCTAssertTrue(app.buttons["创建账号"].waitForExistence(timeout:10))
        app.buttons["创建账号"].tap()
        XCTAssertTrue(app.buttons["不满 14 岁"].waitForExistence(timeout:5))
        dragBack(app,distance:0.025)
        XCTAssertTrue(app.buttons["不满 14 岁"].exists,"short drag must leave registration open")
        app.buttons["不满 14 岁"].tap()
        app.buttons["下一步：家长确认"].tap()
        XCTAssertTrue(app.buttons["暂不开启"].waitForExistence(timeout:5))
        dragBack(app,distance:0.65)
        XCTAssertTrue(app.buttons["下一步：家长确认"].waitForExistence(timeout:5),"back returns one step without granting consent")
        XCTAssertFalse(app.buttons["暂不开启"].exists)
        dragBack(app,distance:0.65)
        XCTAssertTrue(app.buttons["创建账号"].waitForExistence(timeout:5),"second back closes the flow")
    }

    func testPasswordResetFlowCanSwipeBackWithoutSendingMail() {
        let app=XCUIApplication();app.launch()
        XCTAssertTrue(app.buttons["忘记密码？"].waitForExistence(timeout:10))
        app.buttons["忘记密码？"].tap()
        XCTAssertTrue(app.buttons["发送重置验证码"].waitForExistence(timeout:5))
        dragBack(app,distance:0.65)
        XCTAssertTrue(app.buttons["创建账号"].waitForExistence(timeout:5))
    }

    private func enterGarden(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["competition-entry"].waitForExistence(timeout:10))
        app.buttons["competition-entry"].tap()
        if app.buttons["继续"].waitForExistence(timeout:3) { app.buttons["继续"].tap() }
        // The existing review simulator can have local reward/teaching overlays.
        // Dismiss those before testing navigation beneath them.
        for _ in 0..<8 {
            let labels=["收下奖励","我知道啦","收起伙伴提示","收下徽章","稍后继续种子伙伴的引导","关闭种子伙伴的提示"]
            guard let label=labels.first(where:{ app.buttons[$0].exists && app.buttons[$0].isHittable }) else { break }
            app.buttons[label].tap()
            XCTAssertTrue(app.buttons[label].waitForNonExistence(timeout:5))
        }
    }

    func testBackpackAndExploreBackKeepGarden() {
        let app=XCUIApplication();app.launch()
        enterGarden(app)
        app.buttons["打开背包"].tap()
        XCTAssertTrue(app.buttons["收获"].waitForExistence(timeout:5))
        dragBack(app,distance:0.025)
        XCTAssertTrue(app.buttons["收获"].exists)
        dragBack(app,distance:0.65)
        XCTAssertTrue(app.buttons["拍照探索"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["收获"].exists)
        app.buttons["拍照探索"].tap()
        XCTAssertTrue(app.staticTexts["拍照探索"].waitForExistence(timeout:5))
        dragBack(app,distance:0.65)
        XCTAssertTrue(app.buttons["拍照探索"].waitForExistence(timeout:5))
    }

    func testNativeNavigationBack() {
        let app=XCUIApplication();app.launch()
        enterGarden(app)
        XCTAssertTrue(app.buttons["图鉴"].waitForExistence(timeout:5))
        app.buttons["图鉴"].tap()
        XCTAssertTrue(app.staticTexts["植物图鉴"].waitForExistence(timeout:5))
        dragBack(app,distance:0.025)
        XCTAssertTrue(app.staticTexts["植物图鉴"].exists)
        dragBack(app,distance:0.65)
        XCTAssertTrue(app.buttons["拍照探索"].waitForExistence(timeout:5))
    }

    func testFullScreenAvatarBack() {
        let app=XCUIApplication();app.launch()
        enterGarden(app)
        app.buttons["打开我的页面"].coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.35)).tap()
        XCTAssertTrue(app.buttons["更换个人头像"].waitForExistence(timeout:5))
        app.buttons["更换个人头像"].tap()
        XCTAssertTrue(app.staticTexts["选择头像"].waitForExistence(timeout:5))
        dragBack(app,distance:0.65)
        XCTAssertTrue(app.buttons["更换个人头像"].waitForExistence(timeout:5),"modal back must not pop its presenting page")
        dragBack(app,distance:0.65)
        XCTAssertTrue(app.buttons["拍照探索"].waitForExistence(timeout:5),"drawer back returns to the garden")
    }

    func testPolicySheetDismissDoesNotExitRegistration() {
        let app=XCUIApplication();app.launch()
        XCTAssertTrue(app.buttons["创建账号"].waitForExistence(timeout:10))
        app.buttons["创建账号"].tap()
        XCTAssertTrue(app.buttons["已满 14 岁"].waitForExistence(timeout:5))
        app.buttons["已满 14 岁"].tap()
        let policy=app.buttons["《隐私政策》"]
        for _ in 0..<3 where !policy.isHittable { app.swipeUp() }
        XCTAssertTrue(policy.isHittable);policy.tap()
        XCTAssertTrue(app.navigationBars["隐私政策"].waitForExistence(timeout:5))
        let start=app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.08))
        let end=app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.9))
        start.press(forDuration:0.1,thenDragTo:end,withVelocity:.slow,thenHoldForDuration:0.1)
        XCTAssertTrue(policy.waitForExistence(timeout:5),"system sheet dismiss returns to the unchanged form")
        XCTAssertFalse(app.navigationBars["隐私政策"].exists)
        dragBack(app,distance:0.65)
        XCTAssertTrue(app.buttons["创建账号"].waitForExistence(timeout:5))
    }
}
