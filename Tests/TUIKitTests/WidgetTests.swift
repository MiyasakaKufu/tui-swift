import XCTest
@testable import TUIKit

@MainActor
final class WidgetTests: XCTestCase {

    private func render(_ view: any View, width: Int, height: Int) -> String {
        var buffer = Buffer(size: Size(width: width, height: height))
        let bounds = buffer.bounds
        view.renderAsRoot(into: &buffer, rect: bounds)
        return buffer.debugText()
    }

    // MARK: - ProgressBar

    func testProgressBarFillsHalf() async {
        let bar = ProgressBar(value: 0.5)
        XCTAssertEqual(render(bar, width: 10, height: 1), "█████░░░░░")
    }

    func testProgressBarClampsAboveTotal() async {
        let bar = ProgressBar(value: 5, total: 1)
        XCTAssertEqual(render(bar, width: 4, height: 1), "████")
    }

    func testProgressBarWithPercentage() async {
        let bar = ProgressBar(value: 0.5, showsPercentage: true)
        XCTAssertEqual(render(bar, width: 10, height: 1), "███░░░ 50%")
    }

    // MARK: - ListView

    /// `itemCount` 個の項目を並べた `ListView` を、画面全体に描く `FocusHarness` を返す。
    ///
    /// - Parameters:
    ///   - state: `ListView` に渡す `ListState`。
    ///   - itemCount: 項目の総数。
    ///   - visibleRows: 画面の行数。
    /// - Returns: 幅が 10 の画面に 1 回描いた `FocusHarness`。
    private func listHarness(_ state: ListState, itemCount: Int, visibleRows: Int) -> FocusHarness<ListView> {
        FocusHarness(size: Size(width: 10, height: visibleRows)) {
            ListView(items: (0..<itemCount).map(String.init), state: state)
        }
    }

    /// 20 個の項目を並べた `ListView` を、左上が (2, 1)、幅 5、高さ 4 の矩形に描く `FocusHarness` を返す。
    ///
    /// - Parameters:
    ///   - state: `ListView` に渡す `ListState`。
    /// - Returns: 幅 10、高さ 7 の画面に 1 回描いた `FocusHarness`。
    private func offsetListHarness(_ state: ListState) -> FocusHarness<PaddingView<ListView>> {
        FocusHarness(size: Size(width: 10, height: 7)) {
            ListView(items: (0..<20).map(String.init), state: state)
                .padding(EdgeInsets(top: 1, leading: 2, bottom: 2, trailing: 3))
        }
    }

    /// マウスの操作 1 つの `InputEvent` を返す。
    ///
    /// - Parameters:
    ///   - action: 操作の種類。
    ///   - point: 操作する位置。
    ///   - button: 操作するボタン。
    /// - Returns: `.mouse`。
    private func mouse(_ action: MouseAction, at point: Point, button: MouseButton = .none) -> InputEvent {
        .mouse(MouseEvent(position: point, button: button, action: action))
    }

    func testListScrollsToKeepSelectionVisible() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 10, visibleRows: 3)
        for _ in 0..<4 { harness.press(.down) }
        XCTAssertEqual(state.selectedIndex, 4)
        XCTAssertEqual(state.scrollOffset, 2)
    }

    func testListStateStopsAtBounds() async {
        let state = ListState(itemCount: 3)
        state.moveUp()
        XCTAssertEqual(state.selectedIndex, 0)
        state.moveDown(by: 10)
        XCTAssertEqual(state.selectedIndex, 2)
    }

    func testListMovesSelectionWithKeys() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 10, visibleRows: 3)
        let expectations: [(key: Key, selection: Int)] = [
            (.down, 1), (.character("j"), 2), (.up, 1), (.character("k"), 0),
            (.pageDown, 3), (.pageUp, 0), (.end, 9), (.home, 0),
        ]
        for (key, selection) in expectations {
            XCTAssertEqual(harness.press(key), .handled, "\(key)")
            XCTAssertEqual(state.selectedIndex, selection, "\(key)")
        }
        XCTAssertNil(harness.press(.enter))
    }

    /// 描かれなかった `ListView` は、前に描かれたときの行数を PageDown に使わない。
    func testListNotDrawnMovesOneItemWithPageDown() async {
        let state = ListState()
        var hidesList = false
        let harness = FocusHarness(size: Size(width: 10, height: 3)) {
            VStack(spacing: 0) {
                if hidesList {
                    Text("x").frame(height: 3)
                }
                ListView(items: (0..<10).map(String.init), state: state)
            }
        }
        harness.press(.pageDown)
        XCTAssertEqual(state.selectedIndex, 3)

        hidesList = true
        harness.draw()
        harness.press(.pageDown)
        XCTAssertEqual(state.selectedIndex, 4)

        hidesList = false
        harness.draw()
        XCTAssertEqual(harness.line(2), "> 4       ")
    }

    /// 描かれなかった `ListView` の `ListState` は、PageDown 以外の操作でも、前に描かれたときの行数を使わない。
    func testListStateOfListNotDrawnDoesNotUseRowsOfEarlierDraw() async {
        let state = ListState()
        var hidesList = false
        let harness = FocusHarness(size: Size(width: 10, height: 3)) {
            VStack(spacing: 0) {
                if hidesList {
                    Text("x").frame(height: 3)
                }
                ListView(items: (0..<10).map(String.init), state: state)
            }
        }

        hidesList = true
        harness.draw()
        state.moveDown(byPages: 1)
        XCTAssertEqual(state.selectedIndex, 1)
        state.scroll(by: 2)
        XCTAssertEqual(state.scrollOffset, 0)

        hidesList = false
        harness.draw()
        XCTAssertEqual(harness.line(1), "> 1       ")
        XCTAssertEqual(state.scrollOffset, 0)
    }

    func testListStateMovesByPagesOfRowsShownInLastDraw() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 20, visibleRows: 5)

        state.moveDown(byPages: 2)
        XCTAssertEqual(state.selectedIndex, 10)

        state.moveUp(byPages: 1)
        XCTAssertEqual(state.selectedIndex, 5)
        harness.draw()
        XCTAssertEqual(state.scrollOffset, 5)
    }

    func testListStateMovesOneItemPerPageBeforeFirstDraw() async {
        let state = ListState(itemCount: 10)

        state.moveDown(byPages: 2)

        XCTAssertEqual(state.selectedIndex, 2)
    }

    /// 同じ `RenderContext` を渡して描いた 2 つの `ListView` の `ListState` は、それぞれ自分の `ListView` の行数で動く。
    func testListStatesDrawnWithSameContextUseTheirOwnRows() async {
        let items = (0..<20).map(String.init)
        let short = ListState()
        let tall = ListState()
        var buffer = Buffer(size: Size(width: 6, height: 10))
        let context = RenderContext(screen: buffer.bounds)

        ListView(items: items, state: short)
            .render(into: &buffer, rect: Rect(x: 0, y: 0, width: 6, height: 3), context: context)
        ListView(items: items, state: tall)
            .render(into: &buffer, rect: Rect(x: 0, y: 3, width: 6, height: 7), context: context)
        short.moveDown(byPages: 1)
        tall.moveDown(byPages: 1)

        XCTAssertEqual(short.selectedIndex, 3)
        XCTAssertEqual(tall.selectedIndex, 7)
    }

    func testListStateDoesNotRetainViewGraph() async {
        let state = ListState()
        weak var graph: ViewGraph?
        do {
            var buffer = Buffer(size: Size(width: 6, height: 3))
            let context = RenderContext(screen: buffer.bounds)
            graph = context.graph
            ListView(items: ["a"], state: state).render(into: &buffer, rect: buffer.bounds, context: context)
            XCTAssertNotNil(graph)
        }

        XCTAssertNil(graph)
    }

    /// 描かれなかった `ListView` は、前に描かれていた位置で起きたホイールと押下を処理しない。
    func testListNotDrawnIgnoresMouse() async {
        let state = ListState()
        var hidesList = false
        let harness = FocusHarness(size: Size(width: 10, height: 3)) {
            VStack(spacing: 0) {
                if hidesList {
                    Spacer().frame(height: 3)
                }
                ListView(items: (0..<10).map(String.init), state: state)
            }
        }
        hidesList = true
        harness.draw()

        let point = Point(x: 0, y: 2)
        XCTAssertEqual(harness.send([mouse(.scrollDown, at: point), mouse(.press, at: point, button: .left)]), [false, false])
        XCTAssertEqual(state.selectedIndex, 0)
        XCTAssertEqual(state.scrollOffset, 0)
    }

    /// ホイールは `ListState.selectedIndex` ではなく `ListState.scrollOffset` を動かす。
    func testListScrollsWithWheel() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 20, visibleRows: 5)
        let point = Point(x: 1, y: 1)
        XCTAssertEqual(harness.send([mouse(.scrollDown, at: point)]), [true])
        XCTAssertEqual(state.scrollOffset, state.wheelScrollRows)
        XCTAssertEqual(state.selectedIndex, 0, "選択は動かないこと")

        XCTAssertEqual(harness.send([mouse(.scrollUp, at: point)]), [true])
        XCTAssertEqual(state.scrollOffset, 0)
        XCTAssertEqual(state.selectedIndex, 0)
    }

    /// `ListState.scrollOffset` は、描く前に続けて届いたホイールでも項目の範囲に収まる。
    func testListWheelStopsAtBounds() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 8, visibleRows: 5)
        let point = Point(x: 1, y: 1)
        XCTAssertEqual(
            harness.send(Array(repeating: mouse(.scrollDown, at: point), count: 10)),
            Array(repeating: true, count: 10)
        )
        XCTAssertEqual(state.scrollOffset, 3)

        harness.send(Array(repeating: mouse(.scrollDown, at: point), count: 10) + [mouse(.scrollUp, at: point)])
        XCTAssertEqual(state.scrollOffset, 1, "端で止まった分のホイールを溜めないこと")

        harness.send(Array(repeating: mouse(.scrollUp, at: point), count: 10))
        XCTAssertEqual(state.scrollOffset, 0)
    }

    /// リストの外（隣のペインなど）で起きたホイールは処理しない。
    func testListIgnoresWheelOutsideItsRect() async {
        let state = ListState()
        let harness = offsetListHarness(state)

        for position in [Point(x: 1, y: 2), Point(x: 7, y: 2), Point(x: 4, y: 0), Point(x: 4, y: 5)] {
            XCTAssertEqual(harness.send([mouse(.scrollDown, at: position)]), [false], "\(position) は範囲外")
            XCTAssertEqual(state.scrollOffset, 0)
        }

        XCTAssertEqual(harness.send([mouse(.scrollDown, at: Point(x: 2, y: 1))]), [true])
        XCTAssertEqual(state.scrollOffset, state.wheelScrollRows)
    }

    /// 選択を動かす操作をすると、選択が動かなくても、`ListState.scrollOffset` は選択の見える位置へ戻る。
    func testListSelectionScrollsBackAfterWheel() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 20, visibleRows: 5)
        let wheel = Array(repeating: mouse(.scrollDown, at: Point(x: 1, y: 1)), count: 5)
        harness.send(wheel)
        XCTAssertEqual(state.scrollOffset, 10)

        harness.press(.down)
        XCTAssertEqual(state.selectedIndex, 1)
        XCTAssertEqual(state.scrollOffset, 1)

        harness.press(.up)
        harness.send(wheel)
        XCTAssertEqual(state.scrollOffset, 10)
        harness.press(.up)
        XCTAssertEqual(state.selectedIndex, 0)
        XCTAssertEqual(state.scrollOffset, 0)
    }

    func testListDoesNotHandleHorizontalScroll() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 10, visibleRows: 5)
        for action in [MouseAction.scrollLeft, .scrollRight] {
            XCTAssertEqual(harness.send([mouse(action, at: .zero)]), [false], "\(action) は扱わないこと")
            XCTAssertEqual(state.selectedIndex, 0, "\(action) で選択が動かないこと")
            XCTAssertEqual(state.scrollOffset, 0, "\(action) で `ListState.scrollOffset` が動かないこと")
        }
    }

    /// トラックパッドで斜めに動かすと横スクロールのバイト列が混ざる。
    /// 縦のノッチ数ぶんだけ `ListState.scrollOffset` が動き、横スクロールは無視されること。
    func testListIgnoresHorizontalWheelInDiagonalStream() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 30, visibleRows: 5)

        var parser = InputParser()
        let stream = "\u{1B}[<65;1;1M"   // 下
            + "\u{1B}[<67;1;1M"          // 右（斜めの動きで混ざる）
            + "\u{1B}[<65;1;1M"          // 下
            + "\u{1B}[<66;1;1M"          // 左（斜めの動きで混ざる）
            + "\u{1B}[<65;1;1M"          // 下
        let events = parser.feed(Array(stream.utf8))

        XCTAssertEqual(harness.send(events), [true, false, true, false, true])
        XCTAssertEqual(state.scrollOffset, 3 * state.wheelScrollRows)
        XCTAssertEqual(state.selectedIndex, 0)
    }

    func testListSelectsClickedItem() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 10, visibleRows: 4)
        XCTAssertTrue(harness.click(at: Point(x: 3, y: 2)))
        XCTAssertEqual(state.selectedIndex, 2)
        XCTAssertEqual(state.scrollOffset, 0, "クリックで `ListState.scrollOffset` が動かないこと")
    }

    /// `ListView` の矩形が原点から離れていても、その中での行の位置で項目が決まる。
    func testListSelectsClickedItemInOffsetRect() async {
        let state = ListState()
        let harness = offsetListHarness(state)
        XCTAssertTrue(harness.click(at: Point(x: 2, y: 3)))
        XCTAssertEqual(state.selectedIndex, 2)
    }

    func testListSelectsClickedItemAfterWheelScroll() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 20, visibleRows: 5)
        harness.send(Array(repeating: mouse(.scrollDown, at: Point(x: 1, y: 1)), count: 3))
        XCTAssertEqual(state.scrollOffset, 6)

        XCTAssertTrue(harness.click(at: Point(x: 1, y: 1)))
        XCTAssertEqual(state.selectedIndex, 7)
        XCTAssertEqual(state.scrollOffset, 6, "クリックで `ListState.scrollOffset` が動かないこと")
    }

    func testListIgnoresClickOnRowWithoutItem() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 2, visibleRows: 5)
        harness.press(.down)
        for y in 2..<5 {
            XCTAssertFalse(harness.click(at: Point(x: 0, y: y)), "\(y) 行目に項目はない")
            XCTAssertEqual(state.selectedIndex, 1)
        }
    }

    func testListIgnoresClickOutsideItsRect() async {
        let state = ListState()
        let harness = offsetListHarness(state)
        for position in [Point(x: 1, y: 2), Point(x: 7, y: 2), Point(x: 4, y: 0), Point(x: 4, y: 5)] {
            XCTAssertFalse(harness.click(at: position), "\(position) は範囲外")
            XCTAssertEqual(state.selectedIndex, 0)
        }
    }

    func testListSelectsOnlyWithLeftButton() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 10, visibleRows: 4)
        for button in [MouseButton.middle, .right, .backward, .forward, .none] {
            let press = mouse(.press, at: Point(x: 0, y: 2), button: button)
            XCTAssertEqual(harness.send([press]), [false], "\(button) で選択しないこと")
            XCTAssertEqual(state.selectedIndex, 0)
        }
    }

    func testListIgnoresReleaseAndDragAndMove() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 10, visibleRows: 4)
        for action in [MouseAction.release, .drag, .move] {
            XCTAssertFalse(harness.click(at: Point(x: 0, y: 2), action: action), "\(action) は扱わないこと")
            XCTAssertEqual(state.selectedIndex, 0)
        }
    }

    func testListViewRendersSelectionMarker() async {
        let state = ListState()
        let list = ListView(items: ["a", "b", "c"], state: state)
        XCTAssertEqual(render(list, width: 5, height: 2), "> a  \n  b  ")
    }

    func testListViewScrollsWithState() async {
        let state = ListState()
        let list = ListView(items: ["a", "b", "c"], state: state)
        state.select(2)
        XCTAssertEqual(render(list, width: 5, height: 2), "  b  \n> c  ")
    }

    /// 描画は選択を追いかけ直さないので、`ListState.scroll(by:)` で動かした `ListState.scrollOffset` が残る。
    func testListViewKeepsScrollAcrossRenders() async {
        let items = ["a", "b", "c", "d"]
        let state = ListState()
        _ = render(ListView(items: items, state: state), width: 5, height: 2)
        state.scroll(by: 2)

        // 同じ `ListView` を使い回して描画し直してはいけない。`ListState.itemCount` への代入が起きず、`Application.draw()` のたびに `ListView` を作る使い方で `ListState.scrollOffset` が保たれるかを試せなくなる。
        for _ in 0..<2 {
            XCTAssertEqual(render(ListView(items: items, state: state), width: 5, height: 2), "  c  \n  d  ")
        }
        XCTAssertEqual(state.scrollOffset, 2)
        XCTAssertEqual(state.selectedIndex, 0)
    }

    /// `ListState.scroll(by:)` で末尾を超えて動かしても、描いたときに末尾の項目より下が空かない。
    func testListViewFillsRowsAfterScrollingPastEnd() async {
        let items = ["a", "b", "c", "d"]
        let state = ListState()
        _ = render(ListView(items: items, state: state), width: 5, height: 2)
        state.scroll(by: 100)
        XCTAssertEqual(render(ListView(items: items, state: state), width: 5, height: 2), "  c  \n  d  ")
        XCTAssertEqual(state.scrollOffset, 2)
    }

    /// まとめて届いたキーとホイールは、1 つずつ描いたときと同じ `ListState.scrollOffset` になる。
    func testListEventsInOneBatchMatchEventsDrawnOneByOne() async {
        let wheelDown = mouse(.scrollDown, at: Point(x: 1, y: 1))
        let wheelUp = mouse(.scrollUp, at: Point(x: 1, y: 1))
        let pageDown = InputEvent.key(KeyEvent(.pageDown))
        let batches: [[InputEvent]] = [
            [pageDown, pageDown, wheelDown],
            [wheelDown, wheelDown, .key(KeyEvent(.down)), wheelDown],
            [.key(KeyEvent(.end)), wheelDown, wheelUp, .key(KeyEvent(.up))],
        ]
        for events in batches {
            let batched = ListState()
            listHarness(batched, itemCount: 100, visibleRows: 5).send(events)
            let drawn = ListState()
            let harness = listHarness(drawn, itemCount: 100, visibleRows: 5)
            for event in events { harness.send([event]) }

            XCTAssertEqual(batched.scrollOffset, drawn.scrollOffset, "\(events)")
            XCTAssertEqual(batched.selectedIndex, drawn.selectedIndex, "\(events)")
        }
    }

    func testListScrollAfterSelectBeforeRedrawIsKept() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 100, visibleRows: 5)

        state.select(50)
        XCTAssertEqual(state.scrollOffset, 46)
        state.scroll(by: 2)
        harness.draw()

        XCTAssertEqual(state.scrollOffset, 48)
    }

    func testListScrollStopsAtEndBeforeRedraw() async {
        let state = ListState()
        let harness = listHarness(state, itemCount: 20, visibleRows: 5)

        state.scroll(by: 18)
        XCTAssertEqual(state.scrollOffset, 15)
        state.scroll(by: -1)
        harness.draw()

        XCTAssertEqual(state.scrollOffset, 14)
    }

    /// `Binding` で渡すプロパティを直接書き換えてから動かした `ListState.scrollOffset` も、次の描画で残る。
    func testListScrollAfterWritingBindingIsKept() async {
        var selection = 0
        let state = ListState()
        let harness = FocusHarness(size: Size(width: 10, height: 5)) {
            ListView(
                items: (0..<100).map(String.init),
                selection: Binding(get: { selection }, set: { selection = $0 }),
                state: state
            )
        }

        selection = 50
        state.scroll(by: 2)
        harness.draw()

        XCTAssertEqual(state.scrollOffset, 48)
    }

    func testListScrollsToSelectionWhenItemCountChanges() async {
        var itemCount = 100
        let state = ListState()
        let harness = FocusHarness(size: Size(width: 10, height: 5)) {
            ListView(items: (0..<itemCount).map(String.init), state: state)
        }
        state.select(50)
        state.scroll(by: 20)
        harness.draw()
        XCTAssertEqual(state.scrollOffset, 66)

        itemCount = 90
        harness.draw()

        XCTAssertEqual(state.scrollOffset, 50)
    }

    func testScrollOffsetReadAfterListIsUpToDateInDrawThatChangesItemCount() async {
        let state = ListState()
        var itemCount = 100
        let harness = FocusHarness(size: Size(width: 10, height: 6)) {
            VStack(spacing: 0) {
                ListView(items: (0..<itemCount).map(String.init), state: state).frame(height: 5)
                Text("\(state.scrollOffset)")
            }
        }
        state.select(54)
        harness.draw()
        XCTAssertEqual(harness.line(5), "50        ")

        itemCount = 10
        harness.draw()

        XCTAssertEqual(harness.line(5), "5         ")
    }

    func testListScrollsToSelectionMovedAndRestoredWhileNotDrawn() async {
        let state = ListState()
        var hidesList = false
        let harness = FocusHarness(size: Size(width: 10, height: 3)) {
            VStack(spacing: 0) {
                if hidesList {
                    Text("x").frame(height: 3)
                }
                ListView(items: (0..<20).map(String.init), state: state).frame(height: 3)
            }
        }
        state.scroll(by: 10)
        hidesList = true
        harness.draw()
        XCTAssertEqual(state.scrollOffset, 10)

        state.moveDown()
        state.moveUp()
        hidesList = false
        harness.draw()

        XCTAssertEqual(harness.line(0), "> 0       ")
    }

    func testScrollOffsetReadBeforeListReappearsWithFewerItemsIsWithinItems() async {
        let state = ListState()
        var itemCount = 100
        var hidesList = false
        var offsetsRead: [Int] = []
        let harness = FocusHarness(size: Size(width: 10, height: 5)) {
            let list = ListView(items: (0..<itemCount).map(String.init), state: state)
            offsetsRead.append(state.scrollOffset)
            return VStack(spacing: 0) {
                if hidesList {
                    Text("x").frame(height: 5)
                }
                list.frame(height: 5)
            }
        }
        state.scroll(by: 90)
        hidesList = true
        harness.draw()
        XCTAssertEqual(state.scrollOffset, 90)

        itemCount = 5
        hidesList = false
        offsetsRead = []
        harness.draw()

        XCTAssertFalse(offsetsRead.isEmpty)
        XCTAssertTrue(offsetsRead.allSatisfy { $0 < itemCount }, "\(offsetsRead)")
        XCTAssertEqual(state.scrollOffset, 0)
        XCTAssertEqual(harness.line(0), "> 0       ")
    }

    /// 表示できる行数が変わったときは、`ListState.scrollOffset` が選択の見える位置へ戻る。
    func testListViewScrollsToSelectionWhenHeightChanges() async {
        let items = ["a", "b", "c", "d"]
        let state = ListState()
        let list = ListView(items: items, state: state)
        state.select(3)
        XCTAssertEqual(render(list, width: 5, height: 2), "  c  \n> d  ")

        state.scroll(by: -2)
        XCTAssertEqual(render(list, width: 5, height: 2), "  a  \n  b  ")
        XCTAssertEqual(render(list, width: 5, height: 3), "  b  \n  c  \n> d  ")
    }

    // MARK: - TextFieldState

    func testTextFieldInsertAndDelete() async {
        let state = TextFieldState()
        state.insert("a")
        state.insert("b")
        state.insert("c")
        XCTAssertEqual(state.text, "abc")
        XCTAssertEqual(state.cursor, 3)

        state.moveLeft()
        state.deleteBackward()
        XCTAssertEqual(state.text, "ac")
        XCTAssertEqual(state.cursor, 1)
    }

    func testTextFieldDeleteForward() async {
        let state = TextFieldState(text: "abc")
        state.moveToStart()
        state.deleteForward()
        XCTAssertEqual(state.text, "bc")
        XCTAssertEqual(state.cursor, 0)
    }

    func testTextFieldCursorStaysInRange() async {
        let state = TextFieldState(text: "ab")
        state.moveToStart()
        state.moveLeft()
        XCTAssertEqual(state.cursor, 0)
        state.moveToEnd()
        state.moveRight()
        XCTAssertEqual(state.cursor, 2)
    }

    func testTextFieldCursorColumnUsesDisplayWidth() async {
        let state = TextFieldState(text: "あい")
        state.moveToStart()
        state.moveRight()
        XCTAssertEqual(state.cursor, 1)
        XCTAssertEqual(state.cursorColumn(), 2)
    }

    func testTextFieldControlShortcuts() async {
        let state = TextFieldState(text: "hello")
        XCTAssertTrue(state.handle(.key(KeyEvent(.character("a"), modifiers: .control))))
        XCTAssertEqual(state.cursor, 0)
        XCTAssertTrue(state.handle(.key(KeyEvent(.character("e"), modifiers: .control))))
        XCTAssertEqual(state.cursor, 5)
        XCTAssertTrue(state.handle(.key(KeyEvent(.character("u"), modifiers: .control))))
        XCTAssertEqual(state.text, "")
    }

    func testTextFieldHandlesPaste() async {
        let state = TextFieldState()
        XCTAssertTrue(state.handle(.paste("xyz")))
        XCTAssertEqual(state.text, "xyz")
    }

    func testTextFieldPasteTurnsNewlinesIntoSpace() async {
        let state = TextFieldState()
        state.handle(.paste("a\rb"))
        XCTAssertEqual(state.text, "a b")
        XCTAssertEqual(state.cursor, 3)

        let crlf = TextFieldState()
        crlf.handle(.paste("a\r\nb"))
        XCTAssertEqual(crlf.text, "a b")
        XCTAssertEqual(crlf.cursor, 3)

        let lf = TextFieldState()
        lf.handle(.paste("a\nb"))
        XCTAssertEqual(lf.text, "a b")
    }

    func testTextFieldPasteTurnsTabIntoSpace() async {
        let state = TextFieldState()
        state.handle(.paste("a\tb"))
        XCTAssertEqual(state.text, "a b")
        XCTAssertEqual(state.cursor, 3)
    }

    func testTextFieldPasteDropsOtherControlCharacters() async {
        let state = TextFieldState()
        state.handle(.paste("a\u{07}b\u{1B}c\u{7F}d\u{9B}e"))
        XCTAssertEqual(state.text, "abcde")
        XCTAssertEqual(state.cursor, 5)
    }

    func testTextFieldSanitizedTextKeepsCursorMovable() async {
        let state = TextFieldState()
        state.handle(.paste("a\r\nb"))
        state.moveToStart()
        state.moveRight()
        XCTAssertEqual(state.cursorColumn(), 1)
        state.moveRight()
        XCTAssertEqual(state.cursorColumn(), 2)
    }

    func testTextFieldInsertSanitizesControlCharacters() async {
        let state = TextFieldState()
        state.insert("a")
        state.insert("\n")
        state.insert("\u{07}")
        state.insert("b")
        XCTAssertEqual(state.text, "a b")
        XCTAssertEqual(state.cursor, 3)
    }

    func testTextFieldInitialTextAndSetTextAreSanitized() async {
        let state = TextFieldState(text: "a\tb")
        XCTAssertEqual(state.text, "a b")
        XCTAssertEqual(state.cursor, 3)

        state.setText("c\r\nd\u{07}")
        XCTAssertEqual(state.text, "c d")
        XCTAssertEqual(state.cursor, 3)
    }

    /// プレースホルダも入力文字と同じ規則で整える（タブは空白 1 個）。
    func testTextFieldPlaceholderIsSanitized() async {
        let field = TextField(state: TextFieldState(), placeholder: "a\tb", showsCursor: false)
        XCTAssertEqual(render(field, width: 5, height: 1), "a b  ")
    }

    // MARK: - TextFieldState と書記素クラスタ

    /// 🇯🇵（地域表示記号 2 つ）
    private let flagEmoji = "\u{1F1EF}\u{1F1F5}"
    /// 👨‍👩‍👧（ZWJ で 3 つを結合）
    private let familyEmoji = "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}"
    /// 👍🏽（肌の色の修飾子付き）
    private let thumbsUpEmoji = "\u{1F44D}\u{1F3FD}"

    /// 端末デバイスから読み取ったとみなすバイト列を、`InputParser` 経由で `TextFieldState` に流し込む。
    ///
    /// - Parameters:
    ///   - text: 端末デバイスから読み取ったとみなすバイト列の元の文字列。UTF-8 にして 1 バイトずつ渡す。
    ///   - state: 流し込む先の `TextFieldState`。
    private func typeText(_ text: String, into state: TextFieldState) {
        // まとめて `feed` してはいけない。1 回の read に収まった場合しか試せなくなる。
        var parser = InputParser()
        for byte in Array(text.utf8) {
            for event in parser.feed([byte]) {
                state.handle(event)
            }
        }
    }

    func testTypedFlagEmojiIsDeletedAsOneCharacter() async {
        let state = TextFieldState()
        typeText(flagEmoji, into: state)
        XCTAssertEqual(state.text, flagEmoji)
        XCTAssertEqual(state.cursor, 1)

        XCTAssertTrue(state.deleteBackward())
        XCTAssertEqual(state.text, "")
        XCTAssertEqual(state.cursor, 0)
    }

    func testTypedZWJEmojiIsDeletedAsOneCharacter() async {
        let state = TextFieldState()
        typeText(familyEmoji, into: state)
        XCTAssertEqual(state.text, familyEmoji)
        XCTAssertEqual(state.cursor, 1)
        XCTAssertEqual(state.cursorColumn(), 2)

        XCTAssertTrue(state.deleteBackward())
        XCTAssertEqual(state.text, "")
    }

    func testTypedSkinToneEmojiIsDeletedAsOneCharacter() async {
        let state = TextFieldState()
        typeText(thumbsUpEmoji, into: state)
        XCTAssertEqual(state.text, thumbsUpEmoji)
        XCTAssertEqual(state.cursor, 1)

        XCTAssertTrue(state.deleteBackward())
        XCTAssertEqual(state.text, "")
    }

    func testCursorDoesNotEnterTypedEmoji() async {
        let state = TextFieldState()
        typeText("a" + flagEmoji + "b", into: state)
        XCTAssertEqual(state.cursor, 3)

        state.moveLeft()
        state.moveLeft()
        XCTAssertEqual(state.cursor, 1)
        XCTAssertTrue(state.deleteForward())
        XCTAssertEqual(state.text, "ab")
        XCTAssertEqual(state.cursor, 1)
    }

    func testTypedEmojiIsInsertedBeforeExistingText() async {
        let state = TextFieldState(text: "あ")
        state.moveToStart()
        typeText(flagEmoji, into: state)
        XCTAssertEqual(state.text, flagEmoji + "あ")
        XCTAssertEqual(state.cursor, 1)
    }

    func testPastedEmojiIsOneCharacter() async {
        let state = TextFieldState()
        XCTAssertTrue(state.handle(.paste(flagEmoji + thumbsUpEmoji)))
        XCTAssertEqual(state.cursor, 2)

        XCTAssertTrue(state.deleteBackward())
        XCTAssertEqual(state.text, flagEmoji)
    }

    func testTextFieldRendersPlaceholder() async {
        let state = TextFieldState()
        let field = TextField(state: state, placeholder: "name", showsCursor: false)
        XCTAssertEqual(render(field, width: 6, height: 1), "name  ")
    }

    func testTextFieldScrollsWhenCursorPassesEdge() async {
        let state = TextFieldState(text: "abcdef")
        let field = TextField(state: state, showsCursor: false)
        XCTAssertEqual(field.scrollOffset(forWidth: 4), 3)
        XCTAssertEqual(render(field, width: 4, height: 1), "def ")
    }

    func testScrolledTextFieldDoesNotShowHalfOfWideCharacter() async {
        let state = TextFieldState(text: "あいう")
        let field = TextField(state: state, showsCursor: false)
        XCTAssertEqual(
            field.scrollOffset(forWidth: 4),
            4,
            "「い」の途中で切れないよう、`Cell` 3 個分を `Cell` 4 個分へ切り上げること"
        )
        XCTAssertEqual(render(field, width: 4, height: 1), "う  ")
    }

    func testTextFieldScrollsToCharacterBoundaryWithMixedWidths() async {
        let state = TextFieldState(text: "aあbい")
        let field = TextField(state: state, showsCursor: false)
        XCTAssertEqual(field.scrollOffset(forWidth: 4), 3)
        XCTAssertEqual(render(field, width: 4, height: 1), "bい ")
    }

    func testTextFieldScrollOffsetAlwaysLandsOnCharacterBoundary() async {
        let state = TextFieldState()
        let field = TextField(state: state, showsCursor: false)
        for character in "aあiい漢x字" {
            state.insert(character)
            for width in 1...6 {
                let offset = field.scrollOffset(forWidth: width)
                var boundaries: Set<Int> = [0]
                var column = 0
                for existing in state.text {
                    column += DisplayWidth.width(of: existing)
                    boundaries.insert(column)
                }
                XCTAssertTrue(
                    boundaries.contains(offset),
                    "幅 \(width)・`TextFieldState.text` \(state.text) でスクロール量 \(offset) が文字の区切りにない"
                )
                XCTAssertLessThan(state.cursorColumn() - offset, width)
            }
        }
    }

    func testEmptyFocusedTextFieldShowsCursorOverPlaceholder() async {
        let field = TextField(state: TextFieldState(), placeholder: "入力")
        let harness = FocusHarness(size: Size(width: 10, height: 1)) { field }

        XCTAssertTrue(harness.buffer[0, 0].style.attributes.contains(.reverse))
        XCTAssertEqual(harness.buffer.debugText(), "入力      ")
    }

    func testEmptyFocusedTextFieldWithoutPlaceholderShowsCursor() async {
        let field = TextField(state: TextFieldState())
        let harness = FocusHarness(size: Size(width: 4, height: 1)) { field }

        XCTAssertTrue(harness.buffer[0, 0].style.attributes.contains(.reverse))
    }

    func testTextFieldWithoutFocusHasNoCursor() async {
        let field = TextField(state: TextFieldState(), placeholder: "入力")
        var buffer = Buffer(size: Size(width: 10, height: 1))
        let bounds = buffer.bounds
        field.renderAsRoot(into: &buffer, rect: bounds)

        XCTAssertFalse(buffer[0, 0].style.attributes.contains(.reverse))
    }

    func testPlaceholderHasNoCursorWhenCursorHidden() async {
        let field = TextField(state: TextFieldState(), placeholder: "name", showsCursor: false)
        let harness = FocusHarness(size: Size(width: 6, height: 1)) { field }

        XCTAssertFalse(harness.buffer[0, 0].style.attributes.contains(.reverse))
    }

    // MARK: - TextField が報告するカーソル位置

    private func renderedCursorPoint(
        of field: TextField,
        in rect: Rect,
        screen: Size = Size(width: 12, height: 4)
    ) -> Point? {
        var buffer = Buffer(size: screen)
        field.renderAsRoot(into: &buffer, rect: rect)
        return field.state.renderedCursorPoint
    }

    func testTextFieldReportsNoCursorPositionBeforeRender() async {
        XCTAssertNil(TextFieldState(text: "ab").renderedCursorPoint)
    }

    func testTextFieldReportsCursorPositionInScreenCoordinates() async {
        let state = TextFieldState(text: "あい")
        let field = TextField(state: state)
        let rect = Rect(x: 2, y: 1, width: 6, height: 1)

        XCTAssertEqual(renderedCursorPoint(of: field, in: rect), Point(x: 6, y: 1))
    }

    func testScrolledTextFieldReportsCursorPositionInsideRect() async {
        let state = TextFieldState(text: "abcdef")
        let field = TextField(state: state)
        let rect = Rect(x: 1, y: 0, width: 4, height: 1)

        XCTAssertEqual(field.scrollOffset(forWidth: 4), 3)
        XCTAssertEqual(renderedCursorPoint(of: field, in: rect), Point(x: 4, y: 0))
    }

    func testEmptyTextFieldReportsCursorPositionAtPlaceholderStart() async {
        let state = TextFieldState()
        let field = TextField(state: state, placeholder: "ここに入力")
        let rect = Rect(x: 3, y: 2, width: 5, height: 1)

        XCTAssertEqual(renderedCursorPoint(of: field, in: rect), Point(x: 3, y: 2))
    }

    func testTextFieldReportsCursorPositionWithHiddenCursor() async {
        let state = TextFieldState(text: "ab")
        let field = TextField(state: state, showsCursor: false)
        let rect = Rect(x: 0, y: 0, width: 5, height: 1)

        XCTAssertEqual(renderedCursorPoint(of: field, in: rect), Point(x: 2, y: 0))
    }

    func testTextFieldCursorPositionFollowsCursorMovement() async {
        let state = TextFieldState(text: "abc")
        let field = TextField(state: state, showsCursor: false)
        let rect = Rect(x: 4, y: 3, width: 5, height: 1)

        state.moveToStart()
        XCTAssertEqual(renderedCursorPoint(of: field, in: rect), Point(x: 4, y: 3))

        state.moveRight()
        XCTAssertEqual(renderedCursorPoint(of: field, in: rect), Point(x: 5, y: 3))
    }

    func testTextFieldForgetsCursorPositionWhenItHasNoRoom() async {
        let state = TextFieldState(text: "ab")
        let field = TextField(state: state)

        XCTAssertNotNil(renderedCursorPoint(of: field, in: Rect(x: 0, y: 0, width: 5, height: 1)))
        XCTAssertNil(renderedCursorPoint(of: field, in: Rect(x: 0, y: 0, width: 0, height: 1)))
    }
}
