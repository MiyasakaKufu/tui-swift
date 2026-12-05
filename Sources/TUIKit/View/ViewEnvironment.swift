/// `ViewGraph` が、``State`` などを結び付けるときと描画するときに ``View`` へ渡すもの。値は `ApplicationContext` が設定する。
@MainActor
struct ViewEnvironment {
    /// フォーカスを保持する `FocusProviding`。無ければ、どの ``View`` もフォーカスを持たない。
    var focus: (any FocusProviding)?
    /// ``CopyToClipboardAction``・``SuspendAction`` を呼び出したときに実行する処理を持つ `ApplicationActions`。無ければ、どちらを呼び出しても何もしない。
    var actions: ApplicationActions?
}
