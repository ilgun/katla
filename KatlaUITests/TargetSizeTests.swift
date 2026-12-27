import XCTest

/// Everything that can be tapped is at least 44 x 44 pt, and no two such areas overlap: a walk through
/// the screens, on the closed phone and, by `ci/run.sh folds`, on the open one.
///
/// Measured are the frames of buttons and list rows. Not counted, because the system draws them and
/// sizes them: navigation bars, tool and tab bars, menus, alerts, the segmented control, the slider
/// with its thumb, switches, the parts of a text field, the keyboard, a sheet's grabber and the
/// handles that reorder a list. Not counted either: links inside running text, whose lines are
/// 28 pt high.
///
/// Measured here and not by `performAccessibilityAudit`: on this SDK its hit region rule also
/// reports the favourites, which cannot be tapped.
final class TargetSizeTests: XCTestCase {
    private let topic = "katlanan telefonla kitap okumak"
    private let arguments = ["-sample", "-still", "-saved", "-blocked", "-pinned", "-slow-save"]
    private var app: XCUIApplication!
    private var problems: [String] = []
    private var folder = ""

    @MainActor
    func testClosed() {
        start()
        waitUntilClosed(app)
        walk()
    }

    @MainActor
    func testOpen() throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can fold the phone")
        }
        self.folder = folder
        start()
        waitUntilClosed(app)
        ask("open")
        walk()
        ask("close")
    }

    @MainActor
    private func start() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
    }

    /// One start of the app for every screen but the failed list.
    @MainActor
    private func walk() {
        let isOpen = app.windows.firstMatch.frame.width >= 600
        wait(for: element("topic:formula 1"))
        if !isOpen { check("list", ["topic:formula 1"]) }
        element("topic:\(topic)").tap()
        wait(for: app.buttons["Entry menüsü"].firstMatch)
        check(isOpen ? "list and topic" : "topic",
              ["Tüm entry'leri göster", "ornek yazar", "Entry menüsü", "İlk sayfa", "Son sayfa"]
                  + (isOpen ? ["topic:formula 1", "Listeler", "Ara"] : []))

        tap(app.buttons["Sayfaya git"])
        wait(for: app.buttons["Kapat"])
        check("page sheet", ["1", "2"])
        app.buttons["Kapat"].tap()

        tap(app.buttons["Entry menüsü"].firstMatch)
        tap(app.buttons["Şikâyet et"])
        wait(for: app.buttons["Gönder"])
        check("report sheet", ["Spam", "Gönder"])
        app.buttons["Spam"].tap()
        app.buttons["Gönder"].tap()
        wait(for: app.buttons["Tamam"])
        check("report not sent", ["Tamam"])
        app.buttons["Tamam"].tap()

        tap(app.buttons["ornek yazar"].firstMatch)
        wait(for: app.buttons["Engelle"])
        check("author", ["Engelle"])
        back(inTheList: false)
        // Once, open, the swipe did not take; going back is BackSwipeTests' matter, not this one's.
        if app.buttons["Engelle"].waitForNonExistence(timeout: 5) == false {
            print("TARGETS the swipe back from the author page was made a second time")
            back(inTheList: false)
        }

        menu("Çevrimdışı kaydet")
        wait(for: app.buttons["İptal"])
        check("saving", ["İptal"])
        app.buttons["İptal"].tap()

        menu("Kaydedilenler")
        wait(for: app.buttons["saved:komşudan gelen piyano sesi"])
        check("saved", ["saved:komşudan gelen piyano sesi"])
        back(inTheList: true)

        menu("Ayarlar")
        wait(for: app.buttons["Engellenen yazarlar"])
        check("settings", ["New York", "Engellenen yazarlar"])
        app.buttons["Engellenen yazarlar"].tap()
        wait(for: app.buttons["capslock acik engelini kaldır"])
        check("blocked authors", ["capslock acik engelini kaldır"])
        back(inTheList: true)
        back(inTheList: true)
        // Closed, the topic is still over the list.
        if !isOpen { back(inTheList: true) }

        tap(app.buttons["Ara"].firstMatch)
        let field = app.textFields.firstMatch
        wait(for: field)
        field.tap()
        // The return puts the keyboard away, whose own keys are not the app's.
        field.typeText("kitap\n")
        wait(for: app.buttons["author:kitap kurdu"])
        check("search", ["found:\(topic)", "author:kitap kurdu", "Aramayı temizle"])
        app.buttons["Aramayı temizle"].tap()
        if isOpen { tap(app.buttons["Aramayı kapat"]) } else { back(inTheList: true) }

        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Listeler")).firstMatch)
        tap(app.buttons["Tüm kanallar"])
        wait(for: app.buttons["Sırala"])
        check("all channels", ["channel:#spor", "pin:#spor", "Sırala"])
        app.buttons["Sırala"].tap()
        wait(for: app.buttons["Bitti"])
        check("Sırala", ["Bitti"])
        app.buttons["Bitti"].tap()
        tap(element("channel:#teknoloji"))
        wait(for: element("topic:klavyenin arasına giren kırıntı"))
        check("channel's list", ["topic:klavyenin arasına giren kırıntı"])

        app.terminate()
        app.launchArguments = ["-sample", "-state", "list-failed"]
        app.launch()
        wait(for: app.buttons["Tekrar dene"])
        check("failed list", ["Tekrar dene"])

        XCTAssertTrue(problems.isEmpty, "\n" + problems.joined(separator: "\n"))
    }

    private struct Target {
        let name: String
        let frame: CGRect
        /// The places in the tree of those it lies in, and its own.
        let line: [Int]
    }

    /// Everything that can be tapped on the screen, from one look at it. `expected` are names that
    /// must be among them, so that a screen is never passed by measuring nothing.
    @MainActor
    private func check(_ screen: String, _ expected: [String]) {
        // Sheets and screens slide in.
        Thread.sleep(forTimeInterval: 0.7)
        guard let root = try? app.snapshot() else { return XCTFail("No look at \(screen)") }
        var targets: [Target] = []
        var names: Set<String> = []
        var count = 0
        func look(_ node: any XCUIElementSnapshot, _ line: [Int]) {
            count += 1
            let line = line + [count]
            switch node.elementType {
            case .navigationBar, .toolbar, .tabBar, .menu, .alert, .segmentedControl, .slider, .switch,
                 .textField, .keyboard, .statusBar, .link:
                // By name only: an expected button may be in a bar.
                return
            // The system's own, which have no type of their own: the sheet's grabber and the handles.
            case .button where node.label == "Sayfa Yakalayıcı" || node.label.hasPrefix("Yeniden sırala"):
                return
            case .button, .cell:
                let name = name(of: node)
                if !node.frame.isEmpty {
                    targets.append(Target(name: name, frame: node.frame, line: line))
                    collect(node, into: &names)
                }
            default: break
            }
            node.children.forEach { look($0, line) }
        }
        look(root, [])
        print("TARGETS \(screen): \(targets.count)")
        for target in targets {
            print("TARGET \(screen) | \(target.name) | \(target.frame)")
            if target.frame.width < 43.5 || target.frame.height < 43.5 {
                problems.append("\(screen): \(target.name) is \(target.frame.width) x \(target.frame.height)")
            }
        }
        for (index, first) in targets.enumerated() {
            for second in targets.dropFirst(index + 1)
            where !first.line.starts(with: second.line) && !second.line.starts(with: first.line) {
                let common = first.frame.intersection(second.frame)
                if common.width > 0.5, common.height > 0.5 {
                    problems.append("\(screen): \(first.name) and \(second.name) overlap by \(common.width) x \(common.height)")
                }
            }
        }
        for name in expected where !names.contains(name) {
            problems.append("\(screen): \(name) was not measured")
        }
    }

    /// The identifier or label of an element, or of the first thing in it that has one.
    private func name(of node: any XCUIElementSnapshot) -> String {
        if !node.identifier.isEmpty { return node.identifier }
        if !node.label.isEmpty { return node.label }
        return node.children.lazy.map { self.name(of: $0) }.first { !$0.isEmpty } ?? ""
    }

    private func collect(_ node: any XCUIElementSnapshot, into names: inout Set<String>) {
        names.insert(node.identifier)
        names.insert(node.label)
        for child in node.children { collect(child, into: &names) }
    }

    @MainActor
    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func wait(for element: XCUIElement) {
        // Asked once first: waiting costs a second even when there is nothing to wait for.
        XCTAssertTrue(element.exists || element.waitForExistence(timeout: 30), "Waited for \(element)")
    }

    @MainActor
    private func tap(_ element: XCUIElement) {
        wait(for: element)
        element.tap()
    }

    @MainActor
    private func menu(_ item: String) {
        tap(app.buttons["Daha Fazla"].firstMatch)
        tap(app.buttons[item])
    }

    /// A swipe to the right, which goes back. Open, each column goes back by itself.
    @MainActor
    private func back(inTheList: Bool) {
        let window = app.windows.firstMatch
        let isOpen = window.frame.width >= 600
        let x = !isOpen ? 0.2 : inTheList ? 0.04 : 0.45
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5))
        // Not resting first: the system never goes back from a finger that does.
        from.press(forDuration: 0, thenDragTo: from.withOffset(CGVector(dx: isOpen ? 230 : 270, dy: 0)),
                   withVelocity: .default, thenHoldForDuration: 0)
        Thread.sleep(forTimeInterval: 1)
    }

    /// Asks `ci/run.sh folds` for a pose, waits for its answer and for the window to have it.
    @MainActor
    private func ask(_ pose: String) {
        let file = "targets-\(UUID().uuidString)"
        let window = app.windows.firstMatch
        let width = window.frame.width
        FileManager.default.createFile(atPath: "\(folder)/ask-\(file)", contents: Data(pose.utf8))
        let done = "\(folder)/done-\(file)"
        let end = Date(timeIntervalSinceNow: 400)
        while !FileManager.default.fileExists(atPath: done), Date() < end { Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertEqual(try? String(contentsOfFile: done, encoding: .utf8), "ok\n", "The phone did not \(pose)")
        let changed = Date(timeIntervalSinceNow: 15)
        while window.frame.width == width, Date() < changed { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertNotEqual(window.frame.width, width, "No new width")
    }
}
