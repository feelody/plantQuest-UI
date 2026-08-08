import XCTest

final class PlantQuestUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testFlagshipQuestCompletesFromBriefingToJournal() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skip-onboarding",
            "-skip-loading",
            "-ui-test-fresh-progress"
        ]
        app.launch()

        tap("接受委托", in: app)
        tap("查看案件档案", in: app)
        tap("接受委托，前往现场", in: app)

        let arDemo = app.buttons["进入 AR 演示现场"]
        if arDemo.waitForExistence(timeout: 1) {
            arDemo.tap()
        } else {
            tap("设备不支持 AR，使用降级演示", in: app)
        }

        let elmCandidate = app.buttons["plantCandidate-chinese-elm"]
        scrollHorizontallyUntilHittable(elmCandidate, in: app)
        elmCandidate.tap()

        for observation in [
            "卵形至椭圆形",
            "单锯齿",
            "互生",
            "羽状脉，侧脉直达锯齿"
        ] {
            tap(observation, in: app)
            if observation != "羽状脉，侧脉直达锯齿" {
                tap("收下印记，观察下一项", in: app)
            }
        }
        tap("用观察依据确认，继续调查", in: app)

        XCTAssertFalse(app.buttons["切换调查模式，当前预置现场"].exists)
        XCTAssertFalse(app.staticTexts["演示"].exists)

        tap("离开调查", in: app)
        XCTAssertTrue(app.staticTexts["先把现场记录收好"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.buttons["保存并离开"].exists)
        XCTAssertTrue(app.buttons["离开但不保存"].exists)
        let continueButtons = app.buttons.matching(identifier: "继续调查")
        XCTAssertGreaterThan(continueButtons.count, 0)
        let continueInvestigation = (0..<continueButtons.count)
            .map { continueButtons.element(boundBy: $0) }
            .first(where: \.isHittable)
        XCTAssertNotNil(continueInvestigation)
        continueInvestigation?.tap()

        tap("对齐缺口轮廓", in: app)
        tap("记录我的观察", in: app)

        for review in [
            ("核对叶片背面", "未发现明显虫卵或幼虫"),
            ("比较环境线索", "地面湿润，损伤集中在低处"),
            ("对照两片叶子", "基本叶形一致，缺口是后续损伤")
        ] {
            tap(review.0, in: app)
            let observationChoice = app.buttons.matching(
                NSPredicate(format: "label CONTAINS %@", review.1)
            ).firstMatch
            scrollUntilHittable(observationChoice, in: app)
            observationChoice.tap()
            tap("记录这项观察", in: app)
        }

        tap("确认榆树为宿主", in: app)
        for label in ["排除悬铃木", "排除银杏"] {
            let candidateAction = app.buttons[label]
            scrollHorizontallyUntilHittable(candidateAction, in: app)
            candidateAction.tap()
        }
        tap("确认身份判断", in: app)
        tap("开始推理", in: app)

        let slugSuspect = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "蜗牛或蛞蝓")
        ).firstMatch
        scrollUntilHittable(slugSuspect, in: app)
        slugSuspect.tap()

        for index in 0..<4 {
            let relation = app.buttons.matching(
                NSPredicate(format: "label == %@", "更符合")
            ).element(boundBy: index)
            scrollUntilHittable(relation, in: app, attempts: 8)
            relation.tap()
        }
        tap("保留为当前结论", in: app)

        tap("提交证据链", in: app)
        tap("生成调查档案", in: app)
        tap("收入探植手账", in: app)
        tap("返回调查局", in: app)

        tap("记录", in: app)
        XCTAssertTrue(app.staticTexts["叶缘失踪案"].waitForExistence(timeout: 2))
        XCTAssertTrue(
            app.staticTexts.matching(
                NSPredicate(format: "label BEGINSWITH %@", "结论：")
            ).firstMatch.exists
        )
        XCTAssertTrue(app.staticTexts["4 条判断组成了一条可解释的证据链"].exists)
    }

    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            let app = XCUIApplication()
            app.launchArguments = ["-skip-onboarding", "-skip-loading"]
            app.launch()
        }
    }

    func testAudioAndHapticsAreGroupedInsideSettings() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-skip-onboarding", "-skip-loading"]
        app.launch()

        XCTAssertFalse(app.switches["操作音效"].exists)
        tap("我的", in: app)
        XCTAssertTrue(app.buttons["打开设置"].waitForExistence(timeout: 2))
        tap("打开设置", in: app)

        XCTAssertTrue(app.switches["操作音效"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.switches["自然环境声"].exists)
        XCTAssertTrue(app.switches["触觉反馈"].exists)
        XCTAssertTrue(app.staticTexts["隐私与数据"].exists)
    }

    func testJournalShowsAllSixAchievementBadges() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-skip-onboarding", "-skip-loading"]
        app.launch()

        tap("记录", in: app)

        for title in [
            "第一份证据",
            "叶片侦探",
            "对照观察",
            "季节记录者",
            "细节发现者",
            "校园博物家"
        ] {
            let badge = app.buttons.matching(
                NSPredicate(format: "label CONTAINS %@", title)
            ).firstMatch
            scrollUntilHittable(badge, in: app, attempts: 8)
            XCTAssertTrue(badge.exists)
        }

        let galleryScreenshot = XCTAttachment(screenshot: app.screenshot())
        galleryScreenshot.name = "Achievement Gallery"
        galleryScreenshot.lifetime = .keepAlways
        add(galleryScreenshot)
    }

    func testQuickStartConfiguresFirstLaunch() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-force-onboarding", "-ui-test-fresh-progress"]
        app.launch()

        XCTAssertFalse(app.staticTexts["正在准备校园调查…"].exists)
        XCTAssertTrue(
            app.staticTexts["把校园变成\n自然调查现场"]
                .waitForExistence(timeout: 2)
        )
        XCTAssertTrue(app.buttons["打开设置"].exists)

        for _ in 0..<3 {
            tap("继续了解", in: app)
        }

        XCTAssertTrue(app.staticTexts["叶缘失踪案"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["见习观察员"].exists)
        tap("接受委托", in: app)

        XCTAssertTrue(
            app.staticTexts["你将怎样使用探植记？"].waitForExistence(timeout: 2)
        )
        let studentRole = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "我是学生")
        ).firstMatch
        scrollUntilHittable(studentRole, in: app)
        studentRole.tap()
        XCTAssertTrue(
            app.staticTexts["创建调查员资料"].waitForExistence(timeout: 2)
        )
        tap("暂不填写，直接探索", in: app)
        XCTAssertTrue(app.buttons["开始调查"].waitForExistence(timeout: 2))
    }

    func testPlantRecognitionKeepsNavigationAndProcessInsideThePhoneLayout() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skip-onboarding",
            "-skip-loading",
            "-ui-test-plant-recognition"
        ]
        app.launch()

        let title = app.staticTexts["认识植物"]
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        XCTAssertGreaterThan(title.frame.minY, 48)

        XCTAssertTrue(
            app.staticTexts["第一步 · 确认植物"].waitForExistence(timeout: 2)
        )
        XCTAssertFalse(app.staticTexts["记特征"].exists)
        XCTAssertFalse(app.staticTexts["比候选"].exists)

        let challenge = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "观察挑战")
        ).firstMatch
        XCTAssertTrue(challenge.waitForExistence(timeout: 2))
        XCTAssertLessThan(
            challenge.frame.maxY,
            app.windows.firstMatch.frame.maxY - 34
        )

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Plant Recognition Layout"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testPlantRecognitionReviewStartsBelowTheCapturedPhoto() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skip-onboarding",
            "-skip-loading",
            "-ui-test-plant-recognition-picker"
        ]
        app.launch()

        let preview = app.descendants(matching: .any)["plantRecognitionPhotoPreview"]
        let workbenchTitle = app.staticTexts["它可能是哪一种？"]
        XCTAssertTrue(workbenchTitle.waitForExistence(timeout: 3))
        XCTAssertTrue(preview.waitForExistence(timeout: 2))
        XCTAssertGreaterThanOrEqual(
            workbenchTitle.frame.minY,
            preview.frame.maxY,
            "观察面板必须从照片底边之后开始，不能覆盖取景照片"
        )
        XCTAssertLessThan(workbenchTitle.frame.maxY, app.windows.firstMatch.frame.maxY - 34)
    }

    func testOneDiscriminatingObservationCanConfirmPlantIdentity() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skip-onboarding",
            "-skip-loading",
            "-ui-test-plant-recognition"
        ]
        app.launch()

        let leafShape = app.buttons["卵形至椭圆形"]
        XCTAssertTrue(leafShape.waitForExistence(timeout: 3))
        leafShape.tap()

        XCTAssertTrue(app.staticTexts["可以确认它了"].waitForExistence(timeout: 2))
        XCTAssertTrue(
            app.buttons.matching(
                NSPredicate(format: "label CONTAINS %@", "确认是榆树")
            ).firstMatch.waitForExistence(timeout: 2)
        )
        XCTAssertFalse(app.staticTexts["观察挑战 · 叶缘"].exists)
    }

    func testQuestBriefingExplainsTheInquiryMethodBeforeDeparture() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skip-onboarding",
            "-skip-loading",
            "-ui-test-quest-briefing"
        ]
        app.launch()

        XCTAssertTrue(
            app.staticTexts["调查方法 · 身份推理"]
                .waitForExistence(timeout: 3)
        )
        XCTAssertTrue(app.staticTexts["校园园艺师 · 周老师"].exists)
        XCTAssertTrue(app.staticTexts["委托你担任「痕迹调查员」"].exists)
        for step in ["认宿主", "找痕迹", "做对照", "验解释"] {
            XCTAssertTrue(app.staticTexts[step].exists)
        }
        XCTAssertTrue(app.buttons["接受委托，前往现场"].exists)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Inquiry Template Briefing"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testEvidenceReviewHeaderStartsBelowTheStatusBar() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skip-onboarding",
            "-skip-loading",
            "-ui-test-evidence-review"
        ]
        app.launch()

        let title = app.staticTexts["证据比较"]
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        XCTAssertGreaterThan(title.frame.minY, 58)

        let pageTitle = app.staticTexts["核对叶片背面"]
        XCTAssertTrue(pageTitle.waitForExistence(timeout: 2))
        XCTAssertGreaterThan(pageTitle.frame.minY, title.frame.maxY + 12)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Evidence Review Layout"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testFreeObservationIsIndependentFromDemoTasks() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skip-onboarding",
            "-skip-loading",
            "-ui-test-free-observation"
        ]
        app.launch()

        XCTAssertTrue(app.staticTexts["自由发现"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["自主探索"].exists)
        XCTAssertTrue(
            app.buttons.matching(
                NSPredicate(format: "label CONTAINS %@", "拍一张现场照片")
            ).firstMatch.exists
        )
        let notesButton = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "只记下眼前所见")
        ).firstMatch
        XCTAssertTrue(notesButton.exists)
        XCTAssertFalse(app.staticTexts["演示素材"].exists)
        XCTAssertFalse(app.staticTexts["示例照片"].exists)
        XCTAssertTrue(app.buttons["free-discovery-photo-library"].exists)

        notesButton.tap()
        XCTAssertTrue(app.staticTexts["它可能是哪一种？"].waitForExistence(timeout: 2))

        let elmCandidate = app.buttons["plantCandidate-chinese-elm"]
        XCTAssertTrue(elmCandidate.waitForExistence(timeout: 2))
        elmCandidate.tap()

        let traitChoices = [
            "卵形至椭圆形",
            "单锯齿",
            "互生",
            "羽状脉，侧脉直达锯齿"
        ]
        for (index, choice) in traitChoices.enumerated() {
            let choiceButton = app.buttons.matching(
                NSPredicate(format: "label == %@", choice)
            ).firstMatch
            XCTAssertTrue(choiceButton.waitForExistence(timeout: 2))
            choiceButton.tap()

            if index < traitChoices.count - 1 {
                let nextButton = app.buttons.matching(
                    NSPredicate(format: "label CONTAINS %@", "收下印记")
                ).firstMatch
                XCTAssertTrue(nextButton.waitForExistence(timeout: 2))
                nextButton.tap()
            }
        }

        XCTAssertTrue(app.staticTexts["哪一个更吻合？"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["吻合最多"].exists)
        XCTAssertTrue(
            app.descendants(matching: .any)[
                "comparison-trait-leafShape-chinese-elm"
            ].exists
        )

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Free Plant Candidate Comparison"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        app.descendants(matching: .any)["candidate-comparison-chinese-elm"].swipeLeft()
        XCTAssertTrue(app.staticTexts["2 / 4"].waitForExistence(timeout: 2))

        let edgeStart = app.coordinate(
            withNormalizedOffset: CGVector(dx: 0.01, dy: 0.52)
        )
        let edgeEnd = app.coordinate(
            withNormalizedOffset: CGVector(dx: 0.66, dy: 0.52)
        )
        edgeStart.press(forDuration: 0.08, thenDragTo: edgeEnd)
        XCTAssertTrue(app.staticTexts["自由发现"].waitForExistence(timeout: 3))
    }

    func testSelectedPhotoKeepsRecognitionWorkbenchInsideViewport() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skip-onboarding",
            "-skip-loading",
            "-ui-test-free-observation-photo"
        ]
        app.launch()

        let title = app.staticTexts["它可能是哪一种？"]
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        XCTAssertTrue(title.isHittable)

        let candidate = app.buttons["plantCandidate-chinese-elm"]
        XCTAssertTrue(candidate.waitForExistence(timeout: 2))
        XCTAssertTrue(candidate.isHittable)
        XCTAssertGreaterThan(candidate.frame.width, 120)
        XCTAssertLessThan(candidate.frame.maxY, app.frame.maxY - 24)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Selected Photo Recognition Layout"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testSelectedPhotoStaysInsideObservationSummaryCard() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skip-onboarding",
            "-skip-loading",
            "-ui-test-free-observation-photo"
        ]
        app.launch()

        completeElmRecognition(in: app)
        tap("带着这个假设继续", in: app)

        let card = app.descendants(matching: .any)["observation-summary-card"]
        let thumbnail = app.descendants(matching: .any)["observation-summary-thumbnail"]
        XCTAssertTrue(card.waitForExistence(timeout: 3))
        XCTAssertTrue(thumbnail.waitForExistence(timeout: 2))
        assert(thumbnail.frame, isContainedIn: card.frame)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Observation Summary Thumbnail Bounds"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testSavedObservationPhotoStaysInsideRecordCard() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skip-onboarding",
            "-skip-loading",
            "-ui-test-observation-record-photo"
        ]
        app.launch()

        let card = app.descendants(matching: .any)["observation-record-card"]
        let thumbnail = app.descendants(matching: .any)["observation-record-thumbnail"]
        XCTAssertTrue(card.waitForExistence(timeout: 3))
        XCTAssertTrue(thumbnail.waitForExistence(timeout: 2))
        assert(thumbnail.frame, isContainedIn: card.frame)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Saved Observation Thumbnail Bounds"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testSeasonalObservationTimelineSwitchesRecordsAndShowsChanges() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skip-onboarding",
            "-skip-loading",
            "-ui-test-seasonal-observation-detail"
        ]
        app.launch()

        XCTAssertTrue(app.staticTexts["季节时间线"].waitForExistence(timeout: 3))
        let autumn = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "秋季")
        ).firstMatch
        XCTAssertTrue(autumn.waitForExistence(timeout: 2))
        autumn.tap()

        XCTAssertTrue(app.staticTexts["部分叶片开始变黄。"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["与上次相比"].exists)
        XCTAssertTrue(app.staticTexts["本次记录：叶色变化"].exists)
        XCTAssertTrue(app.staticTexts["本次记录：结果"].exists)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Seasonal Plant Observation Timeline"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testHomeSeparatesFreeDiscoveryFromClickableCommissionProgress() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-skip-onboarding",
            "-skip-loading",
            "-ui-test-fresh-progress"
        ]
        app.launch()

        let freeDiscovery = app.buttons["home-free-discovery"]
        XCTAssertTrue(freeDiscovery.waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["主题委托"].exists)

        let stepPicker = app.segmentedControls["journey-step-picker"]
        XCTAssertTrue(stepPicker.exists)
        stepPicker.coordinate(
            withNormalizedOffset: CGVector(dx: 0.70, dy: 0.50)
        ).tap()
        XCTAssertTrue(app.staticTexts["尚未解锁"].waitForExistence(timeout: 2))

        stepPicker.coordinate(
            withNormalizedOffset: CGVector(dx: 0.10, dy: 0.50)
        ).tap()
        XCTAssertTrue(app.staticTexts["继续 · 读委托"].waitForExistence(timeout: 2))

        freeDiscovery.tap()
        XCTAssertTrue(app.staticTexts["自由发现"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["free-discovery-photo-library"].exists)
    }

    func testCampusLibraryExposesOfflineReferenceCardsBeforeDiscovery() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-skip-onboarding", "-skip-loading"]
        app.launch()

        tap("图鉴", in: app)
        XCTAssertTrue(app.staticTexts["校园植物图鉴"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["本地植物知识库"].exists)

        let cherryCard = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "樱花")
        ).firstMatch
        scrollUntilHittable(cherryCard, in: app, attempts: 12)
        cherryCard.tap()

        XCTAssertTrue(app.staticTexts["樱花"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Cerasus serrulata"].exists)
        XCTAssertTrue(app.staticTexts["叶片"].exists)

        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Offline Campus Plant Card"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    private func tap(_ label: String, in app: XCUIApplication) {
        let element = app.buttons[label]
        scrollUntilHittable(element, in: app)
        element.tap()
    }

    private func completeElmRecognition(in app: XCUIApplication) {
        let elmCandidate = app.buttons["plantCandidate-chinese-elm"]
        XCTAssertTrue(elmCandidate.waitForExistence(timeout: 3))
        elmCandidate.tap()

        let traitChoices = [
            "卵形至椭圆形",
            "单锯齿",
            "互生",
            "羽状脉，侧脉直达锯齿"
        ]
        for (index, choice) in traitChoices.enumerated() {
            tap(choice, in: app)
            if index < traitChoices.count - 1 {
                tap("收下印记，观察下一项", in: app)
            }
        }
    }

    private func assert(
        _ inner: CGRect,
        isContainedIn outer: CGRect,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertGreaterThanOrEqual(inner.minX, outer.minX, file: file, line: line)
        XCTAssertGreaterThanOrEqual(inner.minY, outer.minY, file: file, line: line)
        XCTAssertLessThanOrEqual(inner.maxX, outer.maxX, file: file, line: line)
        XCTAssertLessThanOrEqual(inner.maxY, outer.maxY, file: file, line: line)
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

    private func scrollHorizontallyUntilHittable(
        _ element: XCUIElement,
        in app: XCUIApplication,
        attempts: Int = 4
    ) {
        var remainingAttempts = attempts
        while !element.isHittable && remainingAttempts > 0 {
            app.swipeLeft()
            remainingAttempts -= 1
        }
        XCTAssertTrue(element.waitForExistence(timeout: 2))
        XCTAssertTrue(element.isHittable)
    }
}
