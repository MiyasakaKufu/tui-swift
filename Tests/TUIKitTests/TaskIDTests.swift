import Foundation
import XCTest
@testable import TUIKit

/// `View.task(id:_:)` の `Task` を始め直す条件を確かめる。
@MainActor
final class TaskIDTests: XCTestCase {

    /// `id` が変わると、前の `Task` を打ち切り、新しい `Task` を始める。
    func testRestartsTaskWhenIDChanges() async {
        let recorder = TaskIDRecorder()
        let harness = FocusHarness(size: Size(width: 1, height: 1)) {
            VStack { recorder.makeView() }
        }
        let started = await waitUntil { recorder.records == ["start:0"] }
        XCTAssertTrue(started, "View.task(id:_:) の Task が始まらない")

        recorder.id = 1
        harness.draw()
        let restarted = await waitUntil { recorder.records.count == 3 }
        XCTAssertTrue(restarted, "id が変わっても Task を始め直さない")

        XCTAssertEqual(Set(recorder.records), ["start:0", "end:0:cancelled=true", "start:1"])
    }

    /// `Optional` の `id` が `nil` から値へ、値から `nil` へ変わるたびに、`Task` を始め直す。
    func testRestartsTaskWhenOptionalIDChangesToAndFromNil() async {
        let recorder = TaskIDRecorder()
        recorder.id = nil
        let harness = FocusHarness(size: Size(width: 1, height: 1)) {
            VStack { recorder.makeView() }
        }
        let started = await waitUntil { recorder.records == ["start:nil"] }
        XCTAssertTrue(started, "View.task(id:_:) の Task が始まらない")

        recorder.id = 1
        harness.draw()
        let toValue = await waitUntil { recorder.records.contains("start:1") }
        XCTAssertTrue(toValue, "id が nil から値に変わっても Task を始め直さない")

        recorder.id = nil
        harness.draw()
        let toNil = await waitUntil { recorder.records.filter { $0 == "start:nil" }.count == 2 }
        XCTAssertTrue(toNil, "id が値から nil に変わっても Task を始め直さない")
    }

    /// `id` が変わらなければ、再描画しても `Task` を始め直さない。
    func testDoesNotRestartTaskWhenIDIsUnchanged() async {
        let recorder = TaskIDRecorder()
        let harness = FocusHarness(size: Size(width: 1, height: 1)) {
            VStack { recorder.makeView() }
        }
        let started = await waitUntil { recorder.records == ["start:0"] }
        XCTAssertTrue(started, "View.task(id:_:) の Task が始まらない")

        for _ in 0..<3 { harness.draw() }
        try? await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertEqual(recorder.records, ["start:0"])
    }

    /// `Optional` の `id` が `nil` のまま変わらなければ、再描画しても `Task` を始め直さない。
    func testDoesNotRestartTaskWhenOptionalIDStaysNil() async {
        let recorder = TaskIDRecorder()
        recorder.id = nil
        let harness = FocusHarness(size: Size(width: 1, height: 1)) {
            VStack { recorder.makeView() }
        }
        let started = await waitUntil { recorder.records == ["start:nil"] }
        XCTAssertTrue(started, "View.task(id:_:) の Task が始まらない")

        for _ in 0..<3 { harness.draw() }
        try? await Task.sleep(nanoseconds: 50_000_000)

        XCTAssertEqual(recorder.records, ["start:nil"])
    }

    /// 条件が満たされるまで待つ。
    ///
    /// - Parameters:
    ///   - condition: 満たされたかを返す処理。
    /// - Returns: 5 秒以内に満たされれば `true`。
    private func waitUntil(condition: () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(5)
        while !condition() {
            if Date() > deadline { return false }
            // `Thread.sleep` で待つと、アクタが止まって `View.task(id:_:)` の `Task` が進まない。
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        return true
    }
}

/// `View.task(id:_:)` に渡す `id` を持ち、`Task` が始まったことと終わったことを書き込むクラス。
@MainActor
private final class TaskIDRecorder {
    /// `View.task(id:_:)` に渡す値。
    var id: Int? = 0
    /// 起きたことを、起きた順に文字列で並べたもの。
    var records: [String] = []

    /// 今の `TaskIDRecorder.id` を渡して `View.task(id:_:)` を付けた `View` を返す。
    ///
    /// - Returns: `Task` の中で始まりと終わりを書き込む `View`。
    func makeView() -> some View {
        let id = self.id
        let label = id.map(String.init) ?? "nil"
        return Text("x").task(id: id) {
            self.records.append("start:\(label)")
            try? await Task.sleep(nanoseconds: 60_000_000_000)
            self.records.append("end:\(label):cancelled=\(Task.isCancelled)")
        }
    }
}
