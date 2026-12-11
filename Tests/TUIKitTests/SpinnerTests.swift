import Foundation
import XCTest
@testable import TUIKit

@MainActor
final class SpinnerTests: XCTestCase {

    /// 組み込みの `SpinnerStyle` は、`DisplayWidth.AmbiguousWidth` によらず、どの文字列も `Cell` 1 個分を占める。
    func testBuiltInStylesOccupyOneCellRegardlessOfAmbiguousWidth() async {
        for style in [SpinnerStyle.braille, SpinnerStyle.line] {
            for ambiguous in [DisplayWidth.AmbiguousWidth.narrow, .wide] {
                for frame in style.frames {
                    XCTAssertEqual(
                        DisplayWidth.width(of: frame, ambiguous: ambiguous),
                        1,
                        "\(frame) が \(ambiguous) で Cell 1 個分にならない"
                    )
                }
            }
        }
    }

    /// 文字列の並びが空なら、`SpinnerStyle.braille` の並びを使う。
    func testEmptyFramesFallBackToBraille() async {
        XCTAssertEqual(SpinnerStyle(frames: [], interval: 1).frames, SpinnerStyle.braille.frames)
    }

    /// 文字列に含まれる改行を、空白 1 文字に置き換える。
    func testNewlinesInFramesBecomeSpaces() async {
        let style = SpinnerStyle(frames: ["a\nb", "c\r\nd", "e"], interval: 1)
        XCTAssertEqual(style.frames, ["a b", "c d", "e"])
    }

    /// 秒数が 0 以下か有限でなければ、`SpinnerStyle.braille` の秒数を使う。
    func testInvalidIntervalFallsBackToBraille() async {
        for interval in [0, -1, Double.nan, .infinity, -.infinity] {
            XCTAssertEqual(
                SpinnerStyle(frames: ["a"], interval: interval).interval,
                SpinnerStyle.braille.interval,
                "\(interval) を置き換えない"
            )
        }
    }

    /// `tick` 回進めた位置の文字列を描き、最後まで進めたら先頭に戻る。
    func testDrawsFrameAtTickAndWrapsAround() async {
        let style = SpinnerStyle.line
        XCTAssertEqual(render(SpinnerFrame(style: style, tick: 0), width: 1), "|")
        XCTAssertEqual(render(SpinnerFrame(style: style, tick: 2), width: 1), "-")
        XCTAssertEqual(render(SpinnerFrame(style: style, tick: 5), width: 1), "/")
        XCTAssertEqual(render(SpinnerFrame(style: style, tick: -1), width: 1), "\\")
    }

    /// 幅は、いちばん多くの `Cell` を占める文字列に合わせ、`RenderContext.ambiguousWidth` で数える。
    func testWidthIsWidestFrameCountedWithAmbiguousWidth() async {
        let style = SpinnerStyle(frames: ["…", "."], interval: 1)
        let frame = SpinnerFrame(style: style, tick: 1)
        let proposal = Size(width: 10, height: 10)
        let screen = Rect(origin: Point(x: 0, y: 0), size: proposal)

        let narrow = frame.sizeThatFits(proposal, context: RenderContext(screen: screen, ambiguousWidth: .narrow))
        let wide = frame.sizeThatFits(proposal, context: RenderContext(screen: screen, ambiguousWidth: .wide))

        XCTAssertEqual(narrow, Size(width: 1, height: 1))
        XCTAssertEqual(wide, Size(width: 2, height: 1))
    }

    /// どの文字列を描いている間も、横に並べた `View` の位置は変わらない。
    func testNeighborDoesNotShiftBetweenFrames() async {
        let style = SpinnerStyle(frames: ["…", "."], interval: 1)
        for ambiguous in [DisplayWidth.AmbiguousWidth.narrow, .wide] {
            let columns = (0..<style.frames.count).map { tick in
                var buffer = Buffer(size: Size(width: 6, height: 1), ambiguousWidth: ambiguous)
                let view = HStack {
                    SpinnerFrame(style: style, tick: tick)
                    Text("X")
                }
                view.renderAsRoot(into: &buffer, rect: buffer.bounds)
                return (0..<buffer.size.width).first { buffer[$0, 0].character == "X" }
            }
            XCTAssertNotNil(columns[0])
            XCTAssertEqual(columns[0], columns[1], "\(ambiguous) で X の位置がずれる")
        }
    }

    /// 描かれている間、`SpinnerStyle.interval` ごとに次の文字列へ進む。
    func testAdvancesWhileDrawn() async {
        let style = SpinnerStyle(frames: ["a", "b"], interval: 0.01)
        let harness = FocusHarness(size: Size(width: 1, height: 1)) {
            VStack { Spinner(style: style) }
        }
        XCTAssertEqual(harness.line(0), "a")

        let advanced = await waitUntilLine(of: harness, isNot: "a")
        XCTAssertTrue(advanced, "Spinner が次の文字列へ進まない")
    }

    /// `Spinner.style` を差し替えると、差し替えた後の `SpinnerStyle.interval` で進む。
    func testRestartsWithNewIntervalWhenStyleChanges() async {
        var style = SpinnerStyle(frames: ["a", "b"], interval: 60)
        let harness = FocusHarness(size: Size(width: 1, height: 1)) {
            VStack { Spinner(style: style) }
        }
        XCTAssertEqual(harness.line(0), "a")

        style = SpinnerStyle(frames: ["x", "y"], interval: 0.01)
        harness.draw()
        XCTAssertEqual(harness.line(0), "x")

        let advanced = await waitUntilLine(of: harness, isNot: "x")
        XCTAssertTrue(advanced, "差し替えた後も、前の interval で進めている")
    }

    /// `Spinner.style` の文字列の並びだけを差し替えると、それまで進めた回数から続ける。
    func testKeepsTickWhenOnlyFramesChange() async throws {
        var style = SpinnerStyle(frames: ["a", "b", "c"], interval: 0.01)
        let harness = FocusHarness(size: Size(width: 1, height: 1)) {
            VStack { Spinner(style: style) }
        }
        let advanced = await waitUntilLine(of: harness, isNot: "a")
        XCTAssertTrue(advanced, "Spinner が次の文字列へ進まない")
        let index = try XCTUnwrap(["a", "b", "c"].firstIndex(of: harness.line(0)))

        style = SpinnerStyle(frames: ["x", "y", "z"], interval: 0.01)
        harness.draw()

        XCTAssertEqual(["x", "y", "z"].firstIndex(of: harness.line(0)), index)
    }

    /// `SpinnerStyle.interval` がナノ秒に直して `UInt64` に収まらないほど大きくても、止まらずに描く。
    func testHugeIntervalDoesNotTrap() async {
        let style = SpinnerStyle(frames: ["a", "b"], interval: 1e11)
        let harness = FocusHarness(size: Size(width: 1, height: 1)) {
            VStack { Spinner(style: style) }
        }
        try? await Task.sleep(nanoseconds: 50_000_000)
        harness.draw()

        XCTAssertEqual(harness.line(0), "a")
    }

    /// `Application.run()` のイベントループの中で、入力が無くても次の文字列へ進む。
    func testAdvancesInsideEventLoop() async throws {
        let pty = try DrainedPseudoTerminal()
        defer { pty.close() }

        let application = Application(
            root: SpinnerApp(),
            options: ApplicationOptions(usesAlternateScreen: false, usesBracketedPaste: false, usesKeyboardProtocol: false),
            terminal: pty.terminal()
        )
        let loop = Task { try await application.run() }

        let deadline = Date().addingTimeInterval(5)
        while !pty.output.contains("Z"), Date() < deadline {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        XCTAssertTrue(pty.output.contains("Z"), "イベントループの中で Spinner が次の文字列へ進まない")

        pty.write(UInt8(ascii: "q"))
        try await waitForLoop(loop)
    }

    // MARK: - SpinnerSchedule

    /// 経った秒数を間隔で割った回数と、次の区切りまでの秒数を返す。
    func testScheduleCountsTicksFromElapsedSeconds() async {
        let start = SpinnerSchedule(elapsed: 0, interval: 0.1)
        XCTAssertEqual(start.ticks, 0)
        XCTAssertEqual(start.secondsUntilNextTick, 0.1, accuracy: 1e-9)

        let middle = SpinnerSchedule(elapsed: 0.35, interval: 0.1)
        XCTAssertEqual(middle.ticks, 3)
        XCTAssertEqual(middle.secondsUntilNextTick, 0.05, accuracy: 1e-9)
    }

    /// 起きるのが遅れても、次に起きる時刻は回り始めた時刻からの区切りに揃い、遅れを積み重ねない。
    func testScheduleDoesNotAccumulateLateWakeups() async {
        let late = SpinnerSchedule(elapsed: 0.98, interval: 0.1)
        XCTAssertEqual(late.ticks, 9)
        XCTAssertEqual(late.secondsUntilNextTick, 0.02, accuracy: 1e-9)
    }

    /// 回数が `Int` に収まらないほど間隔が短くても、トラップせずに `Int.max` で止まる。
    func testScheduleSaturatesTicksForTinyInterval() async {
        let schedule = SpinnerSchedule(elapsed: 1, interval: .leastNonzeroMagnitude)
        XCTAssertEqual(schedule.ticks, Int.max)
        XCTAssertEqual(schedule.secondsUntilNextTick, 0)
    }

    /// 負の経過秒数は 0 として扱う。
    func testScheduleTreatsNegativeElapsedAsZero() async {
        XCTAssertEqual(SpinnerSchedule(elapsed: -1, interval: 0.1), SpinnerSchedule(elapsed: 0, interval: 0.1))
    }

    /// `harness` を描き直しながら、0 行目が `text` でなくなるまで待つ。
    ///
    /// - Parameters:
    ///   - harness: 描き直す `FocusHarness`。
    ///   - text: 0 行目がこれでなくなるのを待つ文字列。
    /// - Returns: 5 秒以内に `text` でなくなれば `true`。
    private func waitUntilLine<V: View>(of harness: FocusHarness<V>, isNot text: String) async -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            // `Thread.sleep` で待つと、アクタが止まって `View.task(_:)` の `Task` が進まない。
            try? await Task.sleep(nanoseconds: 5_000_000)
            harness.draw()
            if harness.line(0) != text { return true }
        }
        return false
    }

    /// `view` を幅 `width`、高さ 1 の `Buffer` へ描いた文字列を返す。
    ///
    /// - Parameters:
    ///   - view: 描く `View`。
    ///   - width: `Buffer` の幅。
    /// - Returns: 描いた行の文字列。
    private func render(_ view: some View, width: Int) -> String {
        var buffer = Buffer(size: Size(width: width, height: 1))
        view.renderAsRoot(into: &buffer, rect: buffer.bounds)
        return buffer.debugText()
    }
}

/// `Q` と `Z` を交互に描く `Spinner` だけを置き、`q` で終了する `TerminalApp` に準拠する型。
private struct SpinnerApp: TerminalApp {
    /// `Application` を終了するかどうか。
    @State private(set) var isFinished = false

    var body: some View {
        Spinner(style: SpinnerStyle(frames: ["Q", "Z"], interval: 0.01))
    }

    func handle(_ event: InputEvent) -> EventResult {
        guard case .key(let keyEvent) = event, keyEvent.key == .character("q") else { return .ignored }
        isFinished = true
        return .handled
    }
}
