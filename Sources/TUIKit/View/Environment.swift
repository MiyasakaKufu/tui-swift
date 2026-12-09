/// ``View`` か ``TerminalApp`` に準拠する型のプロパティで、``EnvironmentValues`` の値を読むための型。
///
/// ``View/onKeyPress(_:action:)``・``View/onChange(of:_:)``・``View/onHover(perform:)``・``View/task(_:)`` のクロージャと ``TerminalApp/handle(_:)`` の中で、読んだ値を関数のように呼び出す。
///
/// ```swift
/// struct ItemList: View {
///     let items: [String]
///     @State private var selection = 0
///     @State private var listState = ListState()
///     @Environment(\.copyToClipboard) private var copyToClipboard
///
///     var body: some View {
///         ListView(items: items, selection: $selection, state: listState)
///             .onKeyPress(.character("c")) {
///                 guard items.indices.contains(selection) else { return .ignored }
///                 copyToClipboard(items[selection])
///                 return .handled
///             }
///     }
/// }
/// ```
///
/// - Note: ``State`` と同じく、``View`` か ``TerminalApp`` に準拠する型の格納プロパティとして直接宣言する。``Application`` に結び付く前（``View`` を作った直後など）と、``RenderContext/init(screen:ambiguousWidth:)`` で作った ``RenderContext`` で描いた ``View`` では、読んだ値を呼び出しても何もしない。
@MainActor
@propertyWrapper
public struct Environment<Value> {
    /// 読む値の、``EnvironmentValues`` でのキーパス。
    private let keyPath: KeyPath<EnvironmentValues, Value>
    /// 結び付いた `ApplicationActions` を指す `EnvironmentBox`。
    private let box = EnvironmentBox()

    /// 読む値を指定して作る。
    ///
    /// - Parameters:
    ///   - keyPath: 読む値の、``EnvironmentValues`` でのキーパス。
    public init(_ keyPath: KeyPath<EnvironmentValues, Value>) {
        self.keyPath = keyPath
    }

    /// `keyPath` が指す ``EnvironmentValues`` の値。
    public var wrappedValue: Value {
        EnvironmentValues(actions: box.actions)[keyPath: keyPath]
    }
}

extension Environment: StateProperty {
    /// `environment` の `ApplicationActions` へ結び付ける。
    ///
    /// - Parameters:
    ///   - node: 記憶域を持つ `ViewNode`。使わない。
    ///   - label: ``View`` に準拠する型の中でのプロパティの名前。使わない。
    ///   - environment: `node` を持つ `ViewGraph` の `ViewGraph.environment`。
    func bind(to node: ViewNode, label: String, environment: ViewEnvironment) {
        box.actions = environment.actions
    }
}

/// ``Environment`` が結び付いた `ApplicationActions` を指すクラス。
@MainActor
final class EnvironmentBox {
    /// 結び付いた `ApplicationActions`。結び付く前は `nil`。
    var actions: ApplicationActions?
}

/// ``Environment`` で読める値をまとめた型。
///
/// - Note: 値は TUIKit が用意するものだけで、TUIKit を使う開発者は値を足せない。
public struct EnvironmentValues: Sendable {
    /// ``CopyToClipboardAction``・``SuspendAction``・``SetWindowTitleAction``・``SetCursorShapeAction`` を呼び出したときに実行する処理を持つ `ApplicationActions`。``Application`` に結び付いていなければ `nil`。
    let actions: ApplicationActions?

    /// 文字列を、端末エミュレータを通してクリップボードへ渡す ``CopyToClipboardAction``。
    public var copyToClipboard: CopyToClipboardAction {
        CopyToClipboardAction(actions: actions)
    }

    /// TUIKit アプリを一時停止する ``SuspendAction``。
    public var suspend: SuspendAction {
        SuspendAction(actions: actions)
    }

    /// ウィンドウタイトルとアイコン名を設定する ``SetWindowTitleAction``。
    public var setWindowTitle: SetWindowTitleAction {
        SetWindowTitleAction(actions: actions)
    }

    /// カーソルの形と点滅の有無を切り替える ``SetCursorShapeAction``。
    public var setCursorShape: SetCursorShapeAction {
        SetCursorShapeAction(actions: actions)
    }
}

/// 文字列を、端末エミュレータを通してクリップボードへ渡す操作。
///
/// ``EnvironmentValues/copyToClipboard`` を ``Environment`` で読み、関数のように呼び出す。
public struct CopyToClipboardAction: Sendable {
    /// 呼び出したときに実行する処理を持つ `ApplicationActions`。``Application`` に結び付いていなければ `nil`。
    let actions: ApplicationActions?

    /// 文字列をクリップボードへ渡す。
    ///
    /// - Parameters:
    ///   - text: クリップボードへ渡す文字列。空文字列を渡すとクリップボードを空にする。
    ///   - limit: Base64 に変換した後の長さの上限（バイト）。
    /// - Returns: 端末エミュレータへ送ったなら `true`。上限を超えて送らなかったか、``Application`` に結び付いていなければ `false`。
    /// - Precondition: ``View/body``・``View/sizeThatFits(_:context:)``・``View/layoutTraits(context:)``・``View/render(into:rect:context:)``・``TerminalApp/body`` の中で呼び出さない。呼び出すとプロセスが止まる。
    /// - Note: 端末エミュレータが OSC 52 を拒否していれば、送ってもクリップボードは変わらない。
    ///   応答がないため、戻り値では区別できない。
    @MainActor
    @discardableResult
    public func callAsFunction(_ text: String, limit: Int = ANSI.clipboardLimit) -> Bool {
        guard let actions, actions.allowsCall(named: "copyToClipboard") else { return false }
        return actions.copyToClipboard(text, limit)
    }
}

/// 端末デバイスの termios と、端末エミュレータへ送ったモードを元に戻してプロセスを止め、再開したら設定し直す操作。
///
/// ``EnvironmentValues/suspend`` を ``Environment`` で読み、関数のように呼び出す。
public struct SuspendAction: Sendable {
    /// 呼び出したときに実行する処理を持つ `ApplicationActions`。``Application`` に結び付いていなければ `nil`。
    let actions: ApplicationActions?

    /// 端末デバイスの termios と、端末エミュレータへ送ったモードを元に戻してプロセスを止め、再開したら設定し直す。
    ///
    /// - Precondition: ``View/body``・``View/sizeThatFits(_:context:)``・``View/layoutTraits(context:)``・``View/render(into:rect:context:)``・``TerminalApp/body`` の中で呼び出さない。呼び出すとプロセスが止まる。
    /// - Postcondition: 再開したら画面全体を描き直し、改めて `.resize` を通知する。
    /// - Note: 再開した後に端末デバイスの termios と、端末エミュレータへ送ったモードを設定し直せなければ、``Application/run()`` が戻る。
    /// - Note: Ctrl+Z では、``ApplicationOptions/suspendsOnControlZ`` が有効なら、呼び出さなくても一時停止する。
    /// - Note: 呼び出したその場では一時停止しない。呼び出したクロージャか ``TerminalApp/handle(_:)`` から戻った後に、``Application/run()`` が一時停止する。
    /// - Note: ``Application`` に結び付いていないか、``Application/run()`` が戻った後なら、何もしない。
    @MainActor
    public func callAsFunction() {
        guard let actions, actions.allowsCall(named: "suspend") else { return }
        actions.suspend()
    }
}

/// ウィンドウタイトルとアイコン名を設定する操作。
///
/// ``EnvironmentValues/setWindowTitle`` を ``Environment`` で読み、関数のように呼び出す。
public struct SetWindowTitleAction: Sendable {
    /// 呼び出したときに実行する処理を持つ `ApplicationActions`。``Application`` に結び付いていなければ `nil`。
    let actions: ApplicationActions?

    /// ウィンドウタイトルとアイコン名を設定する。
    ///
    /// - Parameters:
    ///   - title: 設定するタイトル。
    /// - Precondition: ``View/body``・``View/sizeThatFits(_:context:)``・``View/layoutTraits(context:)``・``View/render(into:rect:context:)``・``TerminalApp/body`` の中で呼び出さない。呼び出すとプロセスが止まる。
    /// - Note: 起動時のタイトルは ``ApplicationOptions/windowTitle`` で指定する。
    ///   終了時と一時停止時には、いずれも TUIKit アプリを起動する前のタイトルへ戻る。再開したら、最後に設定したタイトルへ戻る。
    /// - Note: タイトルのスタックに対応しない端末エミュレータでは、設定はできても戻らない。
    /// - Note: ``TerminalApp/main()``・``TerminalApp/run()`` で起動した TUIKit アプリに結び付く前（``View`` を作った直後など）は、何もしない。
    @MainActor
    public func callAsFunction(_ title: String) {
        guard let actions, actions.allowsCall(named: "setWindowTitle") else { return }
        actions.setWindowTitle(title)
    }
}

/// カーソルの形と点滅の有無を切り替える操作。
///
/// ``EnvironmentValues/setCursorShape`` を ``Environment`` で読み、関数のように呼び出す。
public struct SetCursorShapeAction: Sendable {
    /// 呼び出したときに実行する処理を持つ `ApplicationActions`。``Application`` に結び付いていなければ `nil`。
    let actions: ApplicationActions?

    /// カーソルの形と点滅の有無を切り替える。
    ///
    /// - Parameters:
    ///   - shape: 設定する形。
    /// - Precondition: ``View/body``・``View/sizeThatFits(_:context:)``・``View/layoutTraits(context:)``・``View/render(into:rect:context:)``・``TerminalApp/body`` の中で呼び出さない。呼び出すとプロセスが止まる。
    /// - Note: 起動時の形は ``ApplicationOptions/cursorShape`` で指定する。
    ///   終了時と一時停止時には、いずれも端末エミュレータの設定どおりの形へ戻る。再開したら、最後に設定した形へ戻る。
    /// - Note: ``TerminalApp/main()``・``TerminalApp/run()`` で起動した TUIKit アプリに結び付く前（``View`` を作った直後など）は、何もしない。
    @MainActor
    public func callAsFunction(_ shape: CursorShape) {
        guard let actions, actions.allowsCall(named: "setCursorShape") else { return }
        actions.setCursorShape(shape)
    }
}

/// ``Application`` が持ち、``CopyToClipboardAction``・``SuspendAction``・``SetWindowTitleAction``・``SetCursorShapeAction`` を呼び出したときに実行する処理を持つクラス。
@MainActor
final class ApplicationActions {
    /// ``CopyToClipboardAction`` を呼び出したときに実行するクロージャ。引数は、クリップボードへ渡す文字列と、Base64 に変換した後の長さの上限。
    var copyToClipboard: (String, Int) -> Bool = { _, _ in false }

    /// ``SuspendAction`` を呼び出したときに実行するクロージャ。
    var suspend: () -> Void = {}

    /// ``SetWindowTitleAction`` を呼び出したときに実行するクロージャ。引数は、設定するタイトル。
    var setWindowTitle: (String) -> Void = { _ in }

    /// ``SetCursorShapeAction`` を呼び出したときに実行するクロージャ。引数は、設定する形。
    var setCursorShape: (CursorShape) -> Void = { _ in }

    /// `ApplicationContext.draw(_:into:ambiguousWidth:present:)` の中なら `true`。
    var isDrawing = false

    /// `ApplicationContext.draw(_:into:ambiguousWidth:present:)` の中で ``CopyToClipboardAction``・``SuspendAction``・``SetWindowTitleAction``・``SetCursorShapeAction`` が呼び出されたときに、理由を受け取ってプロセスを止めるクロージャ。
    var stopProcessOnCallDuringDrawing: (String) -> Void = { reason in preconditionFailure(reason) }

    /// `ApplicationActions` を作る。
    init() {}

    /// ``CopyToClipboardAction``・``SuspendAction``・``SetWindowTitleAction``・``SetCursorShapeAction`` の処理を実行してよいかを返す。
    ///
    /// - Parameters:
    ///   - name: 呼び出された値の、``EnvironmentValues`` でのプロパティの名前。プロセスを止める理由に入れる。
    /// - Returns: `ApplicationActions.isDrawing` が `false` なら `true`。`true` なら、`ApplicationActions.stopProcessOnCallDuringDrawing` を呼び出してから `false`。
    func allowsCall(named name: String) -> Bool {
        guard isDrawing else { return true }
        stopProcessOnCallDuringDrawing("EnvironmentValues.\(name) を View.body・View.render(into:rect:context:) などの中で呼び出した。View.onKeyPress(_:action:) などのクロージャか TerminalApp.handle(_:) の中で呼び出す")
        return false
    }
}
