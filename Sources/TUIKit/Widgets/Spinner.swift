/// ``SpinnerStyle/braille`` が順に描く文字列。
private let brailleFrames = ["⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏"]
/// ``SpinnerStyle/braille`` が次の文字列へ進めるまでの秒数。
private let brailleInterval = 0.08

/// ``Spinner`` が順に描く文字列の並びと、次の文字列へ進めるまでの秒数。
public struct SpinnerStyle: Hashable, Sendable {
    /// 順に描く文字列。
    ///
    /// 最後まで描いたら先頭に戻る。
    public private(set) var frames: [String]
    /// 次の文字列へ進めるまでの秒数。
    public private(set) var interval: Double

    /// 文字列の並びと秒数を指定して作る。
    ///
    /// - Parameters:
    ///   - frames: 順に描く文字列。
    ///   - interval: 次の文字列へ進めるまでの秒数。
    /// - Postcondition: `frames` が空なら、``SpinnerStyle/braille`` の文字列の並びになる。
    /// - Postcondition: 文字列に含まれる改行は、空白 1 文字に置き換わる。
    /// - Postcondition: `interval` が 0 以下か有限でなければ、``SpinnerStyle/braille`` の秒数になる。
    /// - Note: `interval` を短くするほど再描画が増え、CPU を多く使う。
    public init(frames: [String], interval: Double) {
        self.frames = frames.isEmpty
            ? brailleFrames
            : frames.map { String($0.map { $0.isNewline ? " " : $0 }) }
        self.interval = interval > 0 && interval.isFinite ? interval : brailleInterval
    }

    /// ブライユ点字で、点が円を描くように回る並び。
    ///
    /// - Note: 端末エミュレータのフォントによっては、ブライユ点字の点が欠けたり、幅がずれたりする。そのときは ``SpinnerStyle/line`` を使う。
    public static let braille = SpinnerStyle(frames: brailleFrames, interval: brailleInterval)

    /// ASCII の `|` `/` `-` `\` で、棒が回る並び。
    public static let line = SpinnerStyle(frames: ["|", "/", "-", "\\"], interval: 0.1)

    /// `tick` 回進めたときに描く文字列を返す。
    ///
    /// - Parameters:
    ///   - tick: 最初の文字列から進めた回数。負なら、最初の文字列から逆向きに戻した回数。
    /// - Returns: ``SpinnerStyle/frames`` を `tick` 回進めた位置の文字列。
    func frame(at tick: Int) -> String {
        let remainder = tick % frames.count
        return frames[remainder < 0 ? remainder + frames.count : remainder]
    }

    /// ``SpinnerStyle/frames`` のうち、いちばん多くの ``Cell`` を占める文字列の ``Cell`` の数を返す。
    ///
    /// - Parameters:
    ///   - ambiguous: ``Cell`` の数を数えるときに使う ``DisplayWidth/AmbiguousWidth``。
    /// - Returns: 各文字列の `DisplayWidth.width(of: String, ambiguous: AmbiguousWidth)` の戻り値の最大値。
    func width(ambiguous: DisplayWidth.AmbiguousWidth) -> Int {
        frames.map { DisplayWidth.width(of: $0, ambiguous: ambiguous) }.max() ?? 0
    }
}

/// 終わりの分からない処理を待っている間、文字列を一定の間隔で切り替えて描く ``View``。
///
/// ```swift
/// struct LoadingView: View {
///     var body: some View {
///         HStack {
///             Spinner()
///             Text("読み込んでいます")
///         }
///     }
/// }
/// ```
///
/// 文字列はティントカラーで描く。
///
/// - Invariant: 幅は ``SpinnerStyle/frames`` のうち、いちばん多くの ``Cell`` を占める文字列に合わせる。どの文字列を描いている間も幅が変わらないので、横に並べた ``View`` の位置はずれない。``Cell`` の数は ``RenderContext/ambiguousWidth`` で数える。
/// - Note: 描かれている間は、``SpinnerStyle/interval`` ごとに再描画する。描かれなくなると止まり、次に描かれたときは最初の文字列から始める。描かれなくなるとは、``View/task(_:)`` と同じく、この ``View`` の記憶域が捨てられること。
/// - Note: ``Spinner/style`` を差し替えても、それまで進めた回数から続ける。``SpinnerStyle/interval`` が変わったときは、差し替えた時点から新しい間隔で進める。
public struct Spinner: View {
    /// 描く文字列の並びと、次の文字列へ進めるまでの秒数。
    public var style: SpinnerStyle

    /// 最初の文字列から進めた回数。
    @State private var tick = 0

    /// 描く文字列の並びを指定して作る。
    ///
    /// - Parameters:
    ///   - style: 描く文字列の並びと、次の文字列へ進めるまでの秒数。
    public init(style: SpinnerStyle = .braille) {
        self.style = style
    }

    /// ``Spinner/style`` の文字列を ``SpinnerStyle/interval`` ごとに切り替えて描く ``View``。
    public var body: some View {
        let interval = style.interval
        let tick = $tick
        return SpinnerFrame(style: style, tick: self.tick)
            .task(id: interval) {
                await Self.advance(tick, every: interval)
            }
    }

    /// 打ち切られるまで、呼び出したときの `tick` に、呼び出してから経った秒数を `interval` で割った回数を足して `tick` へ書き込む。
    ///
    /// - Parameters:
    ///   - tick: 回数の書き込み先。
    ///   - interval: 回数を 1 つ増やすまでの秒数。
    @MainActor
    private static func advance(_ tick: Binding<Int>, every interval: Double) async {
        let start = monotonicSeconds()
        let base = tick.wrappedValue
        var schedule = SpinnerSchedule(elapsed: 0, interval: interval)
        while true {
            // `min(_:_:)` を外したくなるが、そうすると `interval` が大きいとき、ナノ秒に直した値が `UInt64` に収まらずトラップする。
            let seconds = min(schedule.secondsUntilNextTick, maximumSleepSeconds)
            do {
                try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            } catch {
                return
            }
            // `Task.sleep(nanoseconds:)` が打ち切りで投げるので確かめずに書き込みたくなるが、眠り終えた直後に打ち切られると投げずに戻る。`View.task(id:_:)` が始め直した直後に、前の `Task` が前の間隔で数えた回数を書き込み、コマが前後に揺れる。
            if Task.isCancelled { return }
            // 眠るたびに 1 つ足したくなるが、そうすると起きるのが遅れた分が積み重なり、間隔が `interval` より長くなっていく。
            schedule = SpinnerSchedule(elapsed: monotonicSeconds() - start, interval: interval)
            let next = base &+ schedule.ticks
            // 比べずに書き込みたくなるが、`interval` が `maximumSleepSeconds` より長いと、回数が変わらないまま起きるたびに同じ値を書き込み、そのたびに再描画する。
            if next != tick.wrappedValue {
                tick.wrappedValue = next
            }
        }
    }
}

/// `Spinner.advance(_:every:)` が 1 回の `Task.sleep(nanoseconds:)` で眠る秒数の上限。
private let maximumSleepSeconds: Double = 60

/// ``Spinner`` が回り始めてから経った秒数で決まる、進めた回数と、次に進めるまでの秒数。
struct SpinnerSchedule: Equatable {
    /// 回り始めてから進めた回数。
    let ticks: Int
    /// 次に回数を 1 つ増やすまでの秒数。
    let secondsUntilNextTick: Double

    /// 経った秒数と間隔から作る。
    ///
    /// - Parameters:
    ///   - elapsed: 回り始めてから経った秒数。負なら 0 として扱う。
    ///   - interval: 回数を 1 つ増やすまでの秒数。
    /// - Precondition: `interval` は 0 より大きい。
    /// - Postcondition: 回数が `Int.max` を超えるときは、``SpinnerSchedule/ticks`` は `Int.max` になる。
    init(elapsed: Double, interval: Double) {
        let elapsed = max(0, elapsed)
        let ratio = elapsed / interval
        ticks = ratio < Double(Int.max) ? Int(ratio) : Int.max
        secondsUntilNextTick = max(0, (Double(ticks) + 1) * interval - elapsed)
    }
}

/// ``SpinnerStyle`` を決まった回数だけ進めた文字列を描く ``View``。
struct SpinnerFrame: PrimitiveView {
    /// 描く文字列の並び。
    var style: SpinnerStyle
    /// 最初の文字列から進めた回数。
    var tick: Int

    /// 高さ 1 で、``SpinnerStyle/frames`` のうちいちばん多くの ``Cell`` を占める文字列の幅を返す。
    ///
    /// - Parameters:
    ///   - proposal: ``RenderContext/sizeThatFits(of:slot:proposal:)`` の `proposal` 引数に渡された ``Size``。
    ///   - context: ``RenderContext/ambiguousWidth`` を読む ``RenderContext``。
    /// - Returns: 幅と高さを `proposal` で切り詰めた ``Size``。
    func sizeThatFits(_ proposal: Size, context: RenderContext) -> Size {
        Size(
            width: min(style.width(ambiguous: context.ambiguousWidth), proposal.width),
            height: min(1, proposal.height)
        )
    }

    /// ``SpinnerFrame/style`` を ``SpinnerFrame/tick`` 回進めた文字列を描画する。
    ///
    /// - Parameters:
    ///   - buffer: 描画先の ``Buffer``。
    ///   - rect: 描画する矩形。使うのは最初の 1 行だけ。
    ///   - context: 文字列の ``Style`` を決める ``RenderContext``。
    func render(into buffer: inout Buffer, rect: Rect, context: RenderContext) {
        guard rect.width > 0, rect.height > 0 else { return }
        context.recordHitRegion(rect)
        buffer.write(
            style.frame(at: tick),
            at: rect.origin,
            style: context.colors.tintStyle(),
            clippedTo: rect
        )
    }

    /// ``RenderContext`` のメソッドに ``View`` を渡さないので、何もしない。
    ///
    /// - Parameters:
    ///   - visitor: 渡しうる ``View`` を受け取る ``ViewVisitor``。
    func visitChildren(_ visitor: ViewVisitor) {}
}
