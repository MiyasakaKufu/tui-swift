import TUIKit

/// TUIKit の主な機能を一通り触れるデモ。
///
///   swift run tui-demo
@main
struct DemoApp: TerminalApp {
    static var options: ApplicationOptions {
        ApplicationOptions(
            mouseTracking: .motion,
            reportsFocus: true,
            windowTitle: "TUIKit デモ",
            cursorShape: .blinkingBar
        )
    }

    /// 一覧を読み込み終わるまで出す項目。
    private static let placeholderItems = ["一覧を読み込んでいます…"]

    /// 一覧の読み込みにかかる時間。通信の待ちを模している。
    private static let simulatedLoadDuration = Duration.milliseconds(800)

    /// 読み込み終わった一覧。
    private static let loadedItems = [
        "差分レンダリング",
        "全角文字・絵文字の幅計算",
        "キー入力とマウスの解析",
        "VStack / HStack によるレイアウト",
        "枠線とタイトル",
        "ListView のスクロール",
        "TextField での入力",
        "Tab とクリックによるフォーカスの移動",
        "ウィンドウサイズ変更への追従",
        "View の重ね描きとダイアログ",
        "マウスポインタが上にある View の強調",
        "View.task(_:) で読み込んだ一覧の表示",
        "Spinner による読み込み中の表示",
    ]

    @State private var items = DemoApp.placeholderItems
    @State private var isLoading = true
    @State private(set) var isFinished = false
    @State private var progress = 0.35
    @State private var lastEventDescription = "（まだ入力はありません）"
    @State private var terminalSize = Size(width: 0, height: 0)

    var body: some View {
        DemoScreen(
            items: items,
            isLoading: isLoading,
            progress: progress,
            lastEventDescription: lastEventDescription,
            terminalSize: terminalSize
        )
        .tint(.green)
        .task {
            items = await DemoApp.loadItems()
            isLoading = false
        }
    }

    /// 通信の待ちを模して、少し待ってから一覧を返す。
    ///
    /// - Returns: 読み込んだ一覧。
    private static func loadItems() async -> [String] {
        try? await Task.sleep(for: simulatedLoadDuration)
        return loadedItems
    }

    func handle(_ event: InputEvent) -> EventResult {
        lastEventDescription = describe(event)

        if case .resize(let size) = event {
            terminalSize = size
            return .handled
        }

        guard case .key(let keyEvent) = event else { return .ignored }
        switch keyEvent.key {
        case .character("q"), .escape:
            isFinished = true
            return .handled
        case .character("+"):
            progress = min(1.0, progress + 0.05)
            return .handled
        case .character("-"):
            progress = max(0.0, progress - 0.05)
            return .handled
        default:
            return .ignored
        }
    }

    private func describe(_ event: InputEvent) -> String {
        switch event {
        case .key(let keyEvent):
            var parts: [String] = []
            if keyEvent.modifiers.contains(.control) { parts.append("Ctrl") }
            if keyEvent.modifiers.contains(.alt) { parts.append("Alt") }
            if keyEvent.modifiers.contains(.shift) { parts.append("Shift") }
            parts.append(name(of: keyEvent.key))
            return parts.joined(separator: "+")
        case .mouse(let mouseEvent):
            var parts = ["マウス", "\(mouseEvent.action)"]
            // `MouseEvent.button` を出すのをやめると、拡張ボタン（戻る・進む）の押下が左ボタンの押下と同じ表示になり見分けられない。
            if mouseEvent.button != .none { parts.append("\(mouseEvent.button)") }
            parts.append("(\(mouseEvent.position.x), \(mouseEvent.position.y))")
            return parts.joined(separator: " ")
        case .resize(let size):
            return "リサイズ \(size.width)x\(size.height)"
        case .paste(let text):
            return "貼り付け \(text.count) 文字"
        case .focus(let gained):
            return gained ? "フォーカス取得" : "フォーカス喪失"
        }
    }

    private func name(of key: Key) -> String {
        switch key {
        case .character(let character): return String(character)
        case .function(let number): return "F\(number)"
        default: return String(describing: key)
        }
    }
}

/// 画面上端の見出し。
private struct Header: View {
    var body: some View {
        Text(" TUIKit デモ ")
            .foregroundStyle(.black)
            .bold()
            .frame(height: 1)
            .background(.cyan)
            .flexible(horizontal: 1, vertical: 0)
    }
}

/// 機能一覧と詳細を並べ、ダイアログを重ねる画面。
private struct DemoScreen: View {
    enum Field: Hashable {
        case list
        case name
        case note
    }

    let items: [String]
    let isLoading: Bool
    let progress: Double
    let lastEventDescription: String
    let terminalSize: Size

    @State private var selection = 0
    @State private var name = ""
    @State private var note = ""
    @State private var listState = ListState()
    @State private var nameState = TextFieldState()
    @State private var noteState = TextFieldState()
    @State private var isShowingDialog = false
    @State private var clipboardMessage = "（一覧で c を押すと、選択中の項目名を渡します）"
    @FocusState private var focusedField: Field?
    @Environment(\.copyToClipboard) private var copyToClipboard
    @Environment(\.suspend) private var suspend

    var body: some View {
        VStack(spacing: 0) {
            Header()
            HStack(spacing: 1) {
                ListView(items: items, selection: $selection, state: listState)
                    .padding(horizontal: 1)
                    .border(.rounded, color: borderColor(for: .list), title: "機能一覧")
                    .focused($focusedField, equals: .list)
                    .onKeyPress(.character("d")) {
                        isShowingDialog = true
                        return .handled
                    }
                    .onKeyPress(.character("c")) {
                        copySelectedItem()
                        return .handled
                    }
                    .onKeyPress(.character("z")) {
                        suspend()
                        return .handled
                    }
                    .flexible(horizontal: 2, vertical: 1)

                detail
                    .border(.rounded, title: "詳細")
                    .flexible(horizontal: 3, vertical: 1)
            }
            .flexible(horizontal: 1, vertical: 1)
            Footer()
        }
        .sheet(isPresented: $isShowingDialog) {
            Dialog(isShowing: $isShowingDialog)
        }
    }

    /// 選択中の項目と入力の状態を並べる欄。
    private var detail: some View {
        VStack(spacing: 1) {
            Text("選択中: \(items.indices.contains(selection) ? items[selection] : "-")", wrap: .word).bold()
            Text("ウィンドウサイズ: \(terminalSize.width) x \(terminalSize.height)").foregroundStyle(.secondary)
            Text("クリップボード: \(clipboardMessage)", wrap: .word)
            Text("TerminalApp.handle(_:) に届いた入力: \(lastEventDescription)", wrap: .word)

            VStack(spacing: 0) {
                Text("進捗（一覧で + / - を押すと増減）").foregroundStyle(.secondary)
                ProgressBar(value: progress, showsPercentage: true)
            }

            VStack(spacing: 0) {
                Text("スピナー（組み込みの SpinnerStyle）").foregroundStyle(.secondary)
                HStack(spacing: 3) {
                    HStack(spacing: 1) {
                        Spinner(style: .braille)
                        Text(".braille")
                    }
                    HStack(spacing: 1) {
                        Spinner(style: .line)
                        Text(".line")
                    }
                }
            }

            if isLoading {
                HStack(spacing: 1) {
                    Spinner()
                    Text("一覧を読み込んでいます").foregroundStyle(.secondary)
                }
            }

            VStack(spacing: 0) {
                Text("名前（\(name.count) 文字）").foregroundStyle(.secondary)
                TextField(text: $name, state: nameState, placeholder: "ここに入力…")
                    .padding(horizontal: 1)
                    .border(.single, color: borderColor(for: .name))
                    .focused($focusedField, equals: .name)
                    .onKeyPress(.enter) {
                        focusedField = .note
                        return .handled
                    }
            }

            VStack(spacing: 0) {
                Text("メモ（Enter で一覧へ戻る）").foregroundStyle(.secondary)
                TextField(text: $note, state: noteState, placeholder: "ここに入力…")
                    .padding(horizontal: 1)
                    .border(.single, color: borderColor(for: .note))
                    .focused($focusedField, equals: .note)
                    .onKeyPress(.enter) {
                        focusedField = .list
                        return .handled
                    }
            }

            Spacer()
        }
        .padding(horizontal: 1)
    }

    /// 選択中の項目名をクリップボードへ渡し、渡せたかを `clipboardMessage` に書く。
    private func copySelectedItem() {
        guard items.indices.contains(selection) else { return }
        let item = items[selection]
        if copyToClipboard(item) {
            clipboardMessage = "「\(item)」を渡しました"
        } else {
            clipboardMessage = "長すぎて渡せませんでした"
        }
    }

    /// `field` がフォーカスを持つ間だけ目立たせる、枠線の文字色を返す。
    ///
    /// - Parameters:
    ///   - field: 枠線で囲む欄。
    /// - Returns: `field` がフォーカスを持てば `.yellow`、持たなければ `.brightBlack`。
    private func borderColor(for field: Field) -> Color {
        focusedField == field ? .yellow : .brightBlack
    }
}

/// 画面下端の操作の一覧。
private struct Footer: View {
    private let hints = [
        "Tab / クリック 移動",
        "↑↓/jk 選択",
        "ホイール スクロール",
        "一覧で d ダイアログ c コピー z 一時停止",
        "Esc 終了",
    ]

    var body: some View {
        HStack(spacing: 2) {
            ClickCounter()
            for hint in hints {
                HintLabel(text: hint)
            }
            Spacer()
        }
        .frame(height: 1)
        .flexible(horizontal: 1, vertical: 0)
    }
}

/// 操作の一覧の 1 項目。マウスポインタが上にある間だけ色を変える。
private struct HintLabel: View {
    let text: String
    @State private var isHovered = false

    var body: some View {
        Text(" \(text) ")
            .foregroundStyle(.black)
            .background(isHovered ? .yellow : .white)
            .onHover { isHovered = $0 }
    }
}

/// クリックされた回数を表示するラベル。
private struct ClickCounter: View {
    @State private var count = 0

    var body: some View {
        Text(" クリック \(count) 回 ")
            .foregroundStyle(.black)
            .background(.green)
            .onTapGesture { count += 1 }
    }
}

/// 画面の中央に重ねるダイアログ。
private struct Dialog: View {
    let isShowing: Binding<Bool>
    @State private var buttonState = ListState()

    var body: some View {
        VStack(spacing: 1, alignment: .center) {
            Text("View.sheet(isPresented:content:) で重ねたダイアログです。", wrap: .word)
            Text("表示している間、後ろの欄へは入力が渡りません。", wrap: .word)
            ListView(items: ["閉じる"], state: buttonState, selectionMarker: "")
                .frame(width: 6, height: 1)
                .onKeyPress(.enter) {
                    isShowing.wrappedValue = false
                    return .handled
                }
                .onKeyPress(.escape) {
                    isShowing.wrappedValue = false
                    return .handled
                }
        }
        .foregroundStyle(.brightWhite)
        .padding(horizontal: 2, vertical: 1)
        .border(.double, color: .yellow, title: "ダイアログ")
        .background(.blue)
        .frame(width: 48, height: 11)
    }
}
