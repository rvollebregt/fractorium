import XCTest

final class FractoriumUITests: XCTestCase {
    private var app: XCUIApplication!
    private let renderOutput = FileManager.default.temporaryDirectory.appending(path: "FractoriumUITest-render.png")

    private static let examples = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Apple/Tests/Fixtures/b33rheart_examples.flame")

    override func setUpWithError() throws {
        continueAfterFailure = false
        try? FileManager.default.removeItem(at: renderOutput)
        app = XCUIApplication()
        app.launchArguments = [
            "-FractoriumOpenFile", Self.examples.path,
            "-FractoriumRenderOutput", renderOutput.path,
            "-ApplePersistenceIgnoreState", "YES",
            "-NSShowAppCentricOpenPanelInsteadOfUntitledFile", "NO"
        ]
        app.launch()
        XCTAssertTrue(window.waitForExistence(timeout: 20))
    }

    override func tearDownWithError() throws {
        attachScreenshot(name)
        app.terminate()
    }

    private var window: XCUIElement { app.windows["b33rheart_examples.flame"].firstMatch.exists ? app.windows["b33rheart_examples.flame"].firstMatch : app.windows.firstMatch }

    private func attachScreenshot(_ label: String) {
        let attachment = XCTAttachment(screenshot: window.screenshot())
        attachment.name = label
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func waitForRenderDone(timeout: TimeInterval = 30) {
        let status = app.descendants(matching: .any)["renderStatus"]
        let done = NSPredicate(format: "value BEGINSWITH 'Done'")
        expectation(for: done, evaluatedWith: status)
        waitForExpectations(timeout: timeout)
    }

    private func selectFlame(_ name: String) {
        app.outlines["library"].staticTexts[name].firstMatch.click()
    }

    private func openTab(_ name: String) {
        window.radioButtons[name].firstMatch.click()
    }

    private func menu(_ menu: String, _ item: String) {
        app.menuBars.menuBarItems[menu].click()
        app.menuBars.menuItems[item].firstMatch.click()
    }

    private func setValue(_ identifier: String, to text: String) {
        let field = window.textFields[identifier].firstMatch
        field.click()
        field.typeKey("a", modifierFlags: .command)
        field.typeText(text + "\r")
    }

    func testLibraryListsFlamesAndPreviewRenders() {
        XCTAssertEqual(app.outlines["library"].outlineRows.count, 14)
        waitForRenderDone()
        selectFlame("Ethereal passage by b33rheart")
        XCTAssertTrue(window.staticTexts["Ethereal passage by b33rheart"].waitForExistence(timeout: 5))
        waitForRenderDone()
    }

    func testFlameSliderEditIsUndoable() {
        waitForRenderDone()
        setValue("value-Gamma", to: "3.5")
        XCTAssertEqual(window.textFields["value-Gamma"].value as? String, "3.50")
        menu("Edit", "Undo Gamma")
        XCTAssertNotEqual(window.textFields["value-Gamma"].value as? String, "3.50")
    }

    func testTransformChipsSwitchTransform() {
        selectFlame("Ethereal passage by b33rheart")
        openTab("Transforms")
        window.buttons["Transform 2"].click()
        XCTAssertTrue(window.staticTexts["Transform 2"].waitForExistence(timeout: 3))
        window.buttons["Final transform"].click()
        XCTAssertTrue(window.staticTexts["Final transform"].waitForExistence(timeout: 3))
    }

    func testAddVariationFromCatalog() {
        selectFlame("Ethereal passage by b33rheart")
        openTab("Transforms")
        let search = window.textFields["Add variation…"].firstMatch
        search.click()
        search.typeText("spherical")
        let entry = app.buttons["catalog-spherical"].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        entry.click()
        XCTAssertTrue(window.staticTexts["spherical"].waitForExistence(timeout: 5))
        menu("Edit", "Undo Add spherical")
        XCTAssertFalse(window.staticTexts["spherical"].waitForExistence(timeout: 2))
    }

    func testChoosingPaletteRecolorsFlame() {
        openTab("Palette")
        let swatches = window.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'swatch-'"))
        XCTAssertTrue(swatches.firstMatch.waitForExistence(timeout: 5))
        let swatch = swatches.element(boundBy: 3)
        let name = swatch.identifier.replacingOccurrences(of: "swatch-", with: "")
        swatch.click()
        let current = window.descendants(matching: .any)["currentPalette"]
        XCTAssertEqual(current.value as? String, name)
        menu("Edit", "Undo Choose Palette")
        XCTAssertNotEqual(current.value as? String, name)
    }

    func testGradientEditorApplies() {
        openTab("Palette")
        window.buttons["Edit Gradient…"].click()
        let sheet = window.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        sheet.buttons["Reverse"].click()
        attachScreenshot("Gradient editor")
        sheet.buttons["Apply"].click()
        XCTAssertFalse(sheet.waitForExistence(timeout: 2))
        app.menuBars.menuBarItems["Edit"].click()
        XCTAssertTrue(app.menuBars.menuItems["Undo Edit Gradient"].exists)
        app.typeKey(.escape, modifierFlags: [])
    }

    func testCanvasZoomControls() {
        waitForRenderDone()
        XCTAssertTrue(window.buttons["100%"].exists)
        window.buttons["Zoom in"].click()
        XCTAssertTrue(window.buttons["125%"].waitForExistence(timeout: 3))
        window.buttons["125%"].click()
        XCTAssertTrue(window.buttons["100%"].waitForExistence(timeout: 3))
    }

    func testGuideHandleDragMovesTransform() {
        waitForRenderDone()
        let handle = window.descendants(matching: .any)["Transform O point"].firstMatch
        XCTAssertTrue(handle.exists)
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 60, dy: 40)))
        app.menuBars.menuBarItems["Edit"].click()
        XCTAssertTrue(app.menuBars.menuItems["Undo Move Transform"].exists)
        app.typeKey(.escape, modifierFlags: [])
    }

    func testNewRandomFlameAddsToLibrary() {
        menu("File", "New Random Flame")
        XCTAssertEqual(app.outlines["library"].outlineRows.count, 15)
        menu("Edit", "Undo New Random Flame")
        XCTAssertEqual(app.outlines["library"].outlineRows.count, 14)
    }

    func testFlameMenuCommands() {
        menu("Flame", "Flatten")
        app.menuBars.menuBarItems["Edit"].click()
        XCTAssertTrue(app.menuBars.menuItems["Undo Flatten"].exists)
        app.typeKey(.escape, modifierFlags: [])
        app.menuBars.menuBarItems["Flame"].click()
        app.menuBars.menuItems["Generate Rotation Sequence"].hover()
        app.menuBars.menuItems["12 Frames"].click()
        XCTAssertEqual(app.outlines["library"].outlineRows.count, 26)
    }

    func testFlameInfoSheet() {
        selectFlame("Ethereal passage by b33rheart")
        app.typeKey("i", modifierFlags: .command)
        let sheet = window.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        XCTAssertTrue(sheet.staticTexts["3 transforms + final"].exists)
        sheet.buttons["Done"].click()
    }

    func testPanelsHideAndShow() {
        XCTAssertTrue(app.outlines["library"].exists)
        app.typeKey("s", modifierFlags: [.command, .control])
        XCTAssertFalse(app.outlines["library"].waitForExistence(timeout: 2))
        app.typeKey("s", modifierFlags: [.command, .control])
        XCTAssertTrue(app.outlines["library"].waitForExistence(timeout: 3))
        app.typeKey("i", modifierFlags: [.command, .option])
        XCTAssertFalse(window.radioButtons["Transforms"].waitForExistence(timeout: 2))
    }

    func testFinalRenderWritesImage() {
        selectFlame("julian+spherical+foci by b33rheart")
        app.typeKey("r", modifierFlags: .command)
        let sheet = window.sheets.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 5))
        let width = sheet.textFields["Width"].firstMatch
        width.click()
        width.typeKey("a", modifierFlags: .command)
        width.typeText("640\r")
        let quality = sheet.textFields["Quality"].firstMatch
        quality.click()
        quality.typeKey("a", modifierFlags: .command)
        quality.typeText("100\r")
        attachScreenshot("Final render sheet")
        sheet.buttons["Render…"].click()
        XCTAssertTrue(sheet.buttons["Show in Finder"].waitForExistence(timeout: 60))
        XCTAssertTrue(FileManager.default.fileExists(atPath: renderOutput.path))
        sheet.buttons["Done"].click()
    }

    func testSettingsWindowOpens() {
        app.typeKey(",", modifierFlags: .command)
        XCTAssertTrue(app.windows.staticTexts["Preview renderer"].waitForExistence(timeout: 5) || app.windows.popUpButtons.firstMatch.waitForExistence(timeout: 5))
    }
}
