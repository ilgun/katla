import XCTest

/// Temporary: how often each kind of swipe from the middle of an entry goes back.
final class ProbeTests: XCTestCase {
    @MainActor
    func testProbe() {
        for plain in [true, false] {
            let app = XCUIApplication()
            app.launchArguments = plain ? ["-sample", "-plain"] : ["-sample"]
            app.launch()
            XCTAssertTrue(app.descendants(matching: .any)
                .matching(identifier: "topic:formula 1").firstMatch.waitForExistence(timeout: 30))
            if !plain { app.windows.firstMatch.swipeUp() }
            for kind in ["swipeRight", "default", "slow", "no hold"] {
                var went = 0
                var tried = 0
                for _ in 1...5 {
                    let open = app.descendants(matching: .any)
                        .matching(identifier: "topic:pazar sabahı kahvaltısı").firstMatch
                    guard open.waitForExistence(timeout: 10) else { break }
                    open.tap()
                    let entry = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'bunu ilk'")).firstMatch
                    guard entry.waitForExistence(timeout: 10) else { break }
                    Thread.sleep(forTimeInterval: 1)
                    tried += 1
                    if kind == "swipeRight" {
                        entry.swipeRight()
                    } else {
                        let velocity: XCUIGestureVelocity = switch kind {
                        case "slow": .slow
                        case "fast": .fast
                        case "800pt/s": 800
                        default: .default
                        }
                        let from = entry.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                        from.press(forDuration: kind == "no hold" ? 0 : 0.05,
                                   thenDragTo: from.withOffset(CGVector(dx: kind.hasSuffix("130pt") ? 130 : 230, dy: 0)),
                                   withVelocity: velocity, thenHoldForDuration: 0)
                    }
                    if entry.waitForNonExistence(timeout: 4) {
                        went += 1
                    } else {
                        app.buttons["BackButton"].firstMatch.tap()
                        _ = entry.waitForNonExistence(timeout: 4)
                    }
                }
                print("back swipe PROBE plain=\(plain) \(kind): \(went)/\(tried)")
            }
            app.terminate()
        }
    }
}
