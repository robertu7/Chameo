import UIKit
import XCTest

final class ChameoUITests: XCTestCase {
    private let trialArguments = ["-hasCompletedPermissionOnboarding", "YES", "-language", "english", "-AppleLanguages", "(en)"]

    func testCameraAndLibraryAreReachableBeforeGrantingAccess() throws {
        let app = XCUIApplication()
        app.launchArguments = trialArguments + ["-showFaceGuide", "YES"]
        app.resetAuthorizationStatus(for: .camera)
        app.resetAuthorizationStatus(for: .photos)
        app.launch()
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Settings"].exists)
        app.tabBars.buttons["Library"].tap()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Capture")).firstMatch.tap()
        XCTAssertTrue(app.switches["Auto Capture"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.switches["Show Detected Face"].exists)
        app.navigationBars["Capture"].buttons.element(boundBy: 0).tap()
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Your Chameo album"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Camera"].tap()
        XCTAssertTrue(app.staticTexts["Camera access"].waitForExistence(timeout: 5))
    }

    private func setCameraFixture(on app: XCUIApplication) throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 48, height: 64)).image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 48, height: 64))
        }
        app.launchEnvironment["CHAMEO_TEST_JPEG"] = try XCTUnwrap(image.jpegData(compressionQuality: 0.8)).base64EncodedString()
    }

    func testPendingTodayOpensCameraFromLibrary() throws {
        let app = XCUIApplication()
        app.launchArguments = trialArguments + ["-albumName", "Empty calendar test"]
        try setCameraFixture(on: app)
        app.resetAuthorizationStatus(for: .photos)
        app.launch()
        app.tabBars.buttons["Library"].tap()
        app.buttons["Continue"].tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = system.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Full Access")).firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 15))
        allow.tap()
        let takePhoto = app.buttons["Take Chameo"]
        XCTAssertTrue(takePhoto.waitForExistence(timeout: 10))
        XCTAssertTrue(app.tabBars.buttons["Library"].isSelected)
        takePhoto.tap()
        XCTAssertTrue(app.tabBars.buttons["Camera"].isSelected)
        XCTAssertTrue(app.buttons["Switch camera"].waitForExistence(timeout: 5))
    }

    func testReviewActionsFitAtAccessibilityTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = trialArguments + ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        try setCameraFixture(on: app)
        app.launch()
        app.buttons["Take Chameo"].tap()
        let retake = app.buttons["Retake"]
        let save = app.buttons["SaveReviewedPhoto"]
        XCTAssertTrue(retake.waitForExistence(timeout: 8))
        XCTAssertTrue(retake.isHittable && save.isHittable)
        let separation = max(save.frame.minY - retake.frame.maxY, save.frame.minX - retake.frame.maxX)
        XCTAssertGreaterThanOrEqual(separation, 10)
        XCTAssertTrue(app.frame.contains(retake.frame) && app.frame.contains(save.frame))
    }

    func testRetakeThenSaveIntoLibrary() throws {
        let app = XCUIApplication()
        app.launchArguments = trialArguments
        try setCameraFixture(on: app)
        app.resetAuthorizationStatus(for: .photos)
        app.launch()
        let shutter = app.buttons["Take Chameo"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 8))
        let switchCamera = app.navigationBars.buttons["Switch camera"]
        XCTAssertTrue(switchCamera.isHittable)
        let switchFrame = switchCamera.frame
        shutter.tap()
        app.buttons["Retake"].tap()
        shutter.tap()
        app.buttons["SaveReviewedPhoto"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Full Access")).firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 20))
        allow.tap()
        let thumbnail = app.buttons.matching(identifier: "DayPhoto").firstMatch
        guard thumbnail.waitForExistence(timeout: 45) else {
            XCTFail("Expected the committed photo in Library. " + app.debugDescription)
            return
        }
        let timelapse = app.navigationBars.buttons["Timelapse"]
        let settings = app.navigationBars.buttons["Settings"]
        XCTAssertEqual(settings.frame.midX, switchFrame.midX, accuracy: 1)
        XCTAssertEqual(settings.frame.midY, switchFrame.midY, accuracy: 1)
        for control in [timelapse, settings] {
            XCTAssertEqual(control.frame.width, switchFrame.width, accuracy: 1)
            XCTAssertEqual(control.frame.height, switchFrame.height, accuracy: 1)
        }
        XCTAssertLessThan(timelapse.frame.maxX + 44, settings.frame.minX)
        timelapse.tap()
        XCTAssertTrue(app.buttons["Export Timelapse"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let previous = app.buttons["Previous month"]
        let today = app.buttons["Today"]
        let next = app.buttons["Next month"]
        XCTAssertGreaterThanOrEqual(previous.frame.minX - today.frame.maxX, 10)
        XCTAssertGreaterThanOrEqual(next.frame.minX - previous.frame.maxX, 10)
        XCTAssertFalse(next.isEnabled)
        previous.tap()
        let pastMonth = try XCTUnwrap(Calendar.current.date(byAdding: .month, value: -1, to: Date()))
        let firstDay = try XCTUnwrap(Calendar.current.dateInterval(of: .month, for: pastMonth)?.start)
        let heading = app.staticTexts["SelectedDayHeading"]
        let expectedMonth = firstDay.formatted(.dateTime.month(.wide).locale(Locale(identifier: "en")))
        XCTAssertTrue(heading.label.contains(expectedMonth))
        XCTAssertTrue(heading.label.components(separatedBy: CharacterSet.decimalDigits.inverted).contains("1"))
        XCTAssertTrue(next.isEnabled)
        today.tap()
        thumbnail.tap()
        app.buttons["Done"].tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(shutter.waitForExistence(timeout: 8))
        app.tabBars.buttons["Library"].tap()
        XCTAssertTrue(thumbnail.waitForExistence(timeout: 8))
    }
}

extension ChameoUITests {
    @MainActor
    func testSettingsPhotoDetailAndTimelapse() throws {
        let app = XCUIApplication()
        let source = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "onboarding-portrait", withExtension: "png"))
        let portrait = try XCTUnwrap(UIImage(contentsOfFile: source.path))
        let size = CGSize(width: 360, height: 360 * portrait.size.height / portrait.size.width)
        let image = UIGraphicsImageRenderer(size: size, format: {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return format
        }()).image { _ in portrait.draw(in: CGRect(origin: .zero, size: size)) }
        app.launchEnvironment["CHAMEO_TEST_JPEG"] = try XCTUnwrap(image.jpegData(compressionQuality: 0.75)).base64EncodedString()
        app.launchArguments = trialArguments + ["-albumName", "Chameo Journal"]
        app.launch()
        app.tabBars.buttons["Camera"].tap()
        XCTAssertTrue(app.buttons["Take Chameo"].waitForExistence(timeout: 8))
        captureScreen("Fullscreen Camera", app)
        app.buttons["Take Chameo"].tap()
        app.buttons["SaveReviewedPhoto"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let fullAccess = springboard.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Full Access")).firstMatch
        if fullAccess.waitForExistence(timeout: 3) { fullAccess.tap() }
        let thumbnail = app.buttons.matching(identifier: "DayPhoto").firstMatch
        XCTAssertTrue(thumbnail.waitForExistence(timeout: 25))
        thumbnail.tap()
        XCTAssertTrue(app.buttons["Photo Actions"].waitForExistence(timeout: 8))
        captureScreen("Photo Detail", app)
        app.buttons["Done"].tap()
        app.buttons["Settings"].tap()
        let nav = app.navigationBars
        XCTAssertTrue(nav["Settings"].waitForExistence(timeout: 5))
        captureScreen("Settings", app)
        app.buttons["Welcome to Chameo"].tap()
        var firstTitleY: CGFloat?
        for page in ["Capture with confidence", "See your story grow", "Camera and Photos"] {
            XCTAssertTrue(app.staticTexts[page].waitForExistence(timeout: 5))
            let titleY = app.staticTexts[page].frame.minY
            if page == "Capture with confidence" { firstTitleY = titleY }
            if page == "See your story grow" { XCTAssertEqual(titleY, try XCTUnwrap(firstTitleY), accuracy: 1) }
            XCTAssertFalse(app.scrollViews.allElementsBoundByIndex.contains { $0.isHittable })
            captureScreen(page, app)
            app.buttons[page == "Camera and Photos" ? "Continue" : "Next"].tap()
        }
        for page in ["General", "Capture", "Photos", "Reminders"] {
            let link = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", page)).firstMatch
            link.tap()
            XCTAssertTrue(nav[page].waitForExistence(timeout: 5))
            if page == "Reminders" {
                let toggle = app.switches["Enable Reminders"]
                if toggle.value as? String != "1" {
                    toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
                }
                XCTAssertTrue(app.datePickers.firstMatch.waitForExistence(timeout: 4))
                nav.buttons["Save"].tap()
                let allow = springboard.buttons["Allow"]
                if allow.waitForExistence(timeout: 4) { allow.tap() }
                XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", "Next reminder")).firstMatch.waitForExistence(timeout: 12))
            }
            captureScreen(page, app)
            nav.buttons.element(boundBy: 0).tap()
        }
        app.buttons["Done"].tap()
        app.tabBars.buttons["Library"].tap()
        app.buttons["Timelapse"].tap()
        XCTAssertTrue(app.buttons["Export Timelapse"].waitForExistence(timeout: 8))
        captureScreen("Timelapse", app)
        app.buttons["Export Timelapse"].tap()
        XCTAssertTrue(app.buttons["Save Video to Photos"].waitForExistence(timeout: 30), app.debugDescription)
        captureScreen("Video", app)
    }

    @MainActor
    func testAppearanceChangesAndPersistsAcrossLaunch() {
        let app = XCUIApplication()
        app.launchArguments = trialArguments
        app.launch()

        func openGeneral() {
            app.tabBars.buttons["Library"].tap()
            app.buttons["Settings"].firstMatch.tap()
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "General")).firstMatch.tap()
        }

        func choose(_ name: String) {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Appearance,")).firstMatch.tap()
            app.buttons[name].tap()
            XCTAssertTrue(app.buttons["Appearance, \(name)"].waitForExistence(timeout: 4))
        }

        openGeneral()
        choose("Dark")
        captureScreen("General Dark", app)
        app.terminate()
        app.launch()
        openGeneral()
        XCTAssertTrue(app.buttons["Appearance, Dark"].waitForExistence(timeout: 4))
        choose("Light")
        captureScreen("General Light", app)
        choose("Follow System")
    }

    @MainActor
    private func captureScreen(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
