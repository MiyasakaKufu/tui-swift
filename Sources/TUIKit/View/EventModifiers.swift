/// ``KeyPressView/content`` の内側がフォーカスを持つ間、``KeyPressView/key`` を受け取る ``View``。``View/onKeyPress(_:action:)`` で作る。
public struct KeyPressView<Content: View>: View {
    /// ``KeyPressView/key`` を受け取る範囲の ``View``。
    public var content: Content
    /// 受け取る ``Key``。
    public var key: Key
    /// ``KeyPressView/key`` を受け取ったときに呼び出すクロージャ。
    let action: @MainActor () -> EventResult

    /// ``KeyPressView`` を作る。
    ///
    /// - Parameters:
    ///   - content: `key` を受け取る範囲の ``View``。
    ///   - key: 受け取る ``Key``。
    ///   - action: `key` を受け取ったときに呼び出すクロージャ。
    init(content: Content, key: Key, action: @escaping @MainActor () -> EventResult) {
        self.content = content
        self.key = key
        self.action = action
    }

    /// ``KeyPressView/key`` を受け取る範囲の ``KeyPressView/content``。
    public var body: Content { content }
}

/// ``View/onKeyPress(_:action:)`` で作った ``View`` が、たどったときに `FocusController` へ示すもの。
@MainActor
protocol KeyPressHandlingView {
    /// 受け取る ``Key``。
    var handledKey: Key { get }
    /// 受け取ったときに呼び出すクロージャ。
    var keyAction: @MainActor () -> EventResult { get }
}

extension KeyPressView: KeyPressHandlingView {
    /// 受け取る ``Key``。
    var handledKey: Key { key }
    /// 受け取ったときに呼び出すクロージャ。
    var keyAction: @MainActor () -> EventResult { action }
}

/// マウスポインタが ``HoverView/content`` の上に来たときと上から外れたときに、クロージャを呼び出す ``View``。``View/onHover(perform:)`` で作る。
public struct HoverView<Content: View>: View {
    /// マウスポインタが上にあるかを見る範囲の ``View``。
    public var content: Content
    /// マウスポインタが上に来たら `true` を、上から外れたら `false` を受け取るクロージャ。
    let action: @MainActor (Bool) -> Void

    /// ``HoverView`` を作る。
    ///
    /// - Parameters:
    ///   - content: マウスポインタが上にあるかを見る範囲の ``View``。
    ///   - action: マウスポインタが上に来たら `true` を、上から外れたら `false` を受け取るクロージャ。
    init(content: Content, action: @escaping @MainActor (Bool) -> Void) {
        self.content = content
        self.action = action
    }

    /// マウスポインタが上にあるかを見る範囲の ``HoverView/content``。
    public var body: Content { content }
}

/// ``View/onHover(perform:)`` で作った ``View`` が、たどったときに `HoverController` へ示すもの。
@MainActor
protocol HoverHandlingView {
    /// マウスポインタが上に来たら `true` を、上から外れたら `false` を受け取るクロージャ。
    var hoverAction: @MainActor (Bool) -> Void { get }
}

extension HoverView: HoverHandlingView {
    /// マウスポインタが上に来たら `true` を、上から外れたら `false` を受け取るクロージャ。
    var hoverAction: @MainActor (Bool) -> Void { action }
}

/// ``TapView/content`` の上で左ボタンを押して離したときに、クロージャを呼び出す ``View``。``View/onTapGesture(perform:)`` で作る。
public struct TapView<Content: View>: View {
    /// クリックを受け取る範囲の ``View``。
    public var content: Content
    /// クリックされたときに呼び出すクロージャ。
    let action: @MainActor () -> Void

    /// ``TapView`` を作る。
    ///
    /// - Parameters:
    ///   - content: クリックを受け取る範囲の ``View``。
    ///   - action: クリックされたときに呼び出すクロージャ。
    init(content: Content, action: @escaping @MainActor () -> Void) {
        self.content = content
        self.action = action
    }

    /// クリックを受け取る範囲の ``TapView/content``。
    public var body: Content { content }
}

/// ``View/onTapGesture(perform:)`` で作った ``View`` が、たどったときに `FocusController` へ示すもの。
@MainActor
protocol TapHandlingView {
    /// クリックされたときに呼び出すクロージャ。
    var tapAction: @MainActor () -> Void { get }
}

extension TapView: TapHandlingView {
    /// クリックされたときに呼び出すクロージャ。
    var tapAction: @MainActor () -> Void { action }
}

/// 初めて描かれたときに非同期のクロージャを `Task` の中で呼び出し、描かれなくなったらその `Task` を打ち切る ``View``。``View/task(_:)``・``View/task(id:_:)`` で作る。
///
/// ``View/task(id:_:)`` で作ったものは、`id` 引数の値が変わったときにも、前の `Task` を打ち切って新しい `Task` を始める。
public struct TaskView<Content: View>: View {
    /// `Task` を結び付ける ``View``。
    public var content: Content
    /// `Task` の中で呼び出すクロージャ。
    let action: @MainActor @Sendable () async -> Void
    /// 変わったら `Task` を始め直す値。
    ///
    /// ``View/task(_:)`` で作ったものは `nil`。
    let id: TaskID?

    /// ``TaskView`` を作る。
    ///
    /// - Parameters:
    ///   - content: `Task` を結び付ける ``View``。
    ///   - id: 変わったら `Task` を始め直す値。始め直さないなら `nil`。
    ///   - action: `Task` の中で呼び出すクロージャ。
    init(content: Content, id: TaskID?, action: @escaping @MainActor @Sendable () async -> Void) {
        self.content = content
        self.id = id
        self.action = action
    }

    /// `Task` を結び付けた ``TaskView/content``。
    public var body: Content { content }
}

/// ``TaskView`` が `Task` を始め直すかを決める値と、その比べ方。
struct TaskID {
    /// ``View/task(id:_:)`` の `id` 引数の値。
    let value: Any
    /// 前に `Task` を始めたときの ``TaskID/value`` を受け取り、等しければ `true` を返すクロージャ。
    let isEqual: (Any) -> Bool

    /// ``View/task(id:_:)`` の `id` 引数の値から作る。
    ///
    /// - Parameters:
    ///   - value: ``View/task(id:_:)`` の `id` 引数の値。
    init<ID: Equatable>(_ value: ID) {
        self.value = value
        self.isEqual = { ($0 as? ID) == value }
    }
}

/// ``View/task(_:)``・``View/task(id:_:)`` で作った ``View`` が、たどったときに `ApplicationContext` へ示すもの。
@MainActor
protocol TaskStartingView {
    /// `node` でまだ `Task` を始めていないか、`Task` を始め直す値が変わっていれば、`Task` を始める。
    ///
    /// - Parameters:
    ///   - node: この ``View`` の `ViewNode`。
    func startTaskIfNeeded(in node: ViewNode)
}

extension TaskView: TaskStartingView {
    /// `node` でまだ `Task` を始めていないか、``TaskView/id`` が前に `Task` を始めたときと変わっていれば、`Task` を始める。
    ///
    /// - Parameters:
    ///   - node: この ``View`` の `ViewNode`。
    /// - Postcondition: ``TaskView/id`` が変わって始め直したときは、前の `Task` を打ち切っている。始めた `Task` は、`node` が捨てられたときに打ち切られる。
    func startTaskIfNeeded(in node: ViewNode) {
        let holder = node.object(for: taskHolderLabel) { TaskHolder() }
        if let task = holder.task {
            guard let id, !(holder.id.map { id.isEqual($0.value) } ?? false) else { return }
            task.cancel()
        }
        holder.id = id
        let action = self.action
        holder.task = Task { await action() }
    }
}

// Swift の識別子に使える名前へ変えたくなるが、`View.task(_:)` を付けた `View` が同じ名前のプロパティに `@State` を付けていると、`ViewNode` の同じ記憶域を取り合い、どちらかの値が失われる。
/// ``TaskView`` が `ViewNode` に置く記憶域の名前。
private let taskHolderLabel = "task(_:)"

/// ``TaskView`` が始めた `Task` を持ち、捨てられるときに打ち切るクラス。
final class TaskHolder {
    /// 始めた `Task`。まだ始めていなければ `nil`。
    var task: Task<Void, Never>?
    /// ``TaskHolder/task`` を始めたときの ``TaskView/id``。
    ///
    /// ``View/task(_:)`` で始めたなら `nil`。
    var id: TaskID?

    deinit {
        task?.cancel()
    }
}

/// ``ChangeObservingView/value`` の変化を見つけてクロージャを呼び出す ``View``。``View/onChange(of:_:)`` で作る。
public struct ChangeObservingView<Content: View, Value: Equatable>: View {
    /// ``ChangeObservingView/value`` を見張る間に描く ``View``。
    public var content: Content
    /// 見張る値。
    public var value: Value
    /// 変化を見つけたときに、変化の前の値と後の値を受け取るクロージャ。
    let action: @MainActor (Value, Value) -> Void

    /// ``ChangeObservingView`` を作る。
    ///
    /// - Parameters:
    ///   - content: `value` を見張る間に描く ``View``。
    ///   - value: 見張る値。
    ///   - action: 変化を見つけたときに、変化の前の値と後の値を受け取るクロージャ。
    init(content: Content, value: Value, action: @escaping @MainActor (Value, Value) -> Void) {
        self.content = content
        self.value = value
        self.action = action
    }

    /// ``ChangeObservingView/value`` を見張る間に描く ``ChangeObservingView/content``。
    public var body: Content { content }
}

/// ``View/onChange(of:_:)`` で作った ``View`` が、たどったときに `FocusController` へ示すもの。
@MainActor
protocol ChangeObservingViewProtocol {
    /// 前に `node` でたどったときの値と比べ、変わっていれば呼び出すクロージャを返す。
    ///
    /// - Parameters:
    ///   - node: この ``View`` の `ViewNode`。
    /// - Returns: 値が変わっていれば、変化の前の値と後の値を渡してクロージャを呼び出すクロージャ。変わっていないか、初めてたどったなら `nil`。
    func detectChange(in node: ViewNode) -> (@MainActor () -> Void)?
}

extension ChangeObservingView: ChangeObservingViewProtocol {
    /// 前に `node` でたどったときの値と比べ、変わっていれば呼び出すクロージャを返す。
    ///
    /// - Parameters:
    ///   - node: この ``View`` の `ViewNode`。
    /// - Returns: 値が変わっていれば、変化の前の値と後の値を渡してクロージャを呼び出すクロージャ。変わっていないか、初めてたどったなら `nil`。
    func detectChange(in node: ViewNode) -> (@MainActor () -> Void)? {
        let record = node.object(for: changeRecordLabel) { ChangeRecord<Value>() }
        let previous = record.value
        record.value = value
        guard let previous, previous != value else { return nil }
        let action = self.action
        let current = value
        return { action(previous, current) }
    }
}

// Swift の識別子に使える名前へ変えたくなるが、`View.onChange(of:_:)` を付けた `View` が同じ名前のプロパティに `@State` を付けていると、`ViewNode` の同じ記憶域を取り合い、どちらかの値が失われる。
/// ``ChangeObservingView`` が `ViewNode` に置く記憶域の名前。
private let changeRecordLabel = "onChange(of:)"

/// ``ChangeObservingView`` が前にたどったときの値を持つ記憶域。
@MainActor
final class ChangeRecord<Value> {
    /// 前にたどったときの値。まだたどっていなければ `nil`。
    var value: Value?
}

extension View {
    /// この ``View`` の内側がフォーカスを持つ間に `key` が押されたら、`action` を呼び出す。
    ///
    /// フォーカスを持つ ``View``（``TextField``・``ListView``）が処理しなかった `key` を受け取る。この ``View`` の内側に ``View/onKeyPress(_:action:)`` があれば、内側のものから先に受け取る。
    ///
    /// - Parameters:
    ///   - key: 受け取る ``Key``。
    ///   - action: `key` が押されたときに呼び出すクロージャ。処理したら `.handled`、しなければ `.ignored` を返す。イベントループを抜けるには、``TerminalApp/isFinished`` を `true` にする。
    /// - Returns: `action` を登録した ``KeyPressView``。
    /// - Note: 修飾キーの付いた押下では `action` を呼び出さない。文字のキーだけは、Shift だけが付いた押下でも呼び出す。
    /// - Note: `action` の中では、``State``・``FocusState`` を付けたプロパティへ代入してよい。
    public func onKeyPress(
        _ key: Key,
        action: @escaping @MainActor () -> EventResult
    ) -> KeyPressView<Self> {
        KeyPressView(content: self, key: key, action: action)
    }

    /// マウスポインタがこの ``View`` の上に来たら `true` を、上から外れたら `false` を渡して `action` を呼び出す。
    ///
    /// マウスポインタが上にあるとみなすのは、``InputEvent`` の `.mouse` を当てるのと同じ規則で、マウスポインタの位置でいちばん手前に ``Buffer`` へ書き込んだ ``View`` が、この ``View`` か、その内側にあるとき。手前に重なった別の ``View`` に隠れた位置では、上にあるとみなさない。この ``View`` を内側に含む ``View/onHover(perform:)`` があれば、そちらにも上にあるとみなす。いちばん手前に書き込んだ ``View`` が、``View/disabled(_:)`` に `true` を渡した ``View`` の内側か、``View/sheet(isPresented:content:)`` の `content:` の後ろにあるなら、どの ``View`` も上にあるとみなさない。
    ///
    /// ```swift
    /// struct HoverLabel: View {
    ///     let title: String
    ///     @State private var isHovered = false
    ///
    ///     var body: some View {
    ///         Text(title)
    ///             .background(isHovered ? .yellow : .white)
    ///             .onHover { isHovered = $0 }
    ///     }
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - action: マウスポインタが上に来たら `true` を、上から外れたら `false` を受け取るクロージャ。
    /// - Returns: `action` を登録した ``HoverView``。
    /// - Postcondition: `true` を渡して呼び出した後は、上から外れるまで `true` を渡さず、上から外れたら一度だけ `false` を渡す。
    /// - Note: マウスポインタが上にあるかを決めるのは、``InputEvent`` の `.mouse` が届いたときだけ。マウスポインタを動かさずに ``View`` の配置が変わっても、次に `.mouse` が届くまで `action` は呼び出さない。この ``View`` が描画されなくなったとき、``View/disabled(_:)`` に `true` を渡した ``View`` の内側になったとき、``View/sheet(isPresented:content:)`` の `content:` の後ろになったときも、次に `.mouse` が届いたときに `false` を渡す。
    /// - Note: `ApplicationOptions.mouseTracking` が ``MouseTracking/motion`` でなければ、`action` を呼び出さない。
    /// - Note: この ``View`` の内側の ``View`` が ``Buffer`` へ書き込んでいない位置（``Spacer`` が引き取った領域や、``PaddingView`` が空けた領域）は、上とみなさない。クリックが届かない位置と同じ。矩形全体を上とみなすには、``View/background(_:)`` で塗る。
    /// - Note: `action` の中では、``State``・``FocusState`` を付けたプロパティへ代入してよい。
    public func onHover(perform action: @escaping @MainActor (Bool) -> Void) -> HoverView<Self> {
        HoverView(content: self, action: action)
    }

    /// この ``View`` の上で左ボタンを押し、同じ ``View`` の上で離したら、`action` を呼び出す。
    ///
    /// フォーカスを受け取らない ``View``（``Text`` など）をクリックで操作するのに使う。この ``View`` の上かどうかは、``InputEvent`` の `.mouse` を当てるのと同じ規則で決める。手前に重なった別の ``View`` に隠れた位置は上とみなさない。この ``View`` の内側にも ``View/onTapGesture(perform:)`` があれば、内側のものだけを呼び出す。
    ///
    /// ```swift
    /// struct CounterButton: View {
    ///     @State private var count = 0
    ///
    ///     var body: some View {
    ///         Text(" +1 (\(count)) ")
    ///             .background(.blue)
    ///             .onTapGesture { count += 1 }
    ///     }
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - action: クリックされたときに呼び出すクロージャ。
    /// - Returns: `action` を登録した ``TapView``。
    /// - Note: 押した位置と離した位置で、いちばん内側の ``View/onTapGesture(perform:)`` が同じときだけ呼び出す。押してから外へ動かして離すと、呼び出さない。
    /// - Note: 押した位置でフォーカスを受け取る ``View``（``TextField``・``ListView``）が押下を処理したら、呼び出さない。
    /// - Note: 押した位置か離した位置でいちばん手前に書き込んだ ``View`` が、``View/disabled(_:)`` に `true` を渡した ``View`` の内側か、``View/sheet(isPresented:content:)`` の `content:` の後ろにあるなら、呼び出さない。
    /// - Note: `ApplicationOptions.mouseTracking` が ``MouseTracking/disabled`` なら、呼び出さない。
    /// - Note: この ``View`` の内側の ``View`` が ``Buffer`` へ書き込んでいない位置（``Spacer`` が引き取った領域や、``PaddingView`` が空けた領域）は、上とみなさない。矩形全体を上とみなすには、``View/background(_:)`` で塗る。
    /// - Note: `action` の中では、``State``・``FocusState`` を付けたプロパティへ代入してよい。
    public func onTapGesture(perform action: @escaping @MainActor () -> Void) -> TapView<Self> {
        TapView(content: self, action: action)
    }

    /// この ``View`` が初めて描かれたときに `action` を `Task` の中で呼び出し、描かれなくなったらその `Task` を打ち切る。
    ///
    /// ```swift
    /// struct ReportView: View {
    ///     @State private var report = "読み込んでいます…"
    ///
    ///     var body: some View {
    ///         Text(report)
    ///             .task {
    ///                 report = await loadReport()
    ///             }
    ///     }
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - action: `Task` の中で呼び出すクロージャ。
    /// - Returns: `action` を結び付けた ``TaskView``。
    /// - Note: `action` の中で ``State`` を付けたプロパティへ代入すると、その値を読んでいる ``View`` が再描画される。
    /// - Note: 描かれなくなるとは、``State`` の記憶域が捨てられるのと同じ規則で、この ``View`` の記憶域が捨てられること。イベントループを抜けたときにも打ち切る。
    /// - Note: 打ち切った後、`action` が終わるのを待たない。`action` は `Task.isCancelled` などで打ち切りに応じる。
    public func task(_ action: @escaping @MainActor @Sendable () async -> Void) -> TaskView<Self> {
        TaskView(content: self, id: nil, action: action)
    }

    /// この ``View`` が初めて描かれたときと、`id` が前の画面の更新の 1 回から変わったときに `action` を `Task` の中で呼び出し、描かれなくなったらその `Task` を打ち切る。
    ///
    /// ```swift
    /// struct ArticleView: View {
    ///     let articleID: Int
    ///     @State private var article = "読み込んでいます…"
    ///
    ///     var body: some View {
    ///         Text(article)
    ///             .task(id: articleID) {
    ///                 article = await loadArticle(articleID)
    ///             }
    ///     }
    /// }
    /// ```
    ///
    /// - Parameters:
    ///   - id: 変わったら `Task` を始め直す値。
    ///   - action: `Task` の中で呼び出すクロージャ。
    /// - Returns: `action` を結び付けた ``TaskView``。
    /// - Note: `id` が変わったら、前の `Task` を打ち切ってから新しい `Task` を始める。前の `action` が終わるのを待たない。`action` は `Task.isCancelled` などで打ち切りに応じる。
    /// - Note: 比べるのは、描画より前にたどったときの値どうし。`id` が変わっても、この ``View`` の ``State`` の値は引き継がれる。
    /// - Note: 描かれなくなるとき、イベントループを抜けたとき、`action` の中での代入の扱いは ``View/task(_:)`` と同じ。
    public func task<ID: Equatable>(
        id: ID,
        _ action: @escaping @MainActor @Sendable () async -> Void
    ) -> TaskView<Self> {
        TaskView(content: self, id: TaskID(id), action: action)
    }

    /// `value` が前の画面の更新の 1 回から変わったら、その画面の更新の 1 回が終わった後に `action` を呼び出す。
    ///
    /// - Parameters:
    ///   - value: 見張る値。
    ///   - action: `value` が変わったときに呼び出すクロージャ。
    /// - Returns: `value` を見張る ``ChangeObservingView``。
    /// - Note: 比べるのは、描画より前にたどったときの値どうし。`action` の中で、その画面の更新の 1 回で読んだ状態へ代入すると、もう 1 回再描画する。
    /// - Note: `action` の中では、``State``・``FocusState`` を付けたプロパティへ代入してよい。
    /// - Warning: 2 つ以上の `action` が、互いの `value` を変え続けるように代入すると、再描画が止まらない。``InputEvent`` は再描画の合間に処理するので止まりはしないが、CPU を使い続ける。
    public func onChange<Value: Equatable>(
        of value: Value,
        _ action: @escaping @MainActor () -> Void
    ) -> ChangeObservingView<Self, Value> {
        ChangeObservingView(content: self, value: value) { _, _ in action() }
    }

    /// `value` が前の画面の更新の 1 回から変わったら、その画面の更新の 1 回が終わった後に、変化の前の値と後の値を渡して `action` を呼び出す。
    ///
    /// - Parameters:
    ///   - value: 見張る値。
    ///   - action: `value` が変わったときに、変化の前の値と後の値を受け取るクロージャ。
    /// - Returns: `value` を見張る ``ChangeObservingView``。
    /// - Note: 比べるのは、描画より前にたどったときの値どうし。`action` の中で、その画面の更新の 1 回で読んだ状態へ代入すると、もう 1 回再描画する。
    /// - Note: `action` の中では、``State``・``FocusState`` を付けたプロパティへ代入してよい。
    /// - Warning: 2 つ以上の `action` が、互いの `value` を変え続けるように代入すると、再描画が止まらない。``InputEvent`` は再描画の合間に処理するので止まりはしないが、CPU を使い続ける。
    public func onChange<Value: Equatable>(
        of value: Value,
        _ action: @escaping @MainActor (_ oldValue: Value, _ newValue: Value) -> Void
    ) -> ChangeObservingView<Self, Value> {
        ChangeObservingView(content: self, value: value, action: action)
    }
}
