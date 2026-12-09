import XCTest
@testable import TUIKit

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

@MainActor
final class EnvironmentTests: XCTestCase {

    // MARK: - 描画の外での呼び出し

    /// `View.onKeyPress(_:action:)` のクロージャから `CopyToClipboardAction` を呼び出すと、`Application.copyToClipboard(_:limit:)` へ文字列と上限が渡り、その戻り値が返る。
    func testKeyPressActionCopiesToClipboard() async {
        let recorder = ActionRecorder()
        let harness = FocusHarness(size: Size(width: 20, height: 3)) { ActionListView(recorder: recorder) }
        harness.context.actions.copyToClipboard = { text, limit in
            recorder.records.append("copy:\(text):\(limit)")
            return true
        }

        harness.press(.character("c"))

        XCTAssertEqual(recorder.records, ["copy:項目:\(ANSI.clipboardLimit)"])
        XCTAssertEqual(recorder.copyResults, [true])
    }

    /// `View.onKeyPress(_:action:)` のクロージャから `SuspendAction` を呼び出すと、`Application.suspend()` が呼び出される。
    func testKeyPressActionSuspends() async {
        let recorder = ActionRecorder()
        let harness = FocusHarness(size: Size(width: 20, height: 3)) { ActionListView(recorder: recorder) }
        harness.context.actions.suspend = { recorder.records.append("suspend") }

        harness.press(.character("z"))

        XCTAssertEqual(recorder.records, ["suspend"])
    }

    /// `View.onKeyPress(_:action:)` のクロージャから `SetWindowTitleAction`・`SetCursorShapeAction` を呼び出すと、`ApplicationActions.setWindowTitle`・`ApplicationActions.setCursorShape` へ値が渡る。
    func testKeyPressActionSetsWindowTitleAndCursorShape() async {
        let recorder = ActionRecorder()
        let harness = FocusHarness(size: Size(width: 20, height: 3)) { ActionListView(recorder: recorder) }
        harness.context.actions.setWindowTitle = { recorder.records.append("title:\($0)") }
        harness.context.actions.setCursorShape = { recorder.records.append("shape:\($0)") }

        harness.press(.character("w"))
        harness.press(.character("b"))

        XCTAssertEqual(recorder.records, ["title:題名", "shape:bar"])
    }

    /// `View.onChange(of:_:)` のクロージャは描き終えた後に呼び出されるので、その中で `SuspendAction` を呼び出してもプロセスを止めない。
    func testChangeActionCanSuspend() async {
        let recorder = ActionRecorder()
        let harness = FocusHarness(size: Size(width: 20, height: 3)) { ActionListView(recorder: recorder) }
        harness.context.actions.suspend = { recorder.records.append("suspend") }
        harness.context.actions.stopProcessOnCallDuringDrawing = { _ in recorder.records.append("stop") }

        harness.press(.character("t"))

        XCTAssertEqual(recorder.records, ["suspend"])
    }

    // MARK: - 描画の中での呼び出し

    /// `View.body` の中で `CopyToClipboardAction` を呼び出すと、プロセスを止め、文字列をクリップボードへ渡さない。
    func testCopyInBodyStopsProcess() async {
        let recorder = ActionRecorder()
        let harness = FocusHarness(size: Size(width: 20, height: 3)) { BodyCallingView(recorder: recorder) }
        harness.context.actions.copyToClipboard = { _, _ in
            recorder.records.append("copy")
            return true
        }
        var reasons: [String] = []
        harness.context.actions.stopProcessOnCallDuringDrawing = { reasons.append($0) }

        recorder.callsInBody = .copy
        harness.draw()

        XCTAssertFalse(reasons.isEmpty, "View.body の中での呼び出しでプロセスを止めていない")
        XCTAssertTrue(reasons.allSatisfy { $0.contains("EnvironmentValues.copyToClipboard") })
        XCTAssertEqual(recorder.records, [])
        XCTAssertTrue(recorder.copyResults.allSatisfy { !$0 })
    }

    /// `View.body` の中で `SuspendAction` を呼び出すと、プロセスを止め、一時停止しない。
    func testSuspendInBodyStopsProcess() async {
        let recorder = ActionRecorder()
        let harness = FocusHarness(size: Size(width: 20, height: 3)) { BodyCallingView(recorder: recorder) }
        harness.context.actions.suspend = { recorder.records.append("suspend") }
        var reasons: [String] = []
        harness.context.actions.stopProcessOnCallDuringDrawing = { reasons.append($0) }

        recorder.callsInBody = .suspend
        harness.draw()

        XCTAssertFalse(reasons.isEmpty, "View.body の中での呼び出しでプロセスを止めていない")
        XCTAssertTrue(reasons.allSatisfy { $0.contains("EnvironmentValues.suspend") })
        XCTAssertEqual(recorder.records, [])
    }

    /// `View.body` の中で `SetWindowTitleAction` を呼び出すと、プロセスを止め、ウィンドウタイトルを設定しない。
    func testSetWindowTitleInBodyStopsProcess() async {
        let recorder = ActionRecorder()
        let harness = FocusHarness(size: Size(width: 20, height: 3)) { BodyCallingView(recorder: recorder) }
        harness.context.actions.setWindowTitle = { _ in recorder.records.append("title") }
        var reasons: [String] = []
        harness.context.actions.stopProcessOnCallDuringDrawing = { reasons.append($0) }

        recorder.callsInBody = .setWindowTitle
        harness.draw()

        XCTAssertFalse(reasons.isEmpty, "View.body の中での呼び出しでプロセスを止めていない")
        XCTAssertTrue(reasons.allSatisfy { $0.contains("EnvironmentValues.setWindowTitle") })
        XCTAssertEqual(recorder.records, [])
    }

    /// `View.body` の中で `SetCursorShapeAction` を呼び出すと、プロセスを止め、カーソルの形を変えない。
    func testSetCursorShapeInBodyStopsProcess() async {
        let recorder = ActionRecorder()
        let harness = FocusHarness(size: Size(width: 20, height: 3)) { BodyCallingView(recorder: recorder) }
        harness.context.actions.setCursorShape = { _ in recorder.records.append("shape") }
        var reasons: [String] = []
        harness.context.actions.stopProcessOnCallDuringDrawing = { reasons.append($0) }

        recorder.callsInBody = .setCursorShape
        harness.draw()

        XCTAssertFalse(reasons.isEmpty, "View.body の中での呼び出しでプロセスを止めていない")
        XCTAssertTrue(reasons.allSatisfy { $0.contains("EnvironmentValues.setCursorShape") })
        XCTAssertEqual(recorder.records, [])
    }

    // MARK: - `Application` に結び付いていない値

    /// `Application` に結び付く前の `Environment` の値は、呼び出しても何もせず、`CopyToClipboardAction` は `false` を返す。
    func testValuesBeforeBindingDoNothing() async {
        let holder = EnvironmentHolder()

        XCTAssertFalse(holder.copyToClipboard("文字列"))
        holder.suspend()
        holder.setWindowTitle("題名")
        holder.setCursorShape(.bar)
    }

    /// `RenderContext.init(screen:ambiguousWidth:)` で作った `RenderContext` で描いた `View` では、`View.body` の中で呼び出してもプロセスを止めず、`CopyToClipboardAction` は `false` を返す。
    func testValuesWithoutApplicationDoNothing() async {
        let recorder = ActionRecorder()
        recorder.callsInBody = .copy
        var buffer = Buffer(size: Size(width: 20, height: 3))

        VStack { BodyCallingView(recorder: recorder) }.renderAsRoot(into: &buffer, rect: buffer.bounds)

        XCTAssertFalse(recorder.copyResults.isEmpty)
        XCTAssertTrue(recorder.copyResults.allSatisfy { !$0 })
    }

    // MARK: - `Application`

    /// `TerminalApp` に準拠する型に置いた `Environment` も `Application` に結び付き、`TerminalApp.handle(_:)` から呼び出した `CopyToClipboardAction` が OSC 52 を書き出す。
    func testTerminalAppHandleCopiesToClipboard() async throws {
        let pty = try DrainedPseudoTerminal()
        defer { pty.close() }

        let app = EnvironmentApp()
        let application = Application(root: app, options: testOptions, terminal: pty.terminal())
        let loop = Task { try await application.run() }

        let drew = await waitUntil { app.recorder.drawCount > 0 }
        XCTAssertTrue(drew, "最初の描画が終わらない")

        pty.write(UInt8(ascii: "y"))
        let copied = await waitUntil { pty.output.contains("\u{1B}]52;c;aGk=\u{07}") }
        XCTAssertTrue(copied, "TerminalApp.handle(_:) から呼び出した CopyToClipboardAction が OSC 52 を書き出していない")
        XCTAssertEqual(app.recorder.copyResults, [true])

        pty.write(UInt8(ascii: "q"))
        try await waitForLoop(loop)
    }

    /// `TerminalApp.handle(_:)` から呼び出した `SetWindowTitleAction`・`SetCursorShapeAction` が、ウィンドウタイトルとカーソルの形を変えるシーケンスを書き出す。
    func testTerminalAppHandleSetsWindowTitleAndCursorShape() async throws {
        let pty = try DrainedPseudoTerminal()
        defer { pty.close() }

        let app = EnvironmentApp()
        let application = Application(root: app, options: testOptions, terminal: pty.terminal())
        let loop = Task { try await application.run() }

        let drew = await waitUntil { app.recorder.drawCount > 0 }
        XCTAssertTrue(drew, "最初の描画が終わらない")

        pty.write(UInt8(ascii: "n"))
        let titled = await waitUntil { pty.output.contains(ANSI.setWindowTitle("ハンドル")) }
        XCTAssertTrue(titled, "TerminalApp.handle(_:) から呼び出した SetWindowTitleAction がウィンドウタイトルを設定していない")

        pty.write(UInt8(ascii: "m"))
        let shaped = await waitUntil { pty.output.contains(ANSI.setCursorShape(.underline)) }
        XCTAssertTrue(shaped, "TerminalApp.handle(_:) から呼び出した SetCursorShapeAction がカーソルの形を変えていない")

        pty.write(UInt8(ascii: "q"))
        try await waitForLoop(loop)
    }

    /// `View.onKeyPress(_:action:)` のクロージャから呼び出した `SetWindowTitleAction`・`SetCursorShapeAction` が、ウィンドウタイトルとカーソルの形を変えるシーケンスを書き出す。
    func testKeyPressActionSetsWindowTitleAndCursorShapeOnTerminal() async throws {
        let pty = try DrainedPseudoTerminal()
        defer { pty.close() }

        let app = EnvironmentApp()
        let application = Application(root: app, options: testOptions, terminal: pty.terminal())
        let loop = Task { try await application.run() }

        let drew = await waitUntil { app.recorder.drawCount > 0 }
        XCTAssertTrue(drew, "最初の描画が終わらない")

        pty.write(UInt8(ascii: "w"))
        let titled = await waitUntil { pty.output.contains(ANSI.setWindowTitle("題名")) }
        XCTAssertTrue(titled, "View.onKeyPress(_:action:) のクロージャから呼び出した SetWindowTitleAction がウィンドウタイトルを設定していない")

        pty.write(UInt8(ascii: "b"))
        let shaped = await waitUntil { pty.output.contains(ANSI.setCursorShape(.bar)) }
        XCTAssertTrue(shaped, "View.onKeyPress(_:action:) のクロージャから呼び出した SetCursorShapeAction がカーソルの形を変えていない")

        pty.write(UInt8(ascii: "q"))
        try await waitForLoop(loop)
    }

    /// `View.onKeyPress(_:action:)` のクロージャから `SuspendAction` を呼び出すと、プロセスを止め、再開した後に画面を描き直す。
    func testKeyPressActionSuspendsApplicationAndRedraws() async throws {
        let pty = try DrainedPseudoTerminal()
        defer { pty.close() }

        let app = EnvironmentApp()
        let application = Application(root: app, options: testOptions, terminal: pty.terminal())
        var stopCount = 0
        application.stopProcess = { stopCount += 1 }
        let loop = Task { try await application.run() }

        let drew = await waitUntil { app.recorder.drawCount > 0 }
        XCTAssertTrue(drew, "最初の描画が終わらない")
        let drawsBefore = app.recorder.drawCount

        pty.write(UInt8(ascii: "z"))
        let redrew = await waitUntil { app.recorder.drawCount > drawsBefore }
        XCTAssertTrue(redrew, "再開した後に画面が描き直されていない")
        XCTAssertEqual(stopCount, 1)

        pty.write(UInt8(ascii: "q"))
        try await waitForLoop(loop)
    }

    /// イベントループの外（`View.task(_:)` の `Task` など）から `SuspendAction` を呼び出しても、キーを待たずに一時停止し、再開した後に画面を描き直す。
    func testSuspendFromOutsideLoopRedrawsWithoutKeys() async throws {
        let pty = try DrainedPseudoTerminal()
        defer { pty.close() }

        let app = EnvironmentApp()
        let application = Application(root: app, options: testOptions, terminal: pty.terminal())
        var stopCount = 0
        application.stopProcess = { stopCount += 1 }
        let loop = Task { try await application.run() }

        let drew = await waitUntil { app.recorder.drawCount > 0 }
        XCTAssertTrue(drew, "最初の描画が終わらない")
        let drawsBefore = app.recorder.drawCount

        app.suspendNow()

        // 描き直されるまで、キーのバイトを書いてはいけない。キーで描き直されたのかどうかが分からなくなる。
        let redrew = await waitUntil { app.recorder.drawCount > drawsBefore }
        XCTAssertTrue(redrew, "再開した後に画面が描き直されていない")
        XCTAssertEqual(stopCount, 1)

        pty.write(UInt8(ascii: "q"))
        try await waitForLoop(loop)
    }

    /// `SuspendAction` を呼び出したキーと同じ時点に届いていた残りのキーは、プロセスを止める前に `TerminalApp.handle(_:)` へ渡る。
    func testSuspendActionSuspendsAfterDeliveringKeysArrivedTogether() async throws {
        let pty = try DrainedPseudoTerminal()
        defer { pty.close() }

        let app = EnvironmentApp()
        let application = Application(root: app, options: testOptions, terminal: pty.terminal())
        var keysHandledBeforeStop: [[String]] = []
        let recorder = app.recorder
        application.stopProcess = { keysHandledBeforeStop.append(recorder.handledKeys) }
        let loop = Task { try await application.run() }

        let drew = await waitUntil { app.recorder.drawCount > 0 }
        XCTAssertTrue(drew, "最初の描画が終わらない")

        // 1 回の `write(2)` で書く。分けると別々の回に読まれ、同じ時点に届いたことにならない。
        var bytes = [UInt8(ascii: "z"), UInt8(ascii: "x")]
        _ = write(pty.master, &bytes, bytes.count)
        let stopped = await waitUntil { !keysHandledBeforeStop.isEmpty }
        XCTAssertTrue(stopped, "SuspendAction でプロセスを止めていない")
        XCTAssertEqual(keysHandledBeforeStop, [["x"]])

        pty.write(UInt8(ascii: "q"))
        try await waitForLoop(loop)
    }

    /// `SuspendAction` で一時停止し、再開した後に端末デバイスを設定し直せなければ、描かずに `Application.run()` が戻る。
    func testResumeFailureAfterSuspendActionEndsRun() async throws {
        let pty = try DrainedPseudoTerminal()
        defer { pty.close() }
        var pipeDescriptors: [Int32] = [-1, -1]
        XCTAssertEqual(pipe(&pipeDescriptors), 0)
        defer { _ = close(pipeDescriptors[1]) }

        let app = EnvironmentApp()
        let application = Application(root: app, options: testOptions, terminal: pty.terminal())
        let slave = pty.slave
        let pipeReadEnd = pipeDescriptors[0]
        application.stopProcess = {
            replaceWithNonTerminal(slave, by: pipeReadEnd)
        }
        let loop = Task { try await application.run() }

        let drew = await waitUntil { app.recorder.drawCount > 0 }
        XCTAssertTrue(drew, "最初の描画が終わらない")
        let drawsBefore = app.recorder.drawCount

        pty.write(UInt8(ascii: "z"))
        try await waitForLoop(loop)

        XCTAssertEqual(app.recorder.drawCount, drawsBefore, "再開に失敗した後も描いた")
    }

    /// `Application.run()` が戻った後は、`SuspendAction` を呼び出してもプロセスを止めない。
    func testSuspendAfterRunReturnsDoesNothing() async throws {
        let pty = try DrainedPseudoTerminal()
        defer { pty.close() }

        let app = EnvironmentApp()
        let application = Application(root: app, options: testOptions, terminal: pty.terminal())
        var stopCount = 0
        application.stopProcess = { stopCount += 1 }
        let loop = Task { try await application.run() }

        let drew = await waitUntil { app.recorder.drawCount > 0 }
        XCTAssertTrue(drew, "最初の描画が終わらない")
        pty.write(UInt8(ascii: "q"))
        try await waitForLoop(loop)

        app.suspendNow()
        XCTAssertEqual(stopCount, 0, "Application.run() が戻った後に、SuspendAction がプロセスを止めた")
    }

    /// `SuspendAction` を呼び出したキーと、`TerminalApp.handle(_:)` が処理しない Ctrl+Z が同じ時点に届いても、一時停止は 1 回だけ。
    func testSuspendActionAndControlZArrivedTogetherSuspendOnce() async throws {
        let pty = try DrainedPseudoTerminal()
        defer { pty.close() }

        let app = EnvironmentApp()
        let application = Application(root: app, options: testOptions, terminal: pty.terminal())
        var stopCount = 0
        application.stopProcess = { stopCount += 1 }
        let loop = Task { try await application.run() }

        let drew = await waitUntil { app.recorder.drawCount > 0 }
        XCTAssertTrue(drew, "最初の描画が終わらない")
        let drawsBefore = app.recorder.drawCount

        // 1 回の `write(2)` で書く。分けると別々の回に読まれ、同じ時点に届いたことにならない。
        var bytes: [UInt8] = [UInt8(ascii: "z"), 0x1A]
        _ = write(pty.master, &bytes, bytes.count)
        let redrew = await waitUntil { app.recorder.drawCount > drawsBefore }
        XCTAssertTrue(redrew, "再開した後に画面が描き直されていない")
        XCTAssertEqual(stopCount, 1)

        pty.write(UInt8(ascii: "q"))
        try await waitForLoop(loop)
    }

    /// 最初の `.resize` を受け取った `TerminalApp.handle(_:)` から呼び出した `SuspendAction` でも一時停止し、再開した後に端末デバイスを設定し直せなければ、それ以降は描かずに `Application.run()` が戻る。
    func testResumeFailureOnFirstResizeEndsRun() async throws {
        let pty = try DrainedPseudoTerminal()
        defer { pty.close() }
        var pipeDescriptors: [Int32] = [-1, -1]
        XCTAssertEqual(pipe(&pipeDescriptors), 0)
        defer { _ = close(pipeDescriptors[1]) }

        let app = FirstResizeSuspendingApp()
        let application = Application(root: app, options: testOptions, terminal: pty.terminal())
        let slave = pty.slave
        let pipeReadEnd = pipeDescriptors[0]
        var drawsBeforeStop: [Int] = []
        let recorder = app.recorder
        application.stopProcess = {
            drawsBeforeStop.append(recorder.drawCount)
            replaceWithNonTerminal(slave, by: pipeReadEnd)
        }
        let loop = Task { try await application.run() }

        try await waitForLoop(loop)

        XCTAssertEqual(drawsBeforeStop.count, 1, "最初の .resize で呼び出した SuspendAction で一時停止していない")
        XCTAssertEqual(app.recorder.drawCount, drawsBeforeStop.first, "再開に失敗した後も描いた")
    }

    // MARK: - 補助

    /// 問い合わせを送らず、代替画面へも切り替えない設定。
    private var testOptions: ApplicationOptions {
        ApplicationOptions(
            usesAlternateScreen: false,
            usesBracketedPaste: false,
            usesKeyboardProtocol: false
        )
    }

    /// 条件が満たされるまで待つ。
    ///
    /// - Parameters:
    ///   - timeout: 待つ秒数の上限。
    ///   - condition: 満たされたかを返す処理。
    /// - Returns: 時間内に満たされれば `true`。
    private func waitUntil(timeout: Double = 5, condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() > deadline { return false }
            // `Thread.sleep` で待つと、アクタが止まってイベントループが進まない。
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        return true
    }
}

/// `descriptor` の番号が `replacement` を指すようにし、`replacement` を閉じる。
///
/// - Parameters:
///   - descriptor: 端末デバイスでなくするファイル記述子。
///   - replacement: `descriptor` の番号へ複製する、端末デバイスでないファイル記述子。
/// - Postcondition: `descriptor` は、`isatty(3)` が偽になる。
private func replaceWithNonTerminal(_ descriptor: Int32, by replacement: Int32) {
    _ = dup2(replacement, descriptor)
    _ = close(replacement)
}

/// `BodyCallingView` が `View.body` の中で呼び出すもの。
private enum BodyCall {
    case none
    case copy
    case suspend
    case setWindowTitle
    case setCursorShape
}

// `State` を付けたプロパティに置きたくなるが、`View.body` の中で書き込むことになり、`State` が禁じる描画の中での代入になる。
/// テスト用の `View` と `TerminalApp` に準拠する型が、起きたことを書き込むクラス。
@MainActor
private final class ActionRecorder {
    /// 起きたことを、起きた順に文字列で並べたもの。
    var records: [String] = []
    /// `CopyToClipboardAction` が返した値。返した順に並ぶ。
    var copyResults: [Bool] = []
    /// `TerminalApp.handle(_:)` が受け取ったキーの文字。受け取った順に並ぶ。
    var handledKeys: [String] = []
    /// `TerminalApp.body` が評価された回数。
    var drawCount = 0
    /// `BodyCallingView` が `View.body` の中で呼び出すもの。
    var callsInBody = BodyCall.none
}

/// フォーカスを受け取る `ListView` に、`c` でコピーし、`z` で一時停止し、`w` でウィンドウタイトルを設定し、`b` でカーソルの形を変え、`t` で `View.onChange(of:_:)` が見る値を変える `View.onKeyPress(_:action:)` を付けた `View`。
private struct ActionListView: View {
    /// 起きたことを書き込む先。
    let recorder: ActionRecorder

    @State private var listState = ListState()
    @State private var toggled = false
    @Environment(\.copyToClipboard) private var copyToClipboard
    @Environment(\.suspend) private var suspend
    @Environment(\.setWindowTitle) private var setWindowTitle
    @Environment(\.setCursorShape) private var setCursorShape

    var body: some View {
        let recorder = self.recorder
        let toggle = $toggled
        return ListView(items: ["項目"], state: listState)
            .onKeyPress(.character("c")) {
                recorder.copyResults.append(copyToClipboard("項目"))
                return .handled
            }
            .onKeyPress(.character("z")) {
                suspend()
                return .handled
            }
            .onKeyPress(.character("w")) {
                setWindowTitle("題名")
                return .handled
            }
            .onKeyPress(.character("b")) {
                setCursorShape(.bar)
                return .handled
            }
            .onKeyPress(.character("t")) {
                toggle.wrappedValue.toggle()
                return .handled
            }
            .onChange(of: toggled) {
                suspend()
            }
    }
}

/// `ActionRecorder.callsInBody` に従って、`View.body` の中で `CopyToClipboardAction`・`SuspendAction`・`SetWindowTitleAction`・`SetCursorShapeAction` のどれかを呼び出す `View`。
private struct BodyCallingView: View {
    /// 起きたことを書き込む先。
    let recorder: ActionRecorder

    @Environment(\.copyToClipboard) private var copyToClipboard
    @Environment(\.suspend) private var suspend
    @Environment(\.setWindowTitle) private var setWindowTitle
    @Environment(\.setCursorShape) private var setCursorShape

    var body: some View {
        switch recorder.callsInBody {
        case .none:
            break
        case .copy:
            recorder.copyResults.append(copyToClipboard("文字列"))
        case .suspend:
            suspend()
        case .setWindowTitle:
            setWindowTitle("題名")
        case .setCursorShape:
            setCursorShape(.bar)
        }
        return Text("本文")
    }
}

/// `Application` に結び付けずに作る、`Environment` を付けたプロパティを持つ型。
@MainActor
private struct EnvironmentHolder {
    @Environment(\.copyToClipboard) var copyToClipboard
    @Environment(\.suspend) var suspend
    @Environment(\.setWindowTitle) var setWindowTitle
    @Environment(\.setCursorShape) var setCursorShape
}

/// `y` を受け取った `TerminalApp.handle(_:)` で `hi` をコピーし、`n` でウィンドウタイトルを設定し、`m` でカーソルの形を変え、`ActionListView` を描き、`q` で終了する `TerminalApp` に準拠する型。
private struct EnvironmentApp: TerminalApp {

    /// 起きたことを書き込む先。
    let recorder = ActionRecorder()
    /// `Application` を終了するかどうか。
    @State private(set) var isFinished = false

    @Environment(\.copyToClipboard) private var copyToClipboard
    @Environment(\.setWindowTitle) private var setWindowTitle
    @Environment(\.setCursorShape) private var setCursorShape

    var body: some View {
        recorder.drawCount += 1
        return ActionListView(recorder: recorder)
    }

    @Environment(\.suspend) private var suspend

    /// `SuspendAction` を呼び出す。
    func suspendNow() {
        suspend()
    }

    func handle(_ event: InputEvent) -> EventResult {
        guard case .key(let keyEvent) = event, case .character(let character) = keyEvent.key else {
            return .ignored
        }
        recorder.handledKeys.append(String(character))
        switch character {
        case "y":
            recorder.copyResults.append(copyToClipboard("hi"))
            return .handled
        case "n":
            setWindowTitle("ハンドル")
            return .handled
        case "m":
            setCursorShape(.underline)
            return .handled
        case "q":
            isFinished = true
            return .handled
        default:
            return .ignored
        }
    }
}

/// 最初の `.resize` を受け取った `TerminalApp.handle(_:)` で `SuspendAction` を呼び出す `TerminalApp` に準拠する型。
private struct FirstResizeSuspendingApp: TerminalApp {

    /// 起きたことを書き込む先。
    let recorder = ActionRecorder()

    @State private var hasResized = false
    @Environment(\.suspend) private var suspend

    var body: some View {
        recorder.drawCount += 1
        return Text("本文")
    }

    func handle(_ event: InputEvent) -> EventResult {
        guard case .resize = event, !hasResized else { return .ignored }
        hasResized = true
        suspend()
        return .handled
    }
}
