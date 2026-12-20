/// ``TerminalApp/body`` の値の ``View`` から、``RenderContext`` のメソッドか ``ViewVisitor`` に `child` 引数として渡された ``ViewList/Element`` の ``View`` を順にたどったときの、`ViewPath.Component` の並び。
///
/// - Invariant: ``RenderContext`` のメソッドに `child` 引数として渡した ``ViewList/Element`` の ``View`` の `ViewPath` は、その ``RenderContext`` の `ViewPath` と、`slot` 引数と、書いた位置（``View/id(_:)`` で作った ``View`` なら ``View/id(_:)`` の引数）だけで決まる。
///   同じ ``View`` を何度測っても、測っただけで描かなくても、描く途中で測り直しても、同じ ``View`` には同じ `ViewPath` が振られる。
///   ``ViewVisitor`` に渡した ``View`` の `ViewPath` も同じ規則で決まるので、``RenderContext`` のメソッドに渡すのと同じ引数を渡せば、同じ `ViewPath` になる。
struct ViewPath: Hashable {
    /// `ViewPath` の 1 段。
    enum Component: Hashable {
        /// ``RenderContext`` のメソッドか ``ViewVisitor/visit(_:slot:)`` に渡した `slot` 引数と、同じ `slot` 引数とともに渡した ``ViewList/Element`` の ``View`` どうしを区別する `ViewPath.ElementKey`。
        case element(slot: Int, key: ElementKey)
    }

    /// 同じ `slot` 引数とともに渡した ``ViewList/Element`` の ``View`` どうしを区別する値。
    enum ElementKey: Hashable {
        /// ``ViewBuilder`` のクロージャで ``View`` を書いた位置。
        case position([Int])
        /// ``View/id(_:)`` の引数。
        case id(AnyHashable)
    }

    /// `ViewPath.root` から順に並べた `ViewPath.Component`。
    private var components: [Component]

    /// `ViewPath.Component` を 1 つも持たない `ViewPath`。
    ///
    /// `ViewGraph.renderFrame(_:into:ambiguousWidth:beforeRender:)` の `view` 引数と、``RenderContext/init(screen:ambiguousWidth:)`` で作った ``RenderContext`` を受け取る ``View`` に使う。
    static var root: ViewPath { ViewPath(components: []) }

    /// 末尾に `component` を足した `ViewPath` を返す。
    ///
    /// - Parameters:
    ///   - component: 末尾に足す `ViewPath.Component`。
    /// - Returns: この `ViewPath` の末尾に `component` を足した `ViewPath`。
    func appending(_ component: Component) -> ViewPath {
        ViewPath(components: components + [component])
    }

    /// 末尾に、`element` の ``View`` を区別する `ViewPath.Component` を足した `ViewPath` を返す。
    ///
    /// - Parameters:
    ///   - element: ``RenderContext`` のメソッドか ``ViewVisitor/visit(_:slot:)`` に渡す ``ViewList/Element``。
    ///   - slot: `element` とともに渡す `slot` 引数。
    /// - Returns: `slot` と、`element` の ``View`` が ``View/id(_:)`` で作った ``View`` なら ``View/id(_:)`` の引数を、そうでなければ書いた位置を `.element(slot:key:)` として、末尾に足した `ViewPath`。
    @MainActor
    func appending(_ element: ViewList.Element, slot: Int) -> ViewPath {
        if let identified = element.view as? any ExplicitlyIdentified {
            // `slot` を捨てて `View.id(_:)` の引数だけで区別したくなるが、そうすると別のプロパティで受け取った `View` に同じ `View.id(_:)` の引数を付けたとき、2 つが同じ `ViewNode` を共有する。
            return appending(.element(slot: slot, key: .id(identified.identityKey)))
        }
        return appending(.element(slot: slot, key: .position(element.position)))
    }

    /// `other` がこの `ViewPath` で始まるかを返す。
    ///
    /// - Parameters:
    ///   - other: 調べる `ViewPath`。
    /// - Returns: `other` がこの `ViewPath` で始まるなら `true`。
    func contains(_ other: ViewPath) -> Bool {
        other.components.starts(with: components)
    }

    /// `ViewPath.Component` の数。
    var depth: Int { components.count }
}

/// 別の ``View`` の ``View/sizeThatFits(_:context:)``・``View/layoutTraits(context:)``・``View/render(into:rect:context:)`` を呼び出すために、``View`` が `context` 引数で受け取る型。
///
/// 別の ``View`` のこれらのメソッドは直接呼び出さず、その ``View`` を持つ ``ViewList/Element`` を、``RenderContext/sizeThatFits(of:slot:proposal:)``・``RenderContext/layoutTraits(of:slot:)``・``RenderContext/render(_:slot:into:rect:)`` に `child` 引数として渡して呼び出す。
/// ``ViewList/Element`` は、``ViewBuilder`` を付けたクロージャで受け取った ``ViewList`` から取り出す。
///
/// ```swift
/// struct Boxed: PrimitiveView {
///     let content: ViewList
///
///     init(@ViewBuilder content: () -> ViewList) {
///         self.content = content()
///     }
///
///     func render(into buffer: inout Buffer, rect: Rect, context: RenderContext) {
///         for child in content {
///             context.render(child, slot: 0, into: &buffer, rect: rect.inset(by: 1))
///         }
///     }
///     // sizeThatFits(_:context:) と visitChildren(_:) は省略
/// }
/// ```
///
/// - Note: `slot` は、同じ ``RenderContext`` に `child` 引数として渡す ``ViewList/Element`` を、受け取ったプロパティごとに区別する番号。同じプロパティの ``ViewList`` の要素には同じ番号を渡し、``RenderContext/sizeThatFits(of:slot:proposal:)``・``RenderContext/layoutTraits(of:slot:)``・``RenderContext/render(_:slot:into:rect:)`` と ``PrimitiveView/visitChildren(_:)`` の ``ViewVisitor/visit(_:slot:)`` で同じ番号を渡す。``ViewList`` を受け取るプロパティが 1 つだけなら、すべての要素に 0 を渡す。
/// - Warning: `slot` に、``ViewList`` の中の要素の位置を渡さない。前に置いた `if` の中の ``View`` が現れたり消えたりすると位置がずれ、後ろの ``View`` が別の ``View`` として扱われて、``State`` が初期値に戻る。
@MainActor
public struct RenderContext {
    /// この ``RenderContext`` を受け取る ``View`` の `ViewNode`。
    let node: ViewNode

    /// `RenderContext.node` を持つ `ViewGraph`。
    let graph: ViewGraph

    /// この ``RenderContext`` を受け取る ``View`` の `ViewPath`。
    var path: ViewPath { node.path }

    /// 画面全体の矩形。
    ///
    /// ``ScreenOverlayView`` は、``ScreenOverlayView/overlay`` を ``View/render(into:rect:context:)`` の `rect` 引数の矩形ではなくこの矩形を基準に置く。
    public let screen: Rect

    /// East Asian Width が Ambiguous の文字を ``Cell`` 何個分として扱うか。
    ///
    /// - Note: `DisplayWidth` の各関数は、`ambiguous` を省くと `DisplayWidth.defaultAmbiguousWidth` で測る。文字列の幅を測るときはこの値を渡す。渡さないと、TUIKit を使う開発者が指定した扱いと測った幅が食い違い、その行の文字の ``Point/x`` がずれる。
    public let ambiguousWidth: DisplayWidth.AmbiguousWidth

    /// この ``RenderContext`` を受け取る ``View`` を内側に含む ``View`` の、`View.foregroundStyle(_: Color)`・``View/tint(_:)``・``View/background(_:)`` が決めた色。
    var colors = ViewColors()

    /// この ``RenderContext`` を受け取る ``View`` を内側に含む ``View`` のどれにも、``View/disabled(_:)`` に `true` を渡していなければ `true`。
    var isEnabled = true

    /// この ``RenderContext`` を受け取る ``View`` が描く項目。
    ///
    /// この ``View`` 自身も、この ``View`` を内側に含む ``View`` も、`RenderContext.withHitItem(_:)` で項目を決めていなければ `nil`。
    var hitItem: HitItem?

    /// ``View`` のメソッドを直接呼び出すときに渡す ``RenderContext`` を作る。
    ///
    /// - Parameters:
    ///   - screen: 画面全体の矩形。描画先の ``Buffer`` 全体を渡す。
    ///   - ambiguousWidth: ``Cell`` の数を数えるときに使う ``DisplayWidth/AmbiguousWidth``。
    /// - Precondition: `ambiguousWidth` が描画先の ``Buffer`` の ``Buffer/ambiguousWidth`` と同じ。
    ///   違うと、``View`` が測った幅と、``Buffer`` に置かれる ``Cell`` の数が食い違う。
    /// - Note: 作るたびに新しい記憶域を使う。前に作った ``RenderContext`` で辿った ``View`` とは、同じ引数の並びで渡しても同一性を共有せず、``State`` の記憶域も共有しない。
    /// - Note: この ``RenderContext`` を直接渡した ``View`` 自身の ``State`` は、記憶域に結び付かず初期値のままになる。
    ///   結び付くのは、この ``RenderContext`` のメソッドに `child` 引数として渡した ``View`` と、その先で ``RenderContext`` のメソッドに `child` 引数として渡された ``View``。
    public init(
        screen: Rect,
        ambiguousWidth: DisplayWidth.AmbiguousWidth = DisplayWidth.defaultAmbiguousWidth
    ) {
        let graph = ViewGraph()
        self.init(
            node: graph.node(at: .root, viewType: nil),
            graph: graph,
            screen: screen,
            ambiguousWidth: ambiguousWidth
        )
    }

    /// `ViewNode` を指定して ``RenderContext`` を作る。
    ///
    /// - Parameters:
    ///   - node: この ``RenderContext`` を `context` 引数で受け取る ``View`` の `ViewNode`。
    ///   - graph: `node` を持つ `ViewGraph`。
    ///   - screen: 画面全体の矩形。
    ///   - ambiguousWidth: ``Cell`` の数を数えるときに使う ``DisplayWidth/AmbiguousWidth``。
    ///   - colors: `node` の ``View`` を内側に含む ``View`` が決めた色。
    ///   - isEnabled: `node` の ``View`` を内側に含む ``View`` のどれにも、``View/disabled(_:)`` に `true` を渡していなければ `true`。
    ///   - hitItem: `node` の ``View`` が描く項目。項目を描かなければ `nil`。
    init(
        node: ViewNode,
        graph: ViewGraph,
        screen: Rect,
        ambiguousWidth: DisplayWidth.AmbiguousWidth,
        colors: ViewColors = ViewColors(),
        isEnabled: Bool = true,
        hitItem: HitItem? = nil
    ) {
        self.node = node
        self.graph = graph
        self.screen = screen
        self.ambiguousWidth = ambiguousWidth
        self.colors = colors
        self.isEnabled = isEnabled
        self.hitItem = hitItem
    }

    /// `child` の ``View`` に渡す ``RenderContext`` を返す。
    ///
    /// - Parameters:
    ///   - child: ``RenderContext`` を `context` 引数で受け取る ``View`` を持つ ``ViewList/Element``。
    ///   - slot: 同じ ``RenderContext`` に `child` 引数として渡すほかの ``ViewList/Element`` と、`child` を区別する番号。
    /// - Returns: `child` の ``View`` の `ViewNode` を持ち、この ``RenderContext`` と同じ ``RenderContext/colors``・``RenderContext/isEnabled``・``RenderContext/hitItem`` を持つ ``RenderContext``。
    func context(for child: ViewList.Element, slot: Int) -> RenderContext {
        func make(_ view: some View) -> RenderContext {
            context(for: view, at: path.appending(child, slot: slot))
        }
        return make(child.view)
    }

    /// `ViewPath` を指定して、`child` に渡す ``RenderContext`` を返す。
    ///
    /// - Parameters:
    ///   - child: ``RenderContext`` を `context` 引数で受け取る ``View``。
    ///   - childPath: `child` の `ViewPath`。
    /// - Returns: `childPath` の `ViewNode` を持ち、この ``RenderContext`` と同じ ``RenderContext/colors``・``RenderContext/isEnabled``・``RenderContext/hitItem`` を持つ ``RenderContext``。
    /// - Postcondition: `child` の ``State`` が、`child` の `ViewNode` の記憶域へ結び付いている。
    private func context(for child: some View, at childPath: ViewPath) -> RenderContext {
        let node = graph.node(at: childPath, viewType: type(of: child))
        graph.bindState(of: child, to: node)
        return RenderContext(
            node: node,
            graph: graph,
            screen: screen,
            ambiguousWidth: ambiguousWidth,
            colors: colors,
            isEnabled: isEnabled,
            hitItem: hitItem
        )
    }

    /// ``RenderContext/colors`` だけを書き換えた ``RenderContext`` を返す。
    ///
    /// - Parameters:
    ///   - change: ``RenderContext/colors`` を書き換えるクロージャ。
    /// - Returns: `change` で書き換えた ``RenderContext/colors`` を持ち、ほかはこの ``RenderContext`` と同じ ``RenderContext``。
    func withColors(_ change: (inout ViewColors) -> Void) -> RenderContext {
        var copy = self
        change(&copy.colors)
        return copy
    }

    /// この ``RenderContext`` を受け取る ``View`` の、`index` 番目の項目を描くための ``RenderContext`` を返す。
    ///
    /// - Parameters:
    ///   - index: 描く項目の位置。
    /// - Returns: ``RenderContext/hitItem`` を `index` 番目の項目にし、ほかはこの ``RenderContext`` と同じ ``RenderContext``。
    /// - Postcondition: 戻り値と、戻り値のメソッドに `child` 引数として渡した ``View`` が `RenderContext.recordHitRegion(_:)` に渡した矩形は、`index` 番目の項目に属する。
    func withHitItem(_ index: Int) -> RenderContext {
        var copy = self
        copy.hitItem = HitItem(owner: path, index: index)
        return copy
    }

    /// この ``RenderContext`` を受け取る ``View`` がフォーカスを持てば `true`。
    var isFocused: Bool {
        graph.environment.focus?.isFocused(node) ?? false
    }

    /// ``RenderContext/isEnabled`` に合わせた、``TextField``・``ListView`` が文字を書き込む ``Style`` を返す。
    ///
    /// - Parameters:
    ///   - style: ``View/disabled(_:)`` に関係なく決めた ``Style``。
    /// - Returns: ``RenderContext/isEnabled`` が `false` なら `style` に ``TextAttributes/dim`` を足した ``Style``、`true` なら `style`。
    func controlStyle(_ style: Style) -> Style {
        isEnabled ? style : style.adding(.dim)
    }

    /// この ``RenderContext`` を受け取る ``View`` が ``Buffer`` へ書き込んだ矩形を、``InputEvent`` の `.mouse` の当たり判定に加える。
    ///
    /// - Parameters:
    ///   - rect: ``Buffer`` へ書き込んだ矩形。
    func recordHitRegion(_ rect: Rect) {
        graph.recordHitRegion(rect, path: path, item: hitItem)
    }

    /// この ``RenderContext`` を受け取る ``View`` が描いた矩形を記録し、描画の後にその矩形を読むクロージャを返す。
    ///
    /// - Parameters:
    ///   - rect: ``View/render(into:rect:context:)`` の `rect` 引数で受け取った矩形。
    /// - Returns: `rect` を返すクロージャ。次の `ViewGraph.renderFrame(_:into:ambiguousWidth:beforeRender:)` の呼び出しで描き始めた後は `nil` を返す。
    func recordDrawnRect(_ rect: Rect) -> () -> Rect? {
        // `RenderContext.recordCursorPoint(_:)` と同じように `RenderContext.node` とともに記録したくなるが、`RenderContext.init(screen:ambiguousWidth:)` で作った 1 つの `RenderContext` を 2 つの `View` に渡して描くと、どちらも同じ `ViewNode` になり、後に記録した矩形が先の矩形を上書きする。
        graph.drawnRects.record(rect)
    }

    /// この ``RenderContext`` を受け取る ``TextField`` がフォーカスを持つ間に、端末エミュレータのカーソルを置く位置を記録する。
    ///
    /// - Parameters:
    ///   - point: カーソルを置く位置。
    func recordCursorPoint(_ point: Point) {
        graph.recordCursorPoint(point, of: node)
    }

    /// `child` の ``View`` の ``View/sizeThatFits(_:context:)`` の戻り値を返す。
    ///
    /// - Parameters:
    ///   - child: ``View/sizeThatFits(_:context:)`` を呼び出される ``View`` を持つ ``ViewList/Element``。
    ///   - slot: 同じ ``RenderContext`` に `child` 引数として渡すほかの ``ViewList/Element`` と、`child` を区別する番号。
    ///   - proposal: `child` の ``View`` の ``View/sizeThatFits(_:context:)`` に `proposal` 引数として渡す ``Size``。
    /// - Returns: `child` の ``View`` の ``View/sizeThatFits(_:context:)`` の戻り値。
    public func sizeThatFits(of child: ViewList.Element, slot: Int, proposal: Size) -> Size {
        func measure(_ view: some View) -> Size {
            view.sizeThatFits(proposal, context: context(for: view, at: path.appending(child, slot: slot)))
        }
        return measure(child.view)
    }

    /// `child` の ``View`` の ``LayoutTraits`` を返す。
    ///
    /// - Parameters:
    ///   - child: ``View/layoutTraits(context:)`` を呼び出される ``View`` を持つ ``ViewList/Element``。
    ///   - slot: 同じ ``RenderContext`` に `child` 引数として渡すほかの ``ViewList/Element`` と、`child` を区別する番号。
    /// - Returns: `child` の ``View`` の ``View/layoutTraits(context:)`` の戻り値。
    public func layoutTraits(of child: ViewList.Element, slot: Int) -> LayoutTraits {
        func traits(of view: some View) -> LayoutTraits {
            view.layoutTraits(context: context(for: view, at: path.appending(child, slot: slot)))
        }
        return traits(of: child.view)
    }

    /// `child` の ``View`` を描画する。
    ///
    /// - Parameters:
    ///   - child: ``View/render(into:rect:context:)`` を呼び出される ``View`` を持つ ``ViewList/Element``。
    ///   - slot: 同じ ``RenderContext`` に `child` 引数として渡すほかの ``ViewList/Element`` と、`child` を区別する番号。
    ///   - buffer: 描画先の ``Buffer``。
    ///   - rect: `child` の ``View`` を描画する矩形。
    public func render(_ child: ViewList.Element, slot: Int, into buffer: inout Buffer, rect: Rect) {
        func draw(_ view: some View, into buffer: inout Buffer) {
            view.render(into: &buffer, rect: rect, context: context(for: view, at: path.appending(child, slot: slot)))
        }
        draw(child.view, into: &buffer)
    }
}
