import XCTest
@testable import TUIKit

/// `InputEvent` とともに受け取った項目の位置を、`View` の名前とともに記録するクラス。
@MainActor
private final class HitItemLog {
    /// 記録した 1 件。
    struct Entry: Equatable {
        /// 受け取った `View` の名前。
        let name: String
        /// 受け取った項目の位置。
        let item: Int?
    }

    /// 受け取った順に並べた記録。
    var entries: [Entry] = []
}

/// `rows` の `View` を 1 行に 1 つずつ並べ、受け取った項目の位置を記録する `View`。
private struct Rows: PrimitiveView, FocusableView {
    let name: String
    let log: HitItemLog
    /// 並べる `View` を項目にするなら `true`。
    let marksItems: Bool
    let rows: ViewList

    init(_ name: String, log: HitItemLog, marksItems: Bool = true, @ViewBuilder rows: () -> ViewList) {
        self.name = name
        self.log = log
        self.marksItems = marksItems
        self.rows = rows()
    }

    func sizeThatFits(_ proposal: Size, context: RenderContext) -> Size { proposal }

    func render(into buffer: inout Buffer, rect: Rect, context: RenderContext) {
        for (index, row) in rows.enumerated() {
            let rowRect = Rect(x: rect.minX, y: rect.minY + index, width: rect.width, height: 1)
            let rowContext = marksItems ? context.withHitItem(index) : context
            rowContext.render(row, slot: 0, into: &buffer, rect: rowRect)
        }
    }

    func visitChildren(_ visitor: ViewVisitor) {
        for row in rows { visitor.visit(row, slot: 0) }
    }

    func handleFocusedEvent(_ event: InputEvent, item: Int?) -> Bool {
        log.entries.append(HitItemLog.Entry(name: name, item: item))
        return true
    }
}

@MainActor
final class HitItemTests: XCTestCase {

    func testItemIsFoundThroughViewInsideItem() async {
        let log = HitItemLog()
        let harness = FocusHarness(size: Size(width: 5, height: 2)) {
            Rows("outer", log: log) {
                Text("a")
                Text("b").background(.blue)
            }
        }

        harness.click(at: Point(x: 0, y: 1))

        XCTAssertEqual(log.entries, [HitItemLog.Entry(name: "outer", item: 1)])
    }

    func testViewInsideItemDoesNotReceiveItemOfOuterView() async {
        let log = HitItemLog()
        let harness = FocusHarness(size: Size(width: 5, height: 2)) {
            Rows("outer", log: log) {
                Text("a")
                Rows("inner", log: log, marksItems: false) { Text("b") }
            }
        }

        harness.click(at: Point(x: 0, y: 1))

        XCTAssertEqual(log.entries, [HitItemLog.Entry(name: "inner", item: nil)])
    }

    func testKeyAndPasteCarryNoItem() async {
        let log = HitItemLog()
        let harness = FocusHarness(size: Size(width: 5, height: 1)) {
            Rows("outer", log: log) { Text("a") }
        }

        harness.press(.down)
        harness.paste("x")

        let entry = HitItemLog.Entry(name: "outer", item: nil)
        XCTAssertEqual(log.entries, [entry, entry])
    }
}
