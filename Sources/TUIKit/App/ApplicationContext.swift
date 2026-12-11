import Observation

/// ``Application`` が持ち、`ViewGraph` と `FocusController` と `HoverController` と `ApplicationActions` をまとめるクラス。
@MainActor
final class ApplicationContext {
    /// `ViewNode` を `ViewPath` ごとに保持する `ViewGraph`。
    let graph = ViewGraph()

    /// フォーカスを保持する `FocusController`。
    let focus = FocusController()

    /// `MouseEvent` が届くたびにマウスポインタが上にある ``View`` を決める `HoverController`。
    let hover = HoverController()

    /// ``EnvironmentValues`` の操作を呼び出したときに実行する処理を持つ `ApplicationActions`。
    let actions = ApplicationActions()

    /// `ApplicationContext` を作る。
    init() {
        graph.environment.focus = focus
        graph.environment.actions = actions
    }

    /// フォーカスを持つ ``TextField`` が直前の描画で示した、端末エミュレータのカーソルの位置。描画されなかったか、フォーカスを持つ ``TextField`` が無ければ `nil`。
    var cursorPosition: Point? {
        focus.cursorPosition(in: graph.cursorPoints)
    }

    /// `makeView` が返す ``View`` を `ViewPath.root` に置いて `Application.draw()` の 1 回分を描き、`present` に渡す。
    ///
    /// - Parameters:
    ///   - makeView: ``TerminalApp/body`` の値の ``View`` を返すクロージャ。描くたびに呼び出す。
    ///   - buffer: 描画先の ``Buffer``。画面全体として扱い、描く前に空にする。
    ///   - ambiguousWidth: ``Cell`` の数を数えるときに使う ``DisplayWidth/AmbiguousWidth``。
    ///   - present: 描き終えた ``Buffer`` を受け取るクロージャ。
    /// - Returns: ``View/onChange(of:_:)`` が値の変化を見つけたときに呼び出すクロージャ。見つけた順に並ぶ。
    /// - Postcondition: たどった後にフォーカスが変わったら、もう 1 回描いて `present` に渡している。そのもう 1 回では、さらには描かない。
    /// - Postcondition: ``View/task(_:)`` で作った ``View`` のうち、初めてたどったものの `Task` を始めている。
    /// - Note: 戻り値のクロージャは呼び出さない。呼び出し側が、描き終えた後に呼び出す。
    func draw<V: View>(
        _ makeView: () -> V,
        into buffer: inout Buffer,
        ambiguousWidth: DisplayWidth.AmbiguousWidth,
        present: (Buffer) -> Void
    ) -> [@MainActor () -> Void] {
        actions.isDrawing = true
        defer { actions.isDrawing = false }
        var changeActions: [@MainActor () -> Void] = []
        var allowsFollowUp = true
        while true {
            buffer.clear()
            // 使っていない値に見えても、読むのをやめてはいけない。`View.task(_:)` のクロージャで `@FocusState` を付けたプロパティへ代入してもループが起きず、移したフォーカスが、次に `InputEvent` が届くまで画面に出ない。
            _ = focus.assignmentCount.value
            var focusChanged = false
            graph.renderFrame(makeView(), into: &buffer, ambiguousWidth: ambiguousWidth) { visited in
                for visitedView in visited {
                    if let observing = visitedView.view as? any ChangeObservingViewProtocol,
                       let action = observing.detectChange(in: visitedView.node) {
                        changeActions.append(action)
                    }
                    (visitedView.view as? any TaskStartingView)?.startTaskIfNeeded(in: visitedView.node)
                }
                focusChanged = focus.decideFocus(visiting: visited)
                hover.collect(visited, index: focus.index)
            }
            present(buffer)
            guard allowsFollowUp, focusChanged else { return changeActions }
            allowsFollowUp = false
        }
    }

    /// `event` を `FocusController.deliver(_:)` へ渡す。
    ///
    /// - Parameters:
    ///   - event: 渡す `KeyEvent`。
    /// - Returns: `FocusController.deliver(_:)` の戻り値。
    func deliver(_ event: KeyEvent) -> EventResult? {
        focus.deliver(event)
    }

    /// `.paste` を `FocusController.deliverPaste(_:)` へ渡す。
    ///
    /// - Parameters:
    ///   - event: 渡す `.paste`。
    /// - Returns: `FocusController.deliverPaste(_:)` の戻り値。
    func deliverPaste(_ event: InputEvent) -> Bool {
        focus.deliverPaste(event)
    }

    /// `event` の位置でマウスポインタが上にある ``View`` を `HoverController.movePointer(to:hitRegions:)` で決め直してから、`event` を、直前の描画で ``Buffer`` へ書き込んだ ``View`` の矩形とともに `FocusController.deliver(_:hitRegions:)` へ渡す。
    ///
    /// - Parameters:
    ///   - event: 渡す `MouseEvent`。
    /// - Returns: `FocusController.deliver(_:hitRegions:)` の戻り値。
    func deliver(_ event: MouseEvent) -> Bool {
        hover.movePointer(to: event.position, hitRegions: graph.hitRegions)
        return focus.deliver(event, hitRegions: graph.hitRegions)
    }
}

/// フォーカスを保持し、``InputEvent`` を ``View`` へ渡すクラス。
///
/// フォーカスは、描画より前にたどった ``View`` の一覧から決める。
@MainActor
final class FocusController: FocusProviding {
    /// フォーカスを持つ ``View`` の `ViewNode.id`。どの ``View`` もフォーカスを持たなければ `nil`。
    private(set) var focusedNodeID: Int?

    /// `@FocusState` を付けたプロパティへの `nil`（`Bool` なら `false`）の代入でフォーカスを外した後なら `true`。
    private var isFocusRemovedByAssignment = false

    /// 移す先が一覧に無かったために保留している、`@FocusState` を付けたプロパティへの代入。
    private var pendingAssignment: FocusAssignment?

    /// ``View/sheet(isPresented:content:)`` の `content:` を表示する直前のフォーカスの状態。`content:` を表示している ``SheetView`` の `ViewNode.id` ごとに持つ。
    private var savedFocusBeforeSheets: [Int: SavedFocus] = [:]

    /// 直前にたどった ``View`` の一覧から作った `FocusIndex`。
    private(set) var index = FocusIndex()

    /// `@FocusState` を付けたプロパティへ代入された回数。
    let assignmentCount = AssignmentCount()

    /// 左ボタンの押下を受け取り、解放をまだ受け取っていない ``View/onTapGesture(perform:)`` の `ViewNode.id`。
    private var pressedTapNodeID: Int?

    /// ``View/onKeyPress(_:action:)`` のクロージャを 1 つ呼び出すたびに呼び出し、`true` を返したら残りのクロージャを呼び出さずに戻るクロージャ。
    var stopsDelivering: @MainActor () -> Bool = { false }

    /// `FocusController` を作る。
    init() {}

    /// たどった ``View`` の一覧から `FocusController.index` を作り直し、フォーカスを決める。
    ///
    /// - Parameters:
    ///   - visited: 描画より前にたどった順に並べた `VisitedView`。
    /// - Returns: フォーカスを持つ ``View`` が変わったら `true`。
    func decideFocus(visiting visited: [ViewGraph.VisitedView]) -> Bool {
        let previousIndex = index
        index = FocusIndex(visited)

        let previousFocus = focusedNodeID

        let closedSheets = previousIndex.presentedSheets.subtracting(index.presentedSheets)
        let openedSheets = index.presentedSheets.subtracting(previousIndex.presentedSheets)
        for sheet in closedSheets.sorted() {
            guard let saved = savedFocusBeforeSheets.removeValue(forKey: sheet) else { continue }
            restore(saved)
        }
        for sheet in openedSheets.sorted() {
            savedFocusBeforeSheets[sheet] = SavedFocus(
                focusedNodeID: focusedNodeID,
                isFocusRemovedByAssignment: isFocusRemovedByAssignment
            )
            focusedNodeID = index.firstAcceptingTarget?.nodeID
            isFocusRemovedByAssignment = false
        }

        if let assignment = pendingAssignment {
            pendingAssignment = nil
            if let target = index.target(for: assignment) {
                focus(target.nodeID)
            }
        }

        if let focused = focusedNodeID, !index.isAcceptingTarget(focused) {
            focusedNodeID = index.firstAcceptingTarget?.nodeID
        }

        if focusedNodeID == nil, !isFocusRemovedByAssignment {
            focusedNodeID = index.firstAcceptingTarget?.nodeID
        }

        return focusedNodeID != previousFocus
    }

    /// ``View/sheet(isPresented:content:)`` の `content:` を表示する直前の状態へ戻す。
    ///
    /// - Parameters:
    ///   - saved: 戻す状態。
    private func restore(_ saved: SavedFocus) {
        isFocusRemovedByAssignment = saved.isFocusRemovedByAssignment
        guard let savedNodeID = saved.focusedNodeID else {
            focusedNodeID = nil
            return
        }
        focusedNodeID = index.isAcceptingTarget(savedNodeID) ? savedNodeID : index.firstAcceptingTarget?.nodeID
    }

    /// フォーカスを `nodeID` の ``View`` へ移す。
    ///
    /// - Parameters:
    ///   - nodeID: フォーカスを移す先の `ViewNode.id`。
    private func focus(_ nodeID: Int) {
        focusedNodeID = nodeID
        isFocusRemovedByAssignment = false
    }

    // MARK: - FocusProviding

    /// `node` の ``View`` がフォーカスを持つかを返す。
    ///
    /// - Parameters:
    ///   - node: 調べる ``View`` の `ViewNode`。
    /// - Returns: フォーカスを持てば `true`。
    func isFocused(_ node: ViewNode) -> Bool {
        focusedNodeID == node.id
    }

    /// フォーカスを持つ ``TextField`` が示した、端末エミュレータのカーソルの位置を返す。
    ///
    /// - Parameters:
    ///   - cursorPoints: 直前の描画で、描画された ``TextField`` が示した位置。`ViewNode.id` ごとに持つ。
    /// - Returns: フォーカスを持つ ``TextField`` の位置。描画されなかったか、フォーカスを持つ ``TextField`` が無ければ `nil`。
    func cursorPosition(in cursorPoints: [Int: Point]) -> Point? {
        guard let focusedNodeID else { return nil }
        return cursorPoints[focusedNodeID]
    }

    /// `storage` に結び付いた ``View`` のうち、フォーカスを持つものの値を返す。
    ///
    /// - Parameters:
    ///   - storage: `@FocusState` を付けたプロパティの記憶域。
    /// - Returns: フォーカスを持つ ``View`` に `storage` が結び付いていれば、その ``View/focused(_:equals:)`` の `equals:` 引数の値（``View/focused(_:)`` なら `true`）。結び付いていなければ `nil`。
    func focusedValue(of storage: any AnyFocusStateStorage) -> AnyHashable? {
        guard let focusedNodeID else { return nil }
        return index.bindings
            .first { $0.storage === storage && index.binding($0, matches: focusedNodeID) }?
            .value
    }

    /// `@FocusState` を付けたプロパティへの代入を、フォーカスへ反映する。
    ///
    /// - Parameters:
    ///   - value: 代入された値。`nil`（`Bool` なら `false`）が代入されたなら `nil`。
    ///   - storage: 代入された `@FocusState` を付けたプロパティの記憶域。
    /// - Postcondition: 移す先が直前にたどった一覧に無ければ、代入を保留し、次の `Application.draw()` の 1 回で、描画より前に 1 回だけ試みる。それより前に保留していた代入は捨てる。
    func assign(_ value: AnyHashable?, to storage: any AnyFocusStateStorage) {
        assignmentCount.increment()
        pendingAssignment = nil
        guard let value else {
            if focusedValue(of: storage) != nil {
                focusedNodeID = nil
                isFocusRemovedByAssignment = true
            }
            return
        }

        let assignment = FocusAssignment(storage: storage, value: value)
        if let target = index.target(for: assignment) {
            focus(target.nodeID)
        } else {
            pendingAssignment = assignment
        }
    }

    // MARK: - InputEvent を渡す

    /// `event` を、フォーカスを持つ ``View``、それを内側に含む ``View`` の ``View/onKeyPress(_:action:)`` のクロージャ、Tab・Shift+Tab によるフォーカスの移動の順に渡す。
    ///
    /// - Parameters:
    ///   - event: 渡す `KeyEvent`。
    /// - Returns: どれかが処理したら `.handled`。`FocusController.stopsDelivering` が `true` を返して途中で戻ったら `.ignored`。どれも処理しなければ `nil`。
    func deliver(_ event: KeyEvent) -> EventResult? {
        if let target = focusedTarget {
            if target.handle(.key(event)) { return .handled }

            let handlers = index.keyPressHandlers
                .filter { $0.acceptsInput && $0.path.contains(target.path) && $0.accepts(event) }
                .sorted { $0.path.depth > $1.path.depth }
            for handler in handlers {
                let result = handler.action()
                if result != .ignored || stopsDelivering() { return result }
            }
        }

        if event.modifiers.isEmpty, event.key == .tab || event.key == .backTab {
            if moveFocus(forward: event.key == .tab) { return .handled }
        }
        return nil
    }

    /// `.paste` を、フォーカスを持つ ``View`` へ渡す。
    ///
    /// - Parameters:
    ///   - event: 渡す `.paste`。
    /// - Returns: フォーカスを持つ ``View`` が処理したら `true`。
    func deliverPaste(_ event: InputEvent) -> Bool {
        focusedTarget?.handle(event) ?? false
    }

    /// `event` を、その位置でいちばん手前に ``Buffer`` へ書き込んだ ``View`` か、それを内側に含む ``View`` のうち、最も内側にあるフォーカスを受け取る ``View`` へ渡す。そこが処理しなければ、最も内側にある ``View/onTapGesture(perform:)`` へ渡す。
    ///
    /// - Parameters:
    ///   - event: 渡す `MouseEvent`。
    ///   - hitRegions: 直前の描画で ``View`` が ``Buffer`` へ書き込んだ矩形。書き込んだ順に並ぶ。
    /// - Returns: 渡した ``View`` が処理したら `true`。左ボタンの押下を ``View/onTapGesture(perform:)`` が受け取ったときと、その押下に続く左ボタンの解放も `true`。渡す先が無ければ `false`。
    /// - Postcondition: `event` がボタンの押下で、渡す先のフォーカスを受け取る ``View`` があれば、渡す前にフォーカスをそこへ移している。
    /// - Postcondition: その位置でいちばん手前に書き込んだ ``View`` が `FocusIndex.acceptsInput(at:)` で `false` になるなら、どの ``View`` にも渡さず、その下に書き込んだ ``View`` にも渡さず、フォーカスも変えない。
    /// - Postcondition: 左ボタンの解放で、押下を受け取った ``View/onTapGesture(perform:)`` がその位置で最も内側にあるときだけ、そのクロージャを呼び出している。
    func deliver(_ event: MouseEvent, hitRegions: [HitRegion]) -> Bool {
        let region = hitRegions.last { $0.rect.contains(event.position) }
        let acceptedPath = region.flatMap { index.acceptsInput(at: $0.path) ? $0.path : nil }

        if event.button == .left, event.action == .release, let pressedNodeID = pressedTapNodeID {
            pressedTapNodeID = nil
            if let path = acceptedPath, let handler = innermostTapHandler(containing: path), handler.nodeID == pressedNodeID {
                handler.action()
            }
            return true
        }
        if event.action == .press { pressedTapNodeID = nil }

        guard let path = acceptedPath else { return false }
        if let target = index.targets
            .filter({ $0.acceptsInput && $0.path.contains(path) })
            .max(by: { $0.path.depth < $1.path.depth }) {
            if event.action == .press {
                pendingAssignment = nil
                focus(target.nodeID)
            }
            if target.handle(.mouse(event)) { return true }
        }

        guard event.button == .left, event.action == .press, let handler = innermostTapHandler(containing: path) else {
            return false
        }
        pressedTapNodeID = handler.nodeID
        return true
    }

    /// `path` の ``View`` か、それを内側に含む ``View`` のうち、最も内側にある ``View/onTapGesture(perform:)`` を返す。
    ///
    /// - Parameters:
    ///   - path: いちばん手前に ``Buffer`` へ書き込んだ ``View`` の `ViewPath`。
    /// - Returns: 最も内側にある ``View/onTapGesture(perform:)``。無ければ `nil`。
    private func innermostTapHandler(containing path: ViewPath) -> TapHandler? {
        index.tapHandlers
            .filter { $0.path.contains(path) }
            .max { $0.path.depth < $1.path.depth }
    }

    /// フォーカスを持ち、`FocusTarget.acceptsInput` が `true` の ``View`` の `FocusTarget`。
    private var focusedTarget: FocusTarget? {
        guard let focusedNodeID else { return nil }
        return index.targets.first { $0.nodeID == focusedNodeID && $0.acceptsInput }
    }

    /// フォーカスを受け取る ``View`` の間で、たどった順にフォーカスを移す。
    ///
    /// - Parameters:
    ///   - forward: たどった順の後ろへ移すなら `true`、前へ移すなら `false`。
    /// - Returns: フォーカスを受け取る ``View`` が 1 つも無ければ `false`。
    private func moveFocus(forward: Bool) -> Bool {
        let targets = index.targets.filter(\.acceptsInput)
        guard !targets.isEmpty else { return false }
        let next: Int
        if let current = targets.firstIndex(where: { $0.nodeID == focusedNodeID }) {
            next = (current + (forward ? 1 : targets.count - 1)) % targets.count
        } else {
            next = forward ? 0 : targets.count - 1
        }
        pendingAssignment = nil
        focus(targets[next].nodeID)
        return true
    }
}

/// `@FocusState` を付けたプロパティへ代入された回数を、`Observation` に知らせるクラス。
@MainActor
@Observable
final class AssignmentCount {
    /// 代入された回数。
    private(set) var value = 0

    /// 代入された回数を 1 つ増やす。
    func increment() {
        value += 1
    }
}

/// `@FocusState` を付けたプロパティへの代入 1 回分。
@MainActor
struct FocusAssignment {
    /// 代入された `@FocusState` を付けたプロパティの記憶域。
    let storage: any AnyFocusStateStorage
    /// 代入された値。
    let value: AnyHashable
}

/// ``View/sheet(isPresented:content:)`` の `content:` を表示する直前のフォーカスの状態。
struct SavedFocus {
    /// フォーカスを持っていた ``View`` の `ViewNode.id`。
    let focusedNodeID: Int?
    /// `@FocusState` を付けたプロパティへの代入でフォーカスを外した後だったなら `true`。
    let isFocusRemovedByAssignment: Bool
}

/// たどった ``View`` の一覧のうち、フォーカスと ``InputEvent`` を渡す先を決めるのに使うもの。
@MainActor
struct FocusIndex {
    /// フォーカスを受け取る ``View``。たどった順に並ぶ。
    private(set) var targets: [FocusTarget] = []
    /// ``View/focused(_:equals:)``・``View/focused(_:)`` の結び付き。たどった順に並ぶ。
    private(set) var bindings: [FocusBinding] = []
    /// ``View/onKeyPress(_:action:)`` のクロージャ。
    private(set) var keyPressHandlers: [KeyPressHandler] = []
    /// ``View/onTapGesture(perform:)`` のクロージャ。
    private(set) var tapHandlers: [TapHandler] = []
    /// `content:` を表示している ``SheetView`` の `ViewNode.id`。
    private(set) var presentedSheets: Set<Int> = []
    /// `FocusIndex.acceptsInput(at:)` が `false` を返す ``View`` の `ViewPath` が始まる `ViewPath`。``View/disabled(_:)`` に `true` を渡した ``DisabledView`` の `ViewPath` と、`content:` を表示している ``SheetView`` の後ろにある ``View`` の `ViewPath`。
    private var blockedPaths: [ViewPath] = []

    /// 空の `FocusIndex` を作る。
    init() {}

    /// たどった ``View`` の一覧から `FocusIndex` を作る。
    ///
    /// - Parameters:
    ///   - visited: たどった順に並べた `VisitedView`。
    init(_ visited: [ViewGraph.VisitedView]) {
        for visitedView in visited {
            let view = visitedView.view
            let node = visitedView.node
            if let disabling = view as? any DisablingView, disabling.disablesContent {
                blockedPaths.append(node.path)
            }
            let acceptsInput = acceptsInput(at: node.path)

            if let sheet = view as? any SheetPresentingView, sheet.isPresentingSheet {
                presentedSheets.insert(node.id)
                blockedPaths.append(sheet.pathBehindSheet(from: node.path))
            }
            if let focusable = view as? any FocusableView {
                targets.append(FocusTarget(
                    nodeID: node.id,
                    path: node.path,
                    acceptsInput: acceptsInput,
                    handle: { focusable.handleFocusedEvent($0) }
                ))
            }
            if let focused = view as? any FocusBindingView, let storage = focused.focusStorage {
                bindings.append(FocusBinding(
                    path: node.path,
                    storage: storage,
                    value: focused.focusValue,
                    matchesAnyDescendant: focused.matchesAnyDescendant
                ))
            }
            if let handler = view as? any KeyPressHandlingView {
                keyPressHandlers.append(KeyPressHandler(
                    path: node.path,
                    key: handler.handledKey,
                    acceptsInput: acceptsInput,
                    action: handler.keyAction
                ))
            }
            if let handler = view as? any TapHandlingView {
                tapHandlers.append(TapHandler(nodeID: node.id, path: node.path, action: handler.tapAction))
            }
        }
    }

    /// `FocusTarget.acceptsInput` が `true` の、フォーカスを受け取る ``View`` のうち、たどった順で先頭のもの。
    var firstAcceptingTarget: FocusTarget? {
        targets.first(where: \.acceptsInput)
    }

    /// `nodeID` の ``View`` が、`FocusTarget.acceptsInput` が `true` の、フォーカスを受け取る ``View`` かを返す。
    ///
    /// - Parameters:
    ///   - nodeID: 調べる `ViewNode.id`。
    /// - Returns: そうなら `true`。
    func isAcceptingTarget(_ nodeID: Int) -> Bool {
        targets.contains { $0.nodeID == nodeID && $0.acceptsInput }
    }

    /// `path` の ``View`` へ ``InputEvent`` を渡してよいかを返す。
    ///
    /// - Parameters:
    ///   - path: 調べる ``View`` の `ViewPath`。
    /// - Returns: ``View/disabled(_:)`` に `true` を渡した ``View`` の内側にも、``View/sheet(isPresented:content:)`` の `content:` の後ろにも無ければ `true`。
    func acceptsInput(at path: ViewPath) -> Bool {
        !blockedPaths.contains { $0.contains(path) }
    }

    /// `binding` が、`nodeID` の ``View`` がフォーカスを持つときに当てはまるかを返す。
    ///
    /// - Parameters:
    ///   - binding: 調べる `FocusBinding`。
    ///   - nodeID: フォーカスを持つ ``View`` の `ViewNode.id`。
    /// - Returns: `binding` が ``View/focused(_:equals:)`` のものなら、その内側で、`FocusTarget.acceptsInput` が `true` の、たどった順で先頭のフォーカスを受け取る ``View`` が `nodeID` のとき `true`。``View/focused(_:)`` のものなら、内側のどれかが `nodeID` のとき `true`。
    func binding(_ binding: FocusBinding, matches nodeID: Int) -> Bool {
        if binding.matchesAnyDescendant {
            return targets.contains { $0.nodeID == nodeID && binding.path.contains($0.path) }
        }
        // `FocusTarget.acceptsInput` で絞らずに先頭を取りたくなるが、`FocusIndex.target(for:)` は絞った先頭へフォーカスを移すので、内側の先頭が `View.disabled(_:)` の内側にあると、代入で移したフォーカスがプロパティの値に表れず `nil` になる。
        return targets.first { $0.acceptsInput && binding.path.contains($0.path) }?.nodeID == nodeID
    }

    /// `assignment` の移す先を返す。
    ///
    /// - Parameters:
    ///   - assignment: `@FocusState` を付けたプロパティへの代入。
    /// - Returns: `assignment` の値を渡した ``View/focused(_:equals:)``・``View/focused(_:)`` の内側で、たどった順で先頭の、`FocusTarget.acceptsInput` が `true` のフォーカスを受け取る ``View``。無ければ `nil`。
    func target(for assignment: FocusAssignment) -> FocusTarget? {
        for binding in bindings where binding.storage === assignment.storage && binding.value == assignment.value {
            if let target = targets.first(where: { $0.acceptsInput && binding.path.contains($0.path) }) {
                return target
            }
        }
        return nil
    }
}

/// フォーカスを受け取る ``View`` 1 つ分。
@MainActor
struct FocusTarget {
    /// ``View`` の `ViewNode.id`。
    let nodeID: Int
    /// ``View`` の `ViewPath`。
    let path: ViewPath
    /// ``View/disabled(_:)`` に `true` を渡した ``View`` の内側にも、``View/sheet(isPresented:content:)`` の `content:` の後ろにも無ければ `true`。
    let acceptsInput: Bool
    /// ``InputEvent`` を受け取り、処理したら `true` を返すクロージャ。
    let handle: @MainActor (InputEvent) -> Bool
}

/// ``View/onKeyPress(_:action:)`` 1 つ分。
@MainActor
struct KeyPressHandler {
    /// ``View/onKeyPress(_:action:)`` の戻り値の ``View`` の `ViewPath`。
    let path: ViewPath
    /// ``View/onKeyPress(_:action:)`` に渡された ``Key``。
    let key: Key
    /// ``View/disabled(_:)`` に `true` を渡した ``View`` の内側にも、``View/sheet(isPresented:content:)`` の `content:` の後ろにも無ければ `true`。
    let acceptsInput: Bool
    /// ``View/onKeyPress(_:action:)`` に渡されたクロージャ。
    let action: @MainActor () -> EventResult

    /// `event` で `KeyPressHandler.action` を呼び出すかを返す。
    ///
    /// - Parameters:
    ///   - event: 調べる `KeyEvent`。
    /// - Returns: `event` の ``Key`` が `KeyPressHandler.key` と同じで、修飾キーが無ければ `true`。文字のキーは、Shift だけが付いていても `true`。
    func accepts(_ event: KeyEvent) -> Bool {
        guard event.key == key else { return false }
        if case .character = key { return event.modifiers.isEmpty || event.modifiers == .shift }
        return event.modifiers.isEmpty
    }
}

/// ``View/onTapGesture(perform:)`` 1 つ分。
@MainActor
struct TapHandler {
    /// ``View/onTapGesture(perform:)`` の戻り値の ``View`` の `ViewNode.id`。
    let nodeID: Int
    /// ``View/onTapGesture(perform:)`` の戻り値の ``View`` の `ViewPath`。
    let path: ViewPath
    /// ``View/onTapGesture(perform:)`` に渡されたクロージャ。
    let action: @MainActor () -> Void
}

/// ``View/focused(_:equals:)``・``View/focused(_:)`` 1 つ分。
@MainActor
struct FocusBinding {
    /// ``View/focused(_:equals:)``・``View/focused(_:)`` の戻り値の ``View`` の `ViewPath`。
    let path: ViewPath
    /// 結び付いた `@FocusState` を付けたプロパティの記憶域。
    let storage: any AnyFocusStateStorage
    /// フォーカスがあるときの `@FocusState` を付けたプロパティの値。
    let value: AnyHashable
    /// ``View/focused(_:)`` のものなら `true`。内側のどの ``View`` がフォーカスを持っても当てはまる。
    let matchesAnyDescendant: Bool
}

/// フォーカスを受け取る ``View``（``TextField``・``ListView``）が、たどったときに `FocusController` へ示すもの。
@MainActor
protocol FocusableView {
    /// フォーカスを持つ間に ``InputEvent`` を受け取る。
    ///
    /// - Parameters:
    ///   - event: 受け取る ``InputEvent``。
    /// - Returns: 処理したら `true`。
    func handleFocusedEvent(_ event: InputEvent) -> Bool
}

extension TextField: FocusableView {
    /// フォーカスを持つ間に ``InputEvent`` を ``TextFieldState/handle(_:)`` へ渡す。
    ///
    /// - Parameters:
    ///   - event: 受け取る ``InputEvent``。
    /// - Returns: ``TextFieldState/handle(_:)`` の戻り値。
    func handleFocusedEvent(_ event: InputEvent) -> Bool {
        state.handle(event)
    }
}

extension ListView: FocusableView {
    /// フォーカスを持つ間に ``InputEvent`` を ``ListState/handle(_:)`` へ渡す。
    ///
    /// - Parameters:
    ///   - event: 受け取る ``InputEvent``。
    /// - Returns: ``ListState/handle(_:)`` の戻り値。
    func handleFocusedEvent(_ event: InputEvent) -> Bool {
        state.handle(event)
    }
}
