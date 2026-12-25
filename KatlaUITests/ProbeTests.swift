import XCTest

/// Temporary: which set-up lets a swipe from the middle go back?
final class ProbeTests: XCTestCase {
    private enum Start { case middle, edge, swipeRight, slow, blank }

    @MainActor
    private func probe(_ name: String, _ arguments: [String], _ start: Start = .middle) {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        let isBare = arguments.first?.hasPrefix("-probe-") ?? false
        let open = isBare
            ? app.staticTexts["open"].firstMatch
            : app.descendants(matching: .any).matching(identifier: "topic:pazar sabahı kahvaltısı").firstMatch
        let target = isBare
            ? app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'probe metni'")).firstMatch
            : app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'bunu ilk'")).firstMatch
        if !isBare {
            let window = app.windows.firstMatch
            XCTAssertTrue(app.descendants(matching: .any)
                .matching(identifier: "topic:formula 1").firstMatch.waitForExistence(timeout: 30))
            window.swipeUp()
        }
        guard open.waitForExistence(timeout: 20) else { return print("back swipe PROBE \(name): no row") }
        open.tap()
        guard target.waitForExistence(timeout: 10) else { return print("back swipe PROBE \(name): no page") }
        Thread.sleep(forTimeInterval: 1)
        let window = app.windows.firstMatch
        let from: XCUICoordinate = switch start {
        case .edge: window.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 2, dy: 0))
        case .blank: window.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.02))
        default: window.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.4))
        }
        switch start {
        case .swipeRight:
            target.swipeRight()
        case .slow:
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 300, dy: 0)),
                       withVelocity: .slow, thenHoldForDuration: 0.1)
        default:
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 230, dy: 0)),
                       withVelocity: .fast, thenHoldForDuration: 0)
        }
        print("back swipe PROBE \(name): went back = \(target.waitForNonExistence(timeout: 5))")
    }

    @MainActor
    func testProbe() {
        probe("plain stack", ["-probe-plain"])
        probe("plain stack, selectable", ["-probe-plain-select"])
        probe("bare split", ["-probe-split"])
        probe("bare split, selectable", ["-probe-split-select"])
        probe("bare split with stack", ["-probe-splitstack"])
        probe("bare split, edge", ["-probe-split"], .edge)
        probe("app", ["-sample"])
        probe("app, swipeRight", ["-sample"], .swipeRight)
        probe("app, slow", ["-sample"], .slow)
        probe("app, edge", ["-sample"], .edge)
        probe("app, blank top", ["-sample"], .blank)
        probe("app, no selection", ["-sample", "-noselect"])
        probe("app, no detail stack", ["-sample", "-nostack"])
        probe("app, neither", ["-sample", "-nostack", "-noselect"])
    }
}
