# 用語集

このリポジトリの issue・コード・DocC・`//` コメント・コミットログ・PR で、下の表の「指すもの」を書くときは、「書き方」のとおりに書く。

## 書き方の規則

1. 1 つのものに 1 つの書き方を使い、同じ書き方を別のものに使わない。
2. 使っている意味のほかに、外部（国語辞典・JIS・Swift と SwiftUI の文書）で定着した別の意味を持つ語を、用語に使わない。語義の 1 つが使っている意味と一致していても使わない。例外は規則 7 の語だけ。
3. 「状態」「値」「内容」「処理」「設定」「結果」「種類」「部分」「仕組み」「機構」「機能」などの抽象語を、指すものを書かずに使わない。指すものにコードの名前があれば、その名前をバッククォートで囲んで書く。
4. 「〜者」「〜側」のように相手のある語は、相手を書く（「TUIKit を使う開発者」「TUIKit アプリを端末エミュレータで操作する人」）。
5. 比喩を用語に使わない。木構造にたとえた語（親、子、ルート、木、ツリー）も使わない。`View` どうしの関係は、`RenderContext` のメソッドに `child` 引数として渡す `View` と、`context` 引数で `RenderContext` を受け取る `View` で書く。「呼び出し元」「呼び出し先」は使わない。
6. `Sources/TUIKit/` ディレクトリの Swift の宣言は、型名・名前・引数ラベルまで書く。多重定義があれば引数の型も書く（`View.padding(_: EdgeInsets)`）。プロトコルの要件と、同じプロトコルの extension にあるデフォルトの実装の組（`View.sizeThatFits(_:context:)` など）は、名前が要件を指す。
7. 次の Swift の語は、The Swift Programming Language が定義する意味でだけ使う。宣言（declaration）、型（type）、メソッド（method）、プロパティ（property）、インスタンスプロパティ（instance property）、イニシャライザ（initializer）、関連型（associated type）、デフォルトの実装（default implementation）、返す（return。Return Statement の節が述べる、式の値を呼び出し元へ出す意味。制御が呼び出し元へ戻る意味には使わない）。訳語は Apple Developer の日本語版に合わせた。「ケース」「既定」「実装」（単独）は使わない。
8. 次の語は、POSIX（The Open Group Base Specifications）が定義する意味でだけ使う。端末デバイス（terminal device）。訳語は Apple Developer の日本語版に合わせた。
9. 「端末」を単独で使わない。指すものに応じて「端末デバイス」か「端末エミュレータ」で書き、両方を指すときは 2 つを並べて書く。
10. 関数・メソッドなど実行されるコードを動かすことは「呼び出す」「呼び出し」で書き、「呼ぶ」「呼ばれる」は使わない。目的語には、動かすコード（メソッドなど）を書く。
11. 次の書き方は、規則 2 に合わないが、ほかに書き方がないため例外として使う。
    - 「プロセス」: 「手順」「過程」の意味も持つが、使う文の中ではその意味で通らない。
    - 「TUIKit を使う開発者」: 「開発」「デベロッパ」の別の意味が残るが、コードの名前でも書けない。
12. 規則 2 と規則 5 は、表の「指すもの」と「補足」に書く語にも当てる。ただし、辞書に別の語義があるかではなく、使う文の中でほかの語義に読まれないかで判定する。使い方にあたる語義が辞書にない語（「読む」など）は使わない。
13. 読み違いを防ぐために語を足したときは、足した語ごとに、(0) 足さなくても読み違いが起きるか、(1) 足した語が書きたいことから外れていないか、(2) 足した語が別の読みを加えていないかを、その語を使う文の中で確かめる。

## プログラムとイベントループ

| 指すもの | 書き方 | 補足 |
|---|---|---|
| TUIKit を使う開発者が書き、`@main` を付けるか、別の型のメソッドから起動する型 | `TerminalApp` に準拠する型 | |
| 端末デバイスを raw モードにし、`InputReader` が端末デバイスから受け取ったバイト列を `InputEvent` にすることと `Buffer` を端末デバイスへ書き出すことを繰り返し、終了時に端末デバイスの termios と、端末エミュレータへ送ったモードを元に戻す型 | `Application` | internal。作るのは `TerminalApp.run()` だけ。public な宣言の DocC・README では、この型を主語にせず、イベントループで書く |
| `TerminalApp.run()` が端末デバイスを raw モードにしてから元に戻すまでの間、`InputEvent` を `View` と `TerminalApp.handle(_:)` へ渡すことと画面の更新を繰り返すループ | イベントループ | internal の `Application.run()` が回す |
| 端末デバイスへの書き出しと termios の書き換え、端末エミュレータへ送るモードの切り替えを行う型 | `Terminal` | |
| `Terminal.inputDescriptor`・`Terminal.outputDescriptor` がつながり、`isatty` が真になる文字デバイス（POSIX の terminal device） | 端末デバイス | |
| DEC VT102 などの機器を模倣し、端末デバイスへ書き出されたバイト列を解釈して表示するプログラム（xterm など）。端末デバイスが POSIX の pseudo-terminal の subsidiary device のときは、対になる manager device を操作する | 端末エミュレータ | |
| 動いているプログラム全体 | プロセス | |
| TUIKit を使って作ったプログラム（`Sources/TUIDemo` のデモを含む） | TUIKit アプリ | 「アプリ」を単独で使わない |
| TUIKit を使ってプログラムを書く人 | TUIKit を使う開発者 | |
| TUIKit アプリを端末エミュレータで操作する人 | TUIKit アプリを端末エミュレータで操作する人 | |
| `TerminalApp.options` が返す、`ApplicationOptions.mouseTracking`・`ApplicationOptions.reportsFocus` などのプロパティを持つ、起動時の設定の型 | `ApplicationOptions` | 個々のプロパティは名前で書く |
| イベントループが、`TerminalApp.body` の値の `View` をたどり、レイアウトを計算して `Buffer` へ書き込み、`Renderer` で端末デバイスへ書き出す 1 回 | 画面の更新の 1 回 | internal の `Application.draw()` の 1 回の呼び出し。internal な宣言の DocC・`//` コメントでメソッドを指すときは `Application.draw()` と書く。「描画」は `View.render(into:rect:context:)` で `Buffer` へ書き込む段階を指すので、この意味では使わない |
| `TerminalApp.body` の値で、イベントループが画面の更新のたびに最初にメソッドを呼び出す `View` | `TerminalApp.body` の値の `View` | |

## `View`

| 指すもの | 書き方 | 補足 |
|---|---|---|
| `Text`・`VStack` などが準拠するプロトコル | `View` | |
| `View.body` で別の `View` を返す `View` | `View.body` を持つ `View` | |
| `View.body` を持たず、`View.sizeThatFits(_:context:)`・`View.render(into:rect:context:)`・`PrimitiveView.visitChildren(_:)` を自分で書く `View` | `PrimitiveView` | `View.layoutTraits(context:)` にはデフォルトの実装がある。`PrimitiveView.visitChildren(_:)` には無い |
| `proposal` 引数に渡された `Size` の範囲で、自分の `Size` を返すメソッド | `View.sizeThatFits(_:context:)` | 戻り値は「`View.sizeThatFits(_:context:)` の戻り値」と書く |
| 自分の `LayoutTraits` を返すメソッド | `View.layoutTraits(context:)` | |
| `Buffer` の `Cell` に文字と `Style` を書き込むメソッド | `View.render(into:rect:context:)` | |
| 別の `View` の `View.sizeThatFits(_:context:)`・`View.layoutTraits(context:)`・`View.render(into:rect:context:)` を呼び出すために、`View` が `context` 引数で受け取る型 | `RenderContext` | `View` は、この引数の `RenderContext.sizeThatFits(of:slot:proposal:)`・`RenderContext.layoutTraits(of:slot:)`・`RenderContext.render(_:slot:into:rect:)` に、別の `View` を持つ `ViewList.Element` を `child` 引数として渡して呼び出す。「`child` 引数として渡す `View`」は、`child` 引数の `ViewList.Element` の `View` を指す |
| `TerminalApp.body` の値の `View` から、`RenderContext` のメソッドか `ViewVisitor` に `child` 引数として渡された `ViewList.Element` の `View` を順にたどったときの、`ViewPath.Component` の並び | `ViewPath` | internal。`View.body` の値の `View` は、書いた位置が空の `ViewList.Element` にして `slot` 引数 0 とともに渡す |
| `RenderContext` のメソッドか `ViewVisitor.visit(_:slot:)` に渡された `slot` 引数と、書いた位置または `View.id(_:)` の引数の組（`.element(slot:key:)`） | `ViewPath.Component` | internal |
| `RenderContext` のメソッドに `child` 引数として渡しうる `ViewList.Element` を、`slot` 引数とともに `ViewVisitor` に渡す、`PrimitiveView` の要件のメソッド | `PrimitiveView.visitChildren(_:)` | 画面の更新のたびに、レイアウトの計算と描画より前に呼び出される |
| `PrimitiveView.visitChildren(_:)` で `View` を受け取る型 | `ViewVisitor` | 受け取るメソッドは `ViewVisitor.visit(_:slot:)` |
| `ViewPath` と型が同じ `View` に、画面の更新をまたいで使われ続けるクラス | `ViewNode` | internal。`ViewNode.id` が同じなら、同じ `View` として扱われる |
| `View.id(_:)` に渡した引数。`ViewPath.Component` の `.element(slot:key:)` の `key` に、書いた位置の代わりに入る | `View.id(_:)` の引数 | |
| `ViewBuilder` が作る、要素ごとに書いた位置を持つ `View` の並び | `ViewList` | 要素は `ViewList.Element`。`ViewList.Element` を作れるのは TUIKit の中だけ |
| `ViewBuilder` のクロージャで `View` を書いた位置。クロージャに並べた順番、`if`-`else` のどちらの分岐か、`for` の何回目かで決まる | 書いた位置 | internal の `ViewList.Element.position`。`if` と `for` は、中の `View` の数に関わらず、並べた順番を 1 つだけ使う。`View` を 1 つだけ受け取るプロパティの `View` は、書いた位置が空 |
| `RenderContext` のメソッドか `ViewVisitor.visit(_:slot:)` に、`ViewList.Element` とともに渡す番号。`ViewList.Element` を受け取ったプロパティごとに区別する | `slot` 引数 | 要素の位置は渡さない |
| `View` か `TerminalApp` に準拠する型の格納プロパティに `@State` として付け、そのプロパティを画面の更新をまたいで残す型 | `State` | プロパティは `ViewNode` が持つ。`$` で得る `Binding` は `State.projectedValue` |
| `TextField`・`ListView` のうち、`InputEvent` の `.key`・`.paste` を最初に受け取る `View` がそうであること | フォーカス | 端末エミュレータのウィンドウが入力を受け取ること（`.focus`）は「端末エミュレータのフォーカス」と書き、「フォーカス」を単独で使わない |
| Tab・Shift+Tab・クリック・`@FocusState` を付けたプロパティへの代入でフォーカスが移る `View` | フォーカスを受け取る `View` | 今は `TextField` と `ListView` |
| 端末エミュレータがマウスの位置として `MouseEvent.position` で知らせる、画面上の位置を指す印 | マウスポインタ | 「マウスカーソル」「カーソル」は使わない。「カーソル」は端末エミュレータのカーソルと `TextFieldState.cursor` を指す |
| マウスポインタの位置でいちばん手前に `Buffer` へ書き込んだ `View` と、それを内側に含む `View` | マウスポインタが上にある `View` | `InputEvent` の `.mouse` を当てるのと同じ規則で決める。`.mouse` が届いたときにこの `View` が変わっていれば、`View.onHover(perform:)` のクロージャが呼び出される |
| `ListView` のように項目を並べて描く `View` の、項目 1 つを指すもの | `HitItem` | internal。`RenderContext.withHitItem(_:)` で決め、`HitRegion` に記録する。`.mouse` を受け取る `View` には、その位置にある自分の項目の位置だけが渡る |
| `View` が `View.render(into:rect:context:)` の中で記録した矩形を、次の画面の更新まで保持するクラス | `DrawnRects` | internal。`RenderContext.recordDrawnRect(_:)` で記録する。`ListState` が、一度に表示できる行数を知るために読む |
| `ViewGraph.renderFrame(_:into:ambiguousWidth:beforeRender:)` が `beforeRender` に渡す `View` の一覧の順 | たどった順 | Tab の順と、フォーカスを与える先を決める |
| `View` に準拠する型の格納プロパティに `@FocusState` として付け、フォーカスを持つ `View` を表し、代入でフォーカスを移す型 | `FocusState` | 値は `FocusController` が保持するフォーカスから求める。`$` で得るのは `FocusState.Binding` |
| `Application` が持ち、`ViewGraph` と `FocusController` と `HoverController` と `ApplicationActions` をまとめるクラス | `ApplicationContext` | internal |
| フォーカスを保持し、たどった `View` の一覧からフォーカスを決め、`InputEvent` を `View` へ渡すクラス | `FocusController` | internal。`ViewGraph` を参照しない |
| `MouseEvent` が届くたびにマウスポインタが上にある `View` を決め、変わったら `View.onHover(perform:)` のクロージャを呼び出すクラス | `HoverController` | internal。`ApplicationOptions.mouseTracking` が `.motion` でなければ呼び出さない |
| `ViewGraph` が、`State` などを結び付けるときと描画するときに `View` へ渡すもの | `ViewEnvironment` | internal。今は `FocusController` と `ApplicationActions` を持つ |
| `EnvironmentValues` のプロパティの型で、`Environment` で読み、関数のように呼び出す `CopyToClipboardAction`・`SuspendAction`・`SetWindowTitleAction`・`SetCursorShapeAction` | `EnvironmentValues` の操作 | 個々の型は名前で書く |
| `EnvironmentValues` の操作を呼び出したときに実行する処理を持ち、`ApplicationContext.draw(_:into:ambiguousWidth:present:)` の中での呼び出しでプロセスを止めるクラス | `ApplicationActions` | internal |
| `View` の拡張として定義された `View.padding(_: EdgeInsets)`・`View.border(_:color:title:)` などのメソッド | `View` の拡張メソッド | 個々のメソッドは名前で書く |
| `Sources/TUIKit/Widgets/` ディレクトリにある、`View` に準拠する型 | `ListView`・`TextField`・`ProgressBar`・`Spinner` | まとめて書くときは「`Sources/TUIKit/Widgets/` ディレクトリにある、`View` に準拠する型」 |
| `TextFieldState.cursor`・`ListState.scrollOffset` などを持つクラス | `ListState`・`TextFieldState` | 2 つをまとめる語は置かない |
| 別の場所にあるプロパティの値を取得し、書き換える型 | `Binding` | |
| `TextField` の `text:` 引数と `ListView` の `selection:` 引数に、`Binding` で渡すプロパティ。`TerminalApp` か `View` に準拠する型の、`@State` を付けたプロパティ | `Binding` で渡すプロパティ | |
| `TextFieldState`・`ListState` が持つ、`Binding` で渡さないプロパティ | `TextFieldState.cursor`・`ListState.scrollOffset` など、それぞれの名前 | |
| `View.foregroundStyle(_: Color)`・`View.foregroundStyle(_:_:)` が決め、`RenderContext` のメソッドに `child` 引数として渡す `View` へ伝わるスタイル | 前景スタイル | Apple Developer の日本語版の訳語（`foregroundStyle(_:)`） |
| 前景スタイルのうち、1 番目と 2 番目のスタイル | プライマリレベル・セカンダリレベル | Apple Developer の日本語版の訳語（`foregroundStyle(_:_:)`）。コードでは `HierarchicalShapeStyle.primary`・`HierarchicalShapeStyle.secondary` で指す |
| `View.tint(_:)` が決め、`RenderContext` のメソッドに `child` 引数として渡す `View` へ伝わる色 | ティントカラー | Apple Developer の日本語版の訳語（`tint(_:)` の本文）。要約と節の名前の「色合い」は、一般の色味の意味に読まれるので使わない。決めていなければプライマリレベルの文字色 |
| `RenderContext` が持つ、プライマリレベル・セカンダリレベル・ティントカラー・`View.background(_:)` で塗った背景色 | `ViewColors` | internal。`RenderContext.colors` |

## レイアウト

| 指すもの | 書き方 | 補足 |
|---|---|---|
| `VStack`・`HStack` が中の `View` に `Size` を配ったあとに残る `Size` を、どの割合で引き取るかを表す整数 | `LayoutTraits.horizontalFlex`・`LayoutTraits.verticalFlex` | `axis` に合う方の 1 つだけを指すときは `LayoutTraits.flex(on:)` の値で書く |
| `PaddingView.content` の上下左右に空ける長さ（`Cell` の数で表す） | `EdgeInsets`（`View.padding(_: EdgeInsets)` の引数） | |
| `VStack`・`HStack` が中の `View` に `Size` を配ったあとに残る `Size` | `VStack`・`HStack` が配ったあとに残る `Size` | |
| `RenderContext.sizeThatFits(of:slot:proposal:)` の `proposal` 引数に渡し、`child` 引数の `View` の `View.sizeThatFits(_:context:)` へ届く `Size` | `View.sizeThatFits(_:context:)` の `proposal` 引数 | |

## ディレクトリ

| 指すもの | 書き方 | 補足 |
|---|---|---|
| `Sources/TUIKit/` の下の `App/`・`Input/`・`Render/` などのディレクトリ | `Sources/TUIKit/` の下のディレクトリ名（`App/` など） | パスは末尾の `/` まで書き、「ディレクトリ」と添える |

## `Cell` と `Buffer`

| 指すもの | 書き方 | 補足 |
|---|---|---|
| 端末エミュレータが表示する 1 文字分のます目 | `Cell` | |
| 横方向の長さ | `Cell` の数 | `Size.width`。縦は `Buffer` の行の数（`Size.height`） |
| 横方向の位置 | `Point.x` | 左端が 0 |
| 文字列が端末エミュレータで占める横方向の長さ（`Cell` の数で表す） | `DisplayWidth.width(of: String, ambiguous: AmbiguousWidth)` の戻り値 | |
| East Asian Width が Ambiguous の文字を `Cell` 何個分として扱うか | `DisplayWidth.AmbiguousWidth` | |
| 端末エミュレータが表示する全体を表す `Cell` の二次元配列 | `Buffer` | |
| 直前に書き出した `Buffer` と比べ、変わった `Cell` だけを端末デバイスへ書き出す型 | `Renderer` | |
| 端末デバイスへ書き出す `String` のうち、`hasPrefix(ANSI.escape)` が `true` のもの | `hasPrefix(ANSI.csi)` か `hasPrefix(ANSI.osc)` が `true` の `String` | 定数と関数は `ANSI` にある。`Style` の SGR も `ANSI.csi` から作る |

## `InputEvent` と状態の変化

| 指すもの | 書き方 | 補足 |
|---|---|---|
| `InputReader` が端末デバイスから受け取ったバイト列を `InputParser` が解釈したもの（`.key`・`.mouse` など）か、イベントループが端末デバイスの大きさの変化から作るもの（`.resize`）を表す型 | `InputEvent` | |
| 画面の更新の 1 回で読んだもののうち、代入されたことを `Observation` に知らせるもの | 状態 | `@State` を付けたプロパティ、`ListState`、`TextFieldState`、`@Observable` を付けた型のプロパティ。変わると画面を更新する |
| `TerminalApp` に準拠する型が `InputEvent` を受け取るメソッド | `TerminalApp.handle(_:)` | `TextFieldState.handle(_: InputEvent)` は別の宣言。受け取るのは、どの `View` も処理しなかった `InputEvent` だけ |

## イベントループと `TerminalApp`

| 指すもの | 書き方 | 補足 |
|---|---|---|
| `Application` のメソッドのうち、端末デバイスの termios と端末エミュレータへ送ったモードを元に戻してプロセスを止め、再開したら設定し直すもの | `Application.suspend()` | internal。イベントループの中から呼び出す。TUIKit アプリは `SuspendAction` で一時停止を求める |
| `TerminalApp` に準拠する型のインスタンスプロパティで、イベントループが画面の更新のたびにプロパティの値を取得するもの | 名前で書く（`TerminalApp.cursorPosition` など） | |
| `ApplicationOptions` のプロパティのうち、すべての `View` がプロパティの値を取得するもの | 名前で書く（`ApplicationOptions.ambiguousWidth` など） | まとめる語は置かない |

## SwiftUI と同じ名前で、振る舞いが違うもの

この表の名前の振る舞いは、SwiftUI の同じ名前のものと違う。

| 名前 | TUIKit での振る舞い |
|---|---|
| `VStack` / `HStack` | 引数の順は `spacing:` → `alignment:`。`alignment:` を省くと `.leading` / `.top`。`spacing:` は `Int` で、省くと 0 |
| `Spacer` | 入っている `VStack`・`HStack` に関係なく、縦横両方に伸びる。`minLength:` を省くと 0 |
| `Divider` | 向きは入っている `VStack`・`HStack` に合わせず、`axis:` で決める（省くと `.horizontal`）。文字色はプライマリレベルの色 |
| `View.padding(horizontal:vertical:)` | 引数を省いた `padding()` はこのメソッドを呼び出し、空ける幅は 0 |
| `View.border(_:color:title:)` | 枠線を `BorderView.content` の外側に足す。`BorderView` は `BorderView.content` より縦横に 2 ずつ大きい。1 つ目の引数は色でなく `BorderStyle` で、色は `color:` で渡す（省くとプライマリレベルの色） |
| `View.frame(width:height:horizontalAlignment:verticalAlignment:)` | `horizontalAlignment:`・`verticalAlignment:` を省くと `.leading`・`.top`。揃えで動くのは `FrameView` の矩形で、`FrameView.content` はその矩形いっぱいに書き込まれる |
| `Text` | `wrap:` を省くと `.truncate` で、折り返さずに末尾を省略する |
| `Binding` | プロパティラッパーではない。`$` と `projectedValue` は無い（`$` で `Binding` を返すのは `State.projectedValue`） |
| `FocusState` | 値の型は Optional か `Bool` に限る。代入した先がたどった `View` の一覧に無ければ、次の画面の更新の 1 回で 1 回だけ試みる |
| `View.onKeyPress(_:action:)` | 宣言はこの 1 つだけ。修飾キーの付いた押下では `action:` のクロージャを呼び出さない（文字のキーは Shift だけなら呼び出す） |
| `View.onChange(of:_:)` | `initial:` 引数は無い。比べるのは描画より前にたどったときの値 |
| `View.sheet(isPresented:content:)` | `content:` を画面の中央に重ねる。表示している間も、どの `View` も処理しなかった `.key`・`.paste` は `TerminalApp.handle(_:)` へ渡る |
| `View.disabled(_:)` | 見た目が変わるのは `TextField`・`ListView` だけで、文字に `TextAttributes.dim`（SGR 2）を足して描く。`EnvironmentValues.isEnabled` に当たるものは無い。フォーカスを持つ `View` を `.key`・`.mouse`・Tab によるフォーカスの移動の対象から外すと、たどった順で先頭の、外していないフォーカスを受け取る `View` へフォーカスが移る（SwiftUI のドキュメントに記述は無い）。どの `View` も処理しなかった `.key`・`.paste` は `TerminalApp.handle(_:)` へ渡る |
| `ViewBuilder` | `ViewList` を返す。`if`-`else` の 2 つの分岐に書いた `View` は、型が同じでも別の `View` として扱う |
| `View.foregroundStyle(_: Color)`・`View.foregroundStyle(_:_:)` | 引数は `Color` か `HierarchicalShapeStyle`。`ShapeStyle` は無く、グラデーションなどは渡せない。`foregroundStyle(_:_:_:)` は無い |
| `HierarchicalShapeStyle` | `.primary` と `.secondary` だけ。セカンダリレベルを `View.foregroundStyle(_:_:)` で決めていなければ、プライマリレベルに `TextAttributes.dim`（SGR 2）を足したものになる |
| `View.tint(_:)` | 引数は `Color?`。決めていなければ、アクセントカラーではなくプライマリレベルの文字色を使う。使うのは `ProgressBar` の進んだ部分、`Spinner` の文字、`ListView` の選択行で、選択行はティントカラーを文字色にして反転（SGR 7）した `Style` で描く |
| `Environment` | 外側の `View` から値を変える `View.environment(_:_:)` は無い。読めるのは `EnvironmentValues` のプロパティだけ |
| `EnvironmentValues` | プロパティは `EnvironmentValues.copyToClipboard`・`EnvironmentValues.suspend`・`EnvironmentValues.setWindowTitle`・`EnvironmentValues.setCursorShape` だけで、TUIKit を使う開発者は足せない。どれも代入できない |
| `View.background(_:)` | `BackgroundView.content` とその内側の `View` が書き込む `Cell` の背景色も、引数の色になる。`ZStack`・`View.overlay(_:horizontal:vertical:)` で上に重ねた `View` には伝わらず、下の背景色は透けない |
