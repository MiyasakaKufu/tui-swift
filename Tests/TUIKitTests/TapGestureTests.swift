import XCTest
@testable import TUIKit

/// `View.onTapGesture(perform:)` のクロージャが呼び出された順に、名前を記録するもの。
@MainActor
private final class TapLog {
    /// 呼び出されたクロージャの名前。呼び出された順に並ぶ。
    private(set) var entries: [String] = []

    /// `View.onTapGesture(perform:)` に渡すクロージャを返す。
    ///
    /// - Parameters:
    ///   - name: 記録に付ける名前。
    /// - Returns: 呼び出されたら `name` を記録するクロージャ。
    func record(_ name: String) -> @MainActor () -> Void {
        { [unowned self] in entries.append(name) }
    }
}

/// クリックされた回数を表示する `View`。
private struct TapCounter: View {
    @State private var count = 0

    var body: some View {
        Text("\(count)").onTapGesture { count += 1 }
    }
}

@MainActor
final class TapGestureTests: XCTestCase {
    private let log = TapLog()

    /// `point` を左ボタンで押して離す。
    ///
    /// - Parameters:
    ///   - harness: 押す `FocusHarness`。
    ///   - point: 押して離す位置。
    private func tap<V: View>(_ harness: FocusHarness<V>, at point: Point) {
        harness.click(at: point)
        harness.click(at: point, action: .release)
    }

    // MARK: - 呼び出すとき

    func testPressAndReleaseOnViewCallsActionOnce() async {
        let harness = FocusHarness(size: Size(width: 4, height: 2)) {
            VStack(spacing: 0) {
                Text("a").onTapGesture(perform: self.log.record("a"))
                Text("b")
            }
        }

        XCTAssertTrue(harness.click(at: Point(x: 0, y: 0)))
        XCTAssertEqual(log.entries, [])
        XCTAssertTrue(harness.click(at: Point(x: 0, y: 0), action: .release))
        XCTAssertEqual(log.entries, ["a"])

        XCTAssertFalse(harness.click(at: Point(x: 0, y: 1)))
        XCTAssertFalse(harness.click(at: Point(x: 0, y: 1), action: .release))
        XCTAssertEqual(log.entries, ["a"])
    }

    func testAssignmentInActionIsDrawn() async {
        let harness = FocusHarness(size: Size(width: 2, height: 1)) { TapCounter() }

        tap(harness, at: Point(x: 0, y: 0))
        tap(harness, at: Point(x: 0, y: 0))

        XCTAssertEqual(harness.line(0), "2 ")
    }

    func testReleasingOnAnotherViewDoesNotCallEither() async {
        let harness = FocusHarness(size: Size(width: 4, height: 2)) {
            VStack(spacing: 0) {
                Text("a").onTapGesture(perform: self.log.record("a"))
                Text("b").onTapGesture(perform: self.log.record("b"))
            }
        }

        harness.click(at: Point(x: 0, y: 0))
        harness.click(at: Point(x: 0, y: 1), action: .release)

        XCTAssertEqual(log.entries, [])
    }

    func testReleaseWithoutPressDoesNotCallAction() async {
        let harness = FocusHarness(size: Size(width: 4, height: 1)) {
            Text("a").onTapGesture(perform: self.log.record("a"))
        }

        XCTAssertFalse(harness.click(at: Point(x: 0, y: 0), action: .release))

        XCTAssertEqual(log.entries, [])
    }

    func testOtherButtonsDoNotCallAction() async {
        let harness = FocusHarness(size: Size(width: 4, height: 1)) {
            Text("a").onTapGesture(perform: self.log.record("a"))
        }

        for button in [MouseButton.right, .middle] {
            _ = harness.context.deliver(MouseEvent(position: Point(x: 0, y: 0), button: button, action: .press))
            _ = harness.context.deliver(MouseEvent(position: Point(x: 0, y: 0), button: button, action: .release))
        }

        XCTAssertEqual(log.entries, [])
    }

    // MARK: - 入れ子と重なり

    func testOnlyInnermostIsCalled() async {
        let harness = FocusHarness(size: Size(width: 4, height: 2)) {
            VStack(spacing: 0) {
                Text("a").onTapGesture(perform: self.log.record("inner"))
                Text("b")
            }
            .onTapGesture(perform: self.log.record("outer"))
        }

        tap(harness, at: Point(x: 0, y: 0))
        tap(harness, at: Point(x: 0, y: 1))

        XCTAssertEqual(log.entries, ["inner", "outer"])
    }

    func testViewCoveredByOverlayIsNotCalled() async {
        let harness = FocusHarness(size: Size(width: 4, height: 1)) {
            Text("aaaa")
                .onTapGesture(perform: self.log.record("below"))
                .overlay(
                    Text("x").onTapGesture(perform: self.log.record("above")),
                    horizontal: .leading,
                    vertical: .top
                )
        }

        tap(harness, at: Point(x: 0, y: 0))
        tap(harness, at: Point(x: 2, y: 0))

        XCTAssertEqual(log.entries, ["above", "below"])
    }

    func testCellsNotWrittenAreNotTapped() async {
        let harness = FocusHarness(size: Size(width: 4, height: 3)) {
            VStack(spacing: 1) {
                Text("a")
                Text("b")
            }
            .onTapGesture(perform: self.log.record("stack"))
        }

        tap(harness, at: Point(x: 0, y: 1))

        XCTAssertEqual(log.entries, [])
    }

    // MARK: - 入力を受け取らない View

    func testDisabledViewIsNotCalled() async {
        let harness = FocusHarness(size: Size(width: 4, height: 1)) {
            Text("a").onTapGesture(perform: self.log.record("a")).disabled(true)
        }

        XCTAssertFalse(harness.click(at: Point(x: 0, y: 0)))
        harness.click(at: Point(x: 0, y: 0), action: .release)

        XCTAssertEqual(log.entries, [])
    }

    func testViewBehindSheetIsNotCalled() async {
        let harness = FocusHarness(size: Size(width: 8, height: 3)) {
            VStack(spacing: 0) {
                Text("aaaaaaaa").onTapGesture(perform: self.log.record("behind"))
                Text("")
                Text("")
            }
            .sheet(isPresented: .constant(true)) {
                Text("s").onTapGesture(perform: self.log.record("sheet"))
            }
        }

        tap(harness, at: Point(x: 0, y: 0))
        let sheetRow = try! XCTUnwrap((0..<3).first { harness.line($0).contains("s") })
        let sheetColumn = harness.line(sheetRow).distance(
            from: harness.line(sheetRow).startIndex,
            to: harness.line(sheetRow).firstIndex(of: "s")!
        )
        tap(harness, at: Point(x: sheetColumn, y: sheetRow))

        XCTAssertEqual(log.entries, ["sheet"])
    }

    // MARK: - フォーカスを受け取る View

    func testFocusableViewThatHandlesPressTakesPrecedence() async {
        let list = ListState()
        let harness = FocusHarness(size: Size(width: 4, height: 2)) {
            ListView(items: ["a", "b"], state: list)
                .onTapGesture(perform: self.log.record("list"))
        }

        tap(harness, at: Point(x: 0, y: 1))

        XCTAssertEqual(list.selectedIndex, 1)
        XCTAssertEqual(log.entries, [])
    }
}
