import Observation

/// 選択位置とスクロール位置を扱う、``ListView`` が使うクラス。
///
/// 選択位置は自分で持つか、`ListView(items:selection:state:style:selectedStyle:selectionMarker:marginMarker:)` に ``Binding`` で渡すプロパティを読み書きする。スクロール位置（``ListState/scrollOffset``）はどちらの場合もここに置く。
@MainActor
@Observable
public final class ListState {
    private var ownedSelection: Int = 0
    private var selectionBinding: Binding<Int>?

    /// 選択している項目の位置。
    ///
    /// - Note: ``Binding`` で渡すプロパティの値が項目の範囲を外れていれば、端へ丸めた値を返す。
    ///   丸めた値は書き戻さない。書き戻すのは選択を動かす操作をしたときだけ。
    public var selectedIndex: Int {
        let raw = selectionBinding?.wrappedValue ?? ownedSelection
        guard itemCount > 0 else { return 0 }
        return min(max(0, raw), itemCount - 1)
    }

    /// 直前の描画で、この ``ListState`` を渡した ``ListView`` が描いた矩形を返すクロージャ。
    ///
    /// まだ描画していないか、直前の描画でその ``ListView`` が描かれなかったら、`nil` を返す。
    @ObservationIgnored private var drawnRect: () -> Rect? = { nil }
    /// ``ListState/scrollOffset`` を最後に選択へ合わせたときの、選択位置と一度に表示できた行数。
    ///
    /// まだ一度も合わせていないか、``ListView`` が描かれていない間に、選択を動かす操作をしたか項目の総数が変わったら `nil`。
    private var followed: (selection: Int, rows: Int)?
    /// 表示の先頭にある項目の位置。
    ///
    /// - Note: ``ListState/select(_:)`` などで選択を動かすと、直前の描画の行数で、選択している項目が見える位置へ動く。まだ描画していないか、直前の描画で描かれなかったら、次に描かれたときに動く。
    /// - Invariant: 項目があれば項目の範囲に収まり、項目が無ければ 0。
    public private(set) var scrollOffset: Int = 0
    /// ホイール 1 回で動かす行数。
    public var wheelScrollRows: Int = 2

    /// 項目の総数。`ListView` の初期化時に更新される。
    public var itemCount: Int {
        didSet {
            // 同じ値の代入で表示位置を選択へ戻してはいけない。
            // `ListView` は `Application.draw()` のたびに作られ、同じ項目数が入り直すので、ホイールで動かした表示位置が次の `Application.draw()` で消える。
            guard itemCount != oldValue else { return }
            scrollOffset = clampedScrollOffset(scrollOffset, visibleRows: drawnRows ?? 1)
            followSelection()
        }
    }

    /// 項目数を指定して ``ListState`` を作る。
    ///
    /// - Parameters:
    ///   - itemCount: 項目の総数。
    public init(itemCount: Int = 0) {
        self.itemCount = itemCount
    }

    /// 選択位置の読み書きを `selection` へ向ける。
    ///
    /// - Parameters:
    ///   - selection: 選択位置を持つプロパティを読み書きする ``Binding``。
    func bind(_ selection: Binding<Int>) {
        selectionBinding = selection
    }

    /// 選択位置を書き換える。
    ///
    /// - Parameters:
    ///   - index: 新しい選択位置。範囲外の値は端へ丸められる。
    private func setSelection(_ index: Int) {
        let clamped = itemCount > 0 ? min(max(0, index), itemCount - 1) : 0
        guard let selectionBinding else {
            ownedSelection = clamped
            return
        }
        // 比べずに書き戻したくなるが、端で ↑ を押したときのように選択が動かない操作でも `Binding` で渡すプロパティへ代入される。TUIKit を使う開発者が、`Binding(_:_:)` にキーパスで渡したプロパティや、`Binding(get:set:)` の `set` で代入するプロパティに `didSet` を書いていれば、値が変わらないのに `didSet` が呼び出される。
        guard selectionBinding.wrappedValue != clamped else { return }
        selectionBinding.wrappedValue = clamped
    }

    /// 指定した位置を選択する。
    ///
    /// - Parameters:
    ///   - index: 選択する位置。範囲外の値は端へ丸められる。
    public func select(_ index: Int) {
        setSelection(index)
        followSelection()
    }

    /// 選択を上へ動かす。
    ///
    /// - Parameters:
    ///   - amount: 動かす行数。
    public func moveUp(by amount: Int = 1) {
        setSelection(selectedIndex - amount)
        followSelection()
    }

    /// 選択を下へ動かす。
    ///
    /// - Parameters:
    ///   - amount: 動かす行数。
    public func moveDown(by amount: Int = 1) {
        setSelection(selectedIndex + amount)
        followSelection()
    }

    /// 選択をページ単位で上へ動かす。
    ///
    /// - Parameters:
    ///   - pages: 動かすページ数。
    /// - Note: 1 ページは、直前の描画で一度に表示できた行数。まだ描画していないか、直前の描画で描かれなかったら 1 行。
    public func moveUp(byPages pages: Int) {
        moveUp(by: pages * (drawnRows ?? 1))
    }

    /// 選択をページ単位で下へ動かす。
    ///
    /// - Parameters:
    ///   - pages: 動かすページ数。
    /// - Note: 1 ページは、直前の描画で一度に表示できた行数。まだ描画していないか、直前の描画で描かれなかったら 1 行。
    public func moveDown(byPages pages: Int) {
        moveDown(by: pages * (drawnRows ?? 1))
    }

    /// 先頭の項目を選択する。
    public func moveToStart() {
        setSelection(0)
        followSelection()
    }

    /// 末尾の項目を選択する。
    public func moveToEnd() {
        setSelection(itemCount - 1)
        followSelection()
    }

    /// 表示位置だけを動かす。選択は動かさない。
    ///
    /// - Parameters:
    ///   - amount: 動かす行数。正で下、負で上。末尾の項目より下に空いた行を作らない範囲へ丸められる。
    /// - Note: 表示できる行数は描画で決まるので、まだ描画していないか、直前の描画で描かれなかったら動かさない。
    public func scroll(by amount: Int) {
        guard let drawnRows else { return }
        settleScrollOffset(visibleRows: drawnRows)
        scrollOffset = clampedScrollOffset(scrollOffset + amount, visibleRows: drawnRows)
    }

    /// 直前の描画で一度に表示できた行数。
    ///
    /// まだ描画していないか、直前の描画で描かれなかったら `nil`。
    private var drawnRows: Int? {
        drawnRect()?.height
    }

    /// 一度に表示できる行数を読む先を、`rect` が返す矩形へ向ける。
    ///
    /// - Parameters:
    ///   - rect: 直前の描画で、この ``ListState`` を渡した ``ListView`` が描いた矩形を返すクロージャ。
    func bindDrawnRect(_ rect: @escaping () -> Rect?) {
        drawnRect = rect
    }

    /// 表示位置を、`visibleRows` 行に並べるときの位置に合わせる。
    ///
    /// - Parameters:
    ///   - visibleRows: 一度に表示できる行数。
    /// - Postcondition: ``ListState/scrollOffset`` は、末尾の項目より下に空いた行を作らない値になる。表示位置を最後に選択へ合わせてから、選択位置か項目の総数か `visibleRows` が変わっていれば、選択している項目が見える値になる。選択位置は書き換えない。
    func settleScrollOffset(visibleRows: Int) {
        if followed?.selection != selectedIndex || followed?.rows != visibleRows {
            followSelection(visibleRows: visibleRows)
        }
        scrollOffset = clampedScrollOffset(scrollOffset, visibleRows: visibleRows)
    }

    /// 直前の描画の行数で、選択している項目が見える位置まで表示位置を動かす。
    ///
    /// - Postcondition: まだ描画していないか、直前の描画で描かれなかったら、表示位置を変えず、次の `ListState.settleScrollOffset(visibleRows:)` の呼び出しで選択へ合わせ直す。
    private func followSelection() {
        guard let drawnRows else {
            followed = nil
            return
        }
        followSelection(visibleRows: drawnRows)
    }

    /// 選択している項目が見える位置まで、表示位置を動かす。
    ///
    /// - Parameters:
    ///   - visibleRows: 一度に表示できる行数。
    private func followSelection(visibleRows: Int) {
        let selection = selectedIndex
        let offset = min(max(scrollOffset, selection - visibleRows + 1), selection)
        scrollOffset = clampedScrollOffset(offset, visibleRows: visibleRows)
        followed = (selection, visibleRows)
    }

    /// `offset` を、末尾の項目より下に空いた行を作らない範囲へ丸めて返す。
    ///
    /// - Parameters:
    ///   - offset: 丸める表示位置。
    ///   - visibleRows: 一度に表示できる行数。
    /// - Returns: 0 以上 `itemCount - visibleRows` 以下に丸めた値。すべての項目を一度に表示できるなら 0。
    private func clampedScrollOffset(_ offset: Int, visibleRows: Int) -> Int {
        min(max(0, offset), max(0, itemCount - visibleRows))
    }
}

/// 選択可能なリスト。
///
/// この ``View`` を内側に含む ``View``で決めた色で描く。行の文字はプライマリレベルの色、背景は ``View/background(_:)`` で塗った色。選択行は、ティントカラーを文字色にして反転した ``Style`` で描く。
///
/// フォーカスを持つ間は、↑・↓・k・j・PageUp・PageDown・Home・End で選択を動かす。この ``View`` の上で起きた縦方向のホイールは表示位置を ``ListState/wheelScrollRows`` 行動かし、左ボタンの押下はその位置の項目を選択する。
public struct ListView: PrimitiveView {
    /// 各行に表示する文字列。
    public var items: [String]
    /// スクロール位置を持つ ``ListState``。``Binding`` を渡さずに作った場合は選択位置も持つ。
    public var state: ListState
    /// 選択行の先頭に付ける印。
    public var selectionMarker: String
    /// 非選択行の先頭に入れる字下げ。既定では `selectionMarker` と同じ幅の空白。
    public var marginMarker: String?

    /// ``Binding`` で渡すプロパティに選択位置を持たせる ``ListView`` を作る。
    ///
    /// - Parameters:
    ///   - items: 各行に表示する文字列。
    ///   - selection: 選択位置を持つプロパティを読み書きする ``Binding``。
    ///   - state: スクロール位置を持つ ``ListState``。選択位置は持たず、`selection` を読み書きする。
    ///   - selectionMarker: 選択行の先頭に付ける印。
    ///   - marginMarker: 非選択行の先頭に入れる字下げ。`nil` なら印と同じ幅の空白。
    /// - Postcondition: `state.itemCount` が `items` の個数に更新される。`state` は以後、
    ///   選択位置を `selection` から読み、選択を動かす操作の結果を `selection` へ書き戻す。
    ///   書き戻すのは `state.select(_:)` などの操作と、フォーカスを持つ間に受け取った ``InputEvent`` の処理の中だけで、描画では書き戻さない。
    public init(
        items: [String],
        selection: Binding<Int>,
        state: ListState,
        selectionMarker: String = "> ",
        marginMarker: String? = nil
    ) {
        state.bind(selection)
        self.init(
            items: items,
            state: state,
            selectionMarker: selectionMarker,
            marginMarker: marginMarker
        )
    }

    /// 選択位置も持つ ``ListState`` と項目を指定して ``ListView`` を作る。
    ///
    /// - Parameters:
    ///   - items: 各行に表示する文字列。
    ///   - state: 選択位置とスクロール位置を持つ ``ListState``。
    ///   - selectionMarker: 選択行の先頭に付ける印。
    ///   - marginMarker: 非選択行の先頭に入れる字下げ。`nil` なら印と同じ幅の空白。
    /// - Postcondition: `state.itemCount` が `items` の個数に更新される。
    public init(
        items: [String],
        state: ListState,
        selectionMarker: String = "> ",
        marginMarker: String? = nil
    ) {
        self.items = items
        self.state = state
        self.selectionMarker = selectionMarker
        self.marginMarker = marginMarker
        state.itemCount = items.count
    }

    /// ``LayoutTraits/horizontalFlex`` と ``LayoutTraits/verticalFlex`` をともに 1 にした ``LayoutTraits`` を返す。
    ///
    /// - Parameters:
    ///   - context: 別の ``View`` のメソッドを呼び出すための ``RenderContext``。
    /// - Returns: 常に ``LayoutTraits/flexible``。
    public func layoutTraits(context: RenderContext) -> LayoutTraits { .flexible }

    /// すべての項目を並べられる ``Size`` を、`proposal` の範囲で返す。
    ///
    /// - Parameters:
    ///   - proposal: ``RenderContext/sizeThatFits(of:slot:proposal:)`` の `proposal` 引数に渡された ``Size``。
    ///   - context: 文字列の幅を測るときに ``RenderContext/ambiguousWidth`` を読む ``RenderContext``。
    /// - Returns: 最も長い項目の ``Cell`` の数に ``ListView/selectionMarker`` の ``Cell`` の数を足した幅と、項目数を、それぞれ `proposal` の幅と高さで切り詰めた ``Size``。
    public func sizeThatFits(_ proposal: Size, context: RenderContext) -> Size {
        let ambiguous = context.ambiguousWidth
        let width = items.reduce(0) { max($0, DisplayWidth.width(of: $1, ambiguous: ambiguous)) }
            + DisplayWidth.width(of: selectionMarker, ambiguous: ambiguous)
        return Size(
            width: min(width, proposal.width),
            height: min(items.count, proposal.height)
        )
    }

    /// 表示範囲の項目を上から並べて描画する。
    ///
    /// - Parameters:
    ///   - buffer: 描画先の ``Buffer``。
    ///   - rect: 描画する矩形。
    ///   - context: 文字列の幅を測るときに ``RenderContext/ambiguousWidth`` を読み、行の ``Style`` を決める ``RenderContext``。
    /// - Postcondition: `state.scrollOffset` は、末尾の項目より下に空いた行を作らない値になる。表示位置を最後に選択へ合わせてから、選択位置か項目の総数か `rect` の高さが変わっていれば、選択している項目が見える値になる。
    /// - Postcondition: ``View/disabled(_:)`` に `true` を渡した ``View`` の内側なら、選択行を含むすべての行を、文字に ``TextAttributes/dim`` を足した ``Style`` で書き込む。
    public func render(into buffer: inout Buffer, rect: Rect, context: RenderContext) {
        guard !rect.isEmpty else { return }
        context.recordHitRegion(rect)

        state.bindDrawnRect(context.recordDrawnRect(rect))
        state.settleScrollOffset(visibleRows: rect.height)

        let margin = marginMarker ?? String(
            repeating: " ",
            count: DisplayWidth.width(of: selectionMarker, ambiguous: context.ambiguousWidth)
        )

        let style = context.controlStyle(context.colors.style(.hierarchical(.primary)))
        let selectedStyle = context.controlStyle(context.colors.tintStyle().adding(.reverse))

        for row in 0..<rect.height {
            let index = state.scrollOffset + row
            guard index < items.count else { break }

            let isSelected = (index == state.selectedIndex)
            let rowStyle = isSelected ? selectedStyle : style
            let prefix = isSelected ? selectionMarker : margin
            // 幅で切り詰める前に展開しないと、タブの分だけ `Cell` の数の計算がずれる。
            let line = TabExpansion.expand(prefix + items[index], ambiguous: context.ambiguousWidth)
            let y = rect.minY + row
            let rowRect = Rect(x: rect.minX, y: y, width: rect.width, height: 1)
            context.withHitItem(index).recordHitRegion(rowRect)

            // 選択行は行末まで塗って反転が途切れないようにする。
            if isSelected {
                buffer.fill(rowRect, with: Cell(character: " ", style: rowStyle))
            }
            buffer.write(
                DisplayWidth.truncate(line, to: rect.width, ambiguous: context.ambiguousWidth),
                at: Point(x: rect.minX, y: y),
                style: rowStyle,
                clippedTo: rect
            )
        }
    }

    /// ``RenderContext`` のメソッドに ``View`` を渡さないので、何もしない。
    ///
    /// - Parameters:
    ///   - visitor: 渡しうる ``View`` を受け取る ``ViewVisitor``。
    public func visitChildren(_ visitor: ViewVisitor) {}
}

extension ListView: FocusableView {
    /// フォーカスを持つ間に受け取ったキーと、この ``ListView`` の上で起きたホイールと押下で、選択か表示位置を動かす。
    ///
    /// - Parameters:
    ///   - event: 受け取る ``InputEvent``。
    ///   - item: `.mouse` の位置にある項目の位置。`.mouse` でないか、その位置に項目が無ければ `nil`。
    /// - Returns: 選択か表示位置を動かす ``InputEvent`` なら `true`。
    func handleFocusedEvent(_ event: InputEvent, item: Int?) -> Bool {
        switch event {
        case .key(let keyEvent):
            return handle(keyEvent.key)
        case .mouse(let mouseEvent):
            return handle(mouseEvent, item: item)
        case .paste, .resize, .focus:
            return false
        }
    }

    /// ↑・↓・k・j・PageUp・PageDown・Home・End で選択を動かす。
    ///
    /// - Parameters:
    ///   - key: 押された ``Key``。
    /// - Returns: 選択を動かす ``Key`` なら `true`。
    private func handle(_ key: Key) -> Bool {
        switch key {
        case .up, .character("k"):
            state.moveUp()
        case .down, .character("j"):
            state.moveDown()
        case .pageUp:
            state.moveUp(byPages: 1)
        case .pageDown:
            state.moveDown(byPages: 1)
        case .home:
            state.moveToStart()
        case .end:
            state.moveToEnd()
        default:
            return false
        }
        return true
    }

    /// 縦方向のホイールで表示位置を、左ボタンの押下で選択を動かす。
    ///
    /// - Parameters:
    ///   - event: 受け取る `MouseEvent`。
    ///   - item: `event` の位置にある項目の位置。その位置に項目が無ければ `nil`。
    /// - Returns: 縦方向のホイールか、項目の上での左ボタンの押下なら `true`。
    private func handle(_ event: MouseEvent, item: Int?) -> Bool {
        switch event.action {
        case .scrollUp, .scrollDown:
            let rows = event.action == .scrollUp ? -state.wheelScrollRows : state.wheelScrollRows
            state.scroll(by: rows)
            return true
        case .press:
            guard event.button == .left, let item else { return false }
            state.select(item)
            return true
        case .scrollLeft, .scrollRight, .release, .drag, .move:
            return false
        }
    }
}
