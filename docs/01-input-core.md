# フェーズ1: 入力基盤の信頼化

- 優先度: P0（最優先）
- 見積: 3日
- 前提: [現状評価](00-current-state.md)
- 次: [02-typing-ux.md](02-typing-ux.md)

## 1. 目的

キー入力の**取りこぼし・遅延・切替キー誤り**をなくす。UIの見た目はこのフェーズでは大きく変えず、入力パイプラインだけを実用レベルにする。

完了後は、QMLから「かな」「制御キー」を意味的に渡すだけで、C++側が正しいキーイベントに変換して送れる状態にする。

## 2. 完了条件

- [ ] 1打鍵ごとに外部プロセスを起動しない（uinput利用時）。
- [ ] 連続200打鍵で文字の欠落・重複・順序入れ替えがない。
- [ ] キーイベント送出までの時間が p95 10ms 未満（アプリ内計測、uinput）。
- [ ] 処理中でも入力を捨てず、キューに積む。キュー溢れ時だけ明示的にエラーにする。
- [ ] 「英数/かな」でFcitx5が切り替わる（`Zenkaku_Hankaku`）。
- [ ] Backspaceの長押しリピートが動く。
- [ ] 終了時・バックエンドエラー時に、押下中のキーをすべてreleaseする。
- [ ] 起動時にuinput/ydotool/Fcitx5の実際の状態を検査し、成功/失敗を正しく表示する。
- [ ] ydotoolフォールバックでも、遅いが取りこぼさずに入力できる。
- [ ] キーマップとキューの単体テストがある。

## 3. 目標アーキテクチャ

```
QML
 ├─ FlickKey: タップ/方向を検出し、かなID（"ka", "ki", ...）を送る
 ├─ UtilityKey: 制御アクション名（"Backspace", "Enter", ...）を送る
 └─ StatusBar: InputControllerの状態を表示
        │
        ▼
InputController (C++ / QObject)
 ├─ かな状態（濁点・半濁点・小書き）を保持
 ├─ かなID → ローマ字列へ変換
 ├─ 制御アクション → キーコード/修飾キーへ変換
 ├─ Backspaceリピートタイマー
 └─ バックエンドへ順序保証付きで送出
        │
        ▼
InputBackend (interface)
 ├─ UinputBackend   … 第一候補。仮想キーボードを1個作り、fdへ直接書き込む
 └─ YdotoolBackend  … フォールバック。QProcessを直列キューで実行
```

### 責務の分離

- QMLは**文字列のキーコードを知らない**。`KeyboardBridge.sendKey("KEY_...")`のような呼び出しをやめ、`InputController.commitSyllable("ka")` / `perform("Backspace")`にする。
- 濁点・小書きの状態はC++に移す。QMLは`voiceMode`/`smallMode`を表示し、トグルを呼ぶだけにする。
- バックエンドは「1つのキーイベントを送る」「全てreleaseする」「名前と状態を返す」だけに絞る。

## 4. バックエンド選定

### 4.1 uinputを第一候補にする

この環境では`/dev/uinput`が`root:input 0660`で、実行ユーザーは`input`グループに所属しており、読み書きできる。uinputなら次の利点がある。

- 1打鍵ごとのプロセス起動がない（現在は約26ms/回）。
- WaylandでもX11でも、カーネルレベルで同じキーボードイベントを送れる。
- Fcitx5からは通常のキーボードとして見えるため、ローマ字入力・変換フローをそのまま使える。
- 外部デーモン（ydotoold）に依存しない。

実装方針:

- `linux/uinput.h`のみを使い、追加ライブラリは入れない。
- 起動時に仮想キーボードを1個作成し、終了時に`UI_DEV_DESTROY`する。
- デバイス名は`kana-flick virtual keyboard`。`UI_DEV_SETUP`でBUS_USB、適当なvendor/productを設定する。
- `UI_SET_EVBIT`で`EV_KEY`、`UI_SET_KEYBIT`で使用するキーだけを有効にする。
- 1イベントは`struct input_event`（`type=EV_KEY`, `code`, `value=1/0`）を書き、最後に`EV_SYN/SYN_REPORT`を書く。
- キーリピートはカーネルに任せず、BackspaceだけInputControllerのタイマーで生成する（他のキーはリピート不要）。
- 書き込みはメインスレッドで行う。`/dev/uinput`への書き込みは小さく、通常はブロックしない。もし遅延するようなら専用スレッドに逃がすが、MVPでは不要。
- open/ioctl/writeの失敗はすべて検出し、バックエンドを無効化してエラーを表示する。成功したふりをしない。

### 4.2 ydotoolをフォールバックにする

uinputが使えない環境（権限なし、カーネル設定なし等）ではydotoolを使う。

- 現在の`ydotool type`/`ydotool key`を引数配列で呼ぶ方式を維持する。
- ただし`m_busy`で入力を捨てず、**FIFOキュー**で1つずつ実行する。
- キューの長さは256程度。溢れたら「入力が追いつきません」と表示し、それ以上は積まない。
- 1コマンドのタイムアウト（例: 2秒）を設け、ハング時にキューが詰まらないようにする。
- 成功時のメッセージは出さない。失敗時だけ、終了コードとstderrの要約を表示する。
- 可能なら`ydotool type`で複数文字をまとめるが、順序保証を優先する。フォールバックは低速でよい。

### 4.3 XTestはMVP外

X11用XTestは今回実装しない。uinputはX11でも動くため、`/dev/uinput`が使えるX11環境はuinputでカバーできる。使えない場合はydotoolフォールバックか、明示的なエラーにする。XTestは将来、uinputもydotoolもないX11環境向けの追加候補とする。

### 4.4 バックエンド選択の順序

1. `UinputBackend::probe()`: `/dev/uinput`をopenし、仮想キーボードを作成できるか。作成できたら採用。
2. 失敗したら`YdotoolBackend::probe()`: `ydotool`実行ファイルがあり、ydotooldのソケットに接続できるか。接続できたら採用。
3. どちらも失敗したら`NullBackend`。キーボードは無効化し、理由と対処を表示する。

起動後にバックエンドが壊れた場合（writeエラー等）は、その場で無効化し、全キーをreleaseし、エラーを表示する。黙って別バックエンドへ切り替えない（順序が乱れるため）。再試行ボタンで再プローブする。

## 5. キーマップ

### 5.1 ASCII（ローマ字）

かなはすべてローマ字に変換して送る。uinputのキーコードはUS配列相当で送り、システムのjp106配列とFcitx5/Mozcに解釈させる。

| 文字 | evdev | 修飾 |
|---|---|---|
| `a`〜`z` | `KEY_A`〜`KEY_Z` | なし |
| `-` | `KEY_MINUS` | なし |
| `,` | `KEY_COMMA` | なし |
| `.` | `KEY_DOT` | なし |
| `/` | `KEY_SLASH` | なし |
| `;` | `KEY_SEMICOLON` | なし |
| `'` | `KEY_APOSTROPHE` | なし |
| `[` / `]` | `KEY_LEFTBRACE` / `KEY_RIGHTBRACE` | なし |
| `\` | `KEY_BACKSLASH` | なし |
| `` ` `` | `KEY_GRAVE` | なし |
| 数字`0`〜`9` | `KEY_0`〜`KEY_9` | なし |
| 大文字`A`〜`Z` | 対応する`KEY_*` | `KEY_LEFTSHIFT` |
| `!` `?` `_` `+` `{` `}` `:` `"` `<` `>` `~` | 対応するキー | `KEY_LEFTSHIFT` |
| 空白 | `KEY_SPACE` | なし |

実装は`QHash<QChar, KeySpec>`または`std::array`で持ち、`KeySpec { int code; bool shift; }`を返す。未知の文字はエラーにし、勝手に無視しない。

### 5.2 制御キー

Linuxの`input-event-codes.h`の値を使う。実装時にヘッダの定数名で参照し、数値の直書きは避ける。

| アクション | evdev | 備考 |
|---|---|---|
| Backspace | `KEY_BACKSPACE` | 長押しリピート対象 |
| Enter | `KEY_ENTER` | 確定/改行 |
| Space | `KEY_SPACE` | 変換/空白 |
| Tab | `KEY_TAB` | 将来の候補移動用 |
| Escape | `KEY_ESC` | 変換取消など |
| Delete | `KEY_DELETE` | 記号レイヤーに置くか検討 |
| 左/右/上/下 | `KEY_LEFT`/`KEY_RIGHT`/`KEY_UP`/`KEY_DOWN` | カーソル・候補移動 |
| 全角/半角 | `KEY_ZENKAKUHANKAKU` | **英数/かな切替の第一候補** |
| 変換 | `KEY_HENKAN` | Mozcでの挙動を実機確認。Spaceが確実ならSpaceを優先 |
| 無変換 | `KEY_MUHENKAN` | 必要になったら追加 |
| 左Ctrl | `KEY_LEFTCTRL` | Ctrl+Spaceフォールバック用 |
| 左Shift | `KEY_LEFTSHIFT` | 大文字・記号用 |

### 5.3 英数/かな切替

現在のFcitx5設定は`Zenkaku_Hankaku`で切り替える。したがって、UIの「英数/かな」は`KEY_ZENKAKUHANKAKU`を1回送るのを第一候補にする。

- 実機で切り替わることを確認する。
- 切り替わらない場合のフォールバックとして、`KEY_LEFTCTRL + KEY_SPACE`を設定で選べるようにする。
- 将来は`fcitx5-remote -t`（DBus）も選択肢にするが、MVPではキーイベントを優先する（仕様の「キーイベントとして送る」に合わせる）。
- 現在のIM名・有効状態の表示はフェーズ3で行う。フェーズ1では切替キーが動くことだけ確認する。

### 5.4 押下・解放の順序

- 修飾キーがある場合: 修飾キーpress → 通常キーpress → 通常キーrelease → 修飾キーrelease。
- 複数の通常キーを同時に押すことはしない（OSKの1操作=1キー）。
- 各イベントの後に`SYN_REPORT`を送る。
- キーを押したままアプリが終了した場合に備え、`releaseAll()`で現在押下中のコードをすべてreleaseする。押下状態の集合を必ず持つ。

## 6. キューと状態管理

### 6.1 InputControllerのAPI案

```cpp
class InputController : public QObject {
    Q_OBJECT
    Q_PROPERTY(int voiceMode READ voiceMode NOTIFY voiceModeChanged)
    Q_PROPERTY(bool smallMode READ smallMode NOTIFY smallModeChanged)
    Q_PROPERTY(QString backendName READ backendName NOTIFY statusChanged)
    Q_PROPERTY(QString statusText READ statusText NOTIFY statusChanged)
    Q_PROPERTY(bool inputEnabled READ inputEnabled NOTIFY statusChanged)

public slots:
    void commitSyllable(const QString &id); // "ka", "ki", ...
    void toggleVoice(int mode);             // 0=none, 1=dakuten, 2=handakuten
    void toggleSmall();
    void perform(const QString &action);    // "Backspace", "Enter", ...
    void pressBackspace();                  // 長押し開始
    void releaseBackspace();                // 長押し終了
    void refreshStatus();
    void releaseAll();
signals:
    void voiceModeChanged();
    void smallModeChanged();
    void statusChanged();
};
```

QMLからは`commitSyllable("ka")`のように呼ぶ。`KeyboardBridge.typeText("ka")`は廃止する。

### 6.2 キュー

- uinput: バックエンドへのwriteは即時。キューは「押下・解放のペア」を順序保証するために持つ。通常は空。
- ydotool: QProcessの完了を待って次を実行するFIFO。完了時にキューを進める。
- どちらも「入力処理中」で捨てない。キュー溢れ（256）だけエラー。
- Backspaceリピートは、キューに積むのではなく、押下中に一定間隔で1回分のBackspaceを生成する。キューが詰まっているときはリピート間隔を守れないので、リピート中は通常キーの入力を待たせる（またはリピートを一時停止する）。MVPでは「リピート中もキューに積む」でよい。
- タイマー: 最初の400ms後、以降60ms間隔。指を離す/キャンセル/終了で停止し、最後のキーアップを保証する。

### 6.3 かな状態（このフェーズで移す）

- `voiceMode`: 0=なし、1=濁点、2=半濁点。
- `smallMode`: bool。
- 片方をONにしたら、もう片方はOFFにする（「小書きの濁点」は扱わない）。
- 正常にかなを送信したら両方リセットする。
- 対象外のかなに適用しようとしたら、送信せずにメッセージを出し、状態は維持する（別のかなを選び直せるように）。
- 同じトグルをもう一度押したらOFF（現在のUIと同じ）。
- 変換表は[02-typing-ux.md](02-typing-ux.md)に置く。フェーズ1では移設とAPI接続まで。表の完成はフェーズ2でよい。

## 7. 起動時の状態検査

`checkStatus()`を次のように置き換える。

1. **uinput**: `/dev/uinput`をopenし、`UI_DEV_CREATE`まで試す。成功したら「uinput（推奨）」。
2. **ydotool**: 実行ファイルの存在だけでなく、ydotooldのソケット（`YDOTOOL_SOCKET`または`$XDG_RUNTIME_DIR/.ydotool_socket`）に接続できるか確認する。成功したら「ydotool（低速フォールバック）」。
3. **Fcitx5**: `fcitx5-remote --check`（またはDBus）で起動確認。`fcitx5-remote -n`で現在のIM名を取得。取得できなければ「Fcitx5未起動」と表示。
4. **判定**: 入力バックエンドがなければキーボードを無効化。Fcitx5がなくてもuinput自体は動くため、入力は許可するが「Fcitx5が無効です。直接入力になります」と警告する。

表示例:

```
入力: uinput / Fcitx5: mozc (有効)
```

```
入力: 利用不可
/dev/uinput を開けません。inputグループへの追加とudevルールを確認してください。
[再検査]
```

- 成功時に「キーを送信しました」は出さない。
- エラーは重大度（info/warning/error）を持たせ、色とアイコンで区別する。
- 詳細（stderr等）は折りたたみ、通常は1〜2行に抑える。

## 8. 実装手順

### Step 1: リポジトリとビルドの整理

- [ ] `git init`、`.gitignore`（`build/`、`*.user`）を作る。
- [ ] `src/`、`src/input/`、`tests/`を作る。
- [ ] `CMakeLists.txt`に`qt_add_executable`のソース追加、`Qt6::Test`（テスト時のみ）、`enable_testing()`を追加。

### Step 2: キーマップとテスト

- [ ] `src/input/keymap.h/.cpp`を作る。
- [ ] ASCII→`KeySpec`、制御アクション→`KeySpec`、複合キーの組み立てを実装。
- [ ] `tests/tst_keymap.cpp`で全ASCII、修飾キー、未知文字、制御キーをテスト。
- [ ] `Zenkaku_Hankaku`のキーコードをテストで固定する。

### Step 3: uinputバックエンド

- [ ] `src/input/uinputbackend.h/.cpp`を作る。
- [ ] open/`UI_DEV_SETUP`/`UI_DEV_CREATE`、キービット設定。
- [ ] `sendKey(code, pressed)`、`sendChord(modifiers, code)`、`releaseAll()`、`destroy()`。
- [ ] 失敗時のエラーメッセージとフォールバック。
- [ ] 手動テスト: テキストエディタで`ka`→Fcitx5/Mozcが「か」を受けるか。
- [ ] 手動テスト: `Zenkaku_Hankaku`でFcitx5が切り替わるか。

### Step 4: ydotoolフォールバック

- [ ] `src/input/ydotoolbackend.h/.cpp`を作る。
- [ ] ソケット検査、FIFO、タイムアウト、stderr要約。
- [ ] 既存の`ydotool`呼び出しを移植し、`m_busy`ドロップを削除。
- [ ] uinputを無効化した状態で、連続入力が欠落しないことを確認。

### Step 5: InputControllerとQML接続

- [ ] `src/input/inputcontroller.h/.cpp`を作る。
- [ ] かなID→ローマ字の最小表（フェーズ2で完成）。
- [ ] 濁点・小書き状態、Backspaceリピート。
- [ ] `main.cpp`から`KeyboardBridge`を置き換え、`setContextProperty("InputController", ...)`。
- [ ] `main.qml`の`typeText`/`sendKey`を`InputController`呼び出しに変更。
- [ ] 成功メッセージを削除し、状態表示を新しいシグナルに接続。
- [ ] 終了時に`releaseAll()`を呼ぶ（`QCoreApplication::aboutToQuit`）。

### Step 6: 検証

- [ ] 200打鍵の連続入力（下記）。
- [ ] キー押下中に終了し、キーが残らないこと。
- [ ] バックエンドを意図的に失敗させ、エラー表示と入力無効化を確認。
- [ ] ydotoolフォールバックで入力できること。
- [ ] パフォーマンス計測。

## 9. テスト

### 自動テスト

- `tst_keymap`: ASCII全文字、Shiftが必要な記号、制御キー、未知文字。
- `tst_inputcontroller`: かなID→ローマ字、濁点/半濁点/小書きの状態遷移、不正な組み合わせ、リセット。
- `tst_queue`: FIFO順序、溢れ、タイムアウト、releaseAll。
- `qmllint`: 既存の`all_qmllint`ターゲットをCI/チェックスクリプトに含める。

### 手動テスト（最低限）

1. テキストエディタを開き、Fcitx5/Mozcをひらがな入力にする。
2. 「か」をタップ → 「か」。
3. 「か」を左フリック → 「き」。上下左右を一通り。
4. 10キー×5方向をすべて確認（フェーズ2で全表）。
5. 「あ」→「い」…を高速に20回。欠落がない。
6. Backspaceを長押し → 連続削除。離すと止まる。
7. 「英数/かな」→ Fcitx5の有効/無効が切り替わる。
8. 変換 → Space、確定 → Enter、未確定なしEnter → 改行。
9. アプリを×で終了 → キーが押されたままにならない。
10. `ydotool`を止めた状態で起動 → エラーが表示され、入力が無効になる。
11. `/dev/uinput`を読めないユーザーで起動 → ydotoolフォールバックまたはエラー。

### パフォーマンス計測

- `InputController`で「かなID受信→バックエンドwrite完了」までの時間を計測する（デバッグビルドのみ、キー内容は記録しない）。
- 1000打鍵のp50/p95/maxを出す。
- 目標: p95 < 10ms（uinput）。ydotoolフォールバックは目標外だが、取りこぼしがないこと。
- 計測結果はキー数と時間だけをログに出し、入力文字列は出さない。

## 10. リスク

| リスク | 対策 |
|---|---|
| `/dev/uinput`の権限がない | open時に検出。ydotoolフォールバック。udevルールをREADMEに追加 |
| uinputデバイスがFcitx5に認識されない | デバイス作成後、最初のイベント前に少し待つ。ダメならydotoolで切り分け |
| キーコードの配列差異 | `input-event-codes.h`の定数を使い、テストで固定。jp106/USの違いはFcitx5側で吸収 |
| ydotoolのタイムアウトでキューが詰まる | 2秒タイムアウトとkill。失敗時はキューをクリアして状態を表示 |
| 終了時にキーが残る | 押下集合を管理し、`releaseAll()`を`aboutToQuit`とバックエンド破棄の両方で呼ぶ |
| 入力内容がログに混入 | 文字列をログに出さない。テストで確認 |

## 11. このフェーズでやらないこと

- 方向ガイド・記号レイヤー・レイアウト変更（フェーズ2）。
- ウィンドウ位置保存・単一インスタンス（フェーズ3）。
- LayerShellQt・QWERTY・設定UI（フェーズ5）。
- Mozc候補UI・DBus直接Commit。

次のフェーズ: [02-typing-ux.md](02-typing-ux.md)
