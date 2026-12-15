import XCTest
@testable import TUIKit

/// `InputEvent` とともに受け取った `RenderedPlacement` を、`View` の名前とともに記録するクラス。
@MainActor
private final class PlacementLog {
    /// 記録した 1 件。
    struct Entry: Equatable {
        /// 受け取った `View` の名前。
        let name: String
        /// 受け取った `RenderedPlacement.rect`。
        let rect: Rect?
        /// 受け取った `RenderedPlacement.item`。
        let item: Int?
    }

    /// 記録したもの。受け取った順に並ぶ。
    var entries: [Entry] = []
}

/// `rows` の `View` を 1 行に 1 つずつ並べ、受け取った `RenderedPlacement` を記録する `View`。
private struct Rows: PrimitiveView, FocusableView {
    let name: String
    let log: PlacementLog
    /// 並べる `View` を項目にするなら `true`。
    let marksItems: Bool
    let rows: ViewList

    init(_ name: String, log: PlacementLog, marksItems: Bool = true, @ViewBuilder rows: () -> ViewList) {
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

    func handleFocusedEvent(_ event: InputEvent, placement: RenderedPlacement) -> Bool {
        log.entries.append(PlacementLog.Entry(name: name, rect: placement.rect, item: placement.item))
        return true
    }
}

@MainActor
final class RenderedPlacementTests: XCTestCase {

    func testItemIsFoundThroughViewInsideItem() async {
        let log = PlacementLog()
        let harness = FocusHarness(size: Size(width: 5, height: 2)) {
            Rows("outer", log: log) {
                Text("a")
                Text("b").background(.blue)
            }
        }

        harness.click(at: Point(x: 0, y: 1))

        let bounds = Rect(x: 0, y: 0, width: 5, height: 2)
        XCTAssertEqual(log.entries, [PlacementLog.Entry(name: "outer", rect: bounds, item: 1)])
    }

    func testViewInsideItemDoesNotReceiveItemOfOuterView() async {
        let log = PlacementLog()
        let harness = FocusHarness(size: Size(width: 5, height: 2)) {
            Rows("outer", log: log) {
                Text("a")
                Rows("inner", log: log, marksItems: false) { Text("b") }
            }
        }

        harness.click(at: Point(x: 0, y: 1))

        let row = Rect(x: 0, y: 1, width: 5, height: 1)
        XCTAssertEqual(log.entries, [PlacementLog.Entry(name: "inner", rect: row, item: nil)])
    }

    func testKeyAndPasteCarryRectWithoutItem() async {
        let log = PlacementLog()
        let harness = FocusHarness(size: Size(width: 5, height: 1)) {
            Rows("outer", log: log) { Text("a") }
        }

        harness.press(.down)
        harness.paste("x")

        let entry = PlacementLog.Entry(name: "outer", rect: Rect(x: 0, y: 0, width: 5, height: 1), item: nil)
        XCTAssertEqual(log.entries, [entry, entry])
    }

    func testViewNotDrawnReceivesKeyWithoutRect() async {
        let log = PlacementLog()
        var hidesRows = false
        let harness = FocusHarness(size: Size(width: 5, height: 2)) {
            VStack(spacing: 0) {
                if hidesRows {
                    Text("x").frame(height: 2)
                }
                Rows("outer", log: log) { Text("a") }
            }
        }
        hidesRows = true
        harness.draw()

        harness.press(.down)

        XCTAssertEqual(log.entries, [PlacementLog.Entry(name: "outer", rect: nil, item: nil)])
    }
}
