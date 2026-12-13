# フェーズ4: 検証と配布

- 優先度: P1
- 見積: 2日
- 前提: [03-window-session.md](03-window-session.md)
- 次: [05-future.md](05-future.md)

## 1. 目的

変更が壊れていないことを自動テストと手動マトリクスで確認し、他人（将来の自分を含む）がインストールして使える形にする。あわせて、入力内容を保存しないというプライバシー要件を検証で固定する。

## 2. 完了条件

- [ ] `ctest`でキーマップ・かな変換・状態遷移・キューのテストが通る。
- [ ] `qmllint`が通る（または既知の警告だけが残る）。
- [ ] 下記の手動テストマトリクスを、KDE Wayland + Fcitx5/Mozcで完了する。
- [ ] 1.45倍/200%スケール、縦/横向きで表示が破綻しない。
- [ ] `cmake --install`でバイナリ、desktopファイル、アイコンが入る。
- [ ] `.desktop`から起動できる。
- [ ] READMEに依存関係、uinput/ydotoolの設定、起動方法、既知の制約、Fcitx5切替キーの説明がある。
- [ ] 入力内容がログ・設定・ファイルに保存されないことを確認する。
- [ ] 終了後にプロセス、キー押下、仮想キーボードデバイスが残らない。

## 3. 自動テスト

### 3.1 単体テスト（Qt Test）

`tests/`に置き、`add_test`でCTestに登録する。

| テスト | 内容 |
|---|---|
| `tst_keymap` | ASCII全文字、Shiftが必要な記号、制御キー、未知文字、`Zenkaku_Hankaku` |
| `tst_kana` | 10キー×5方向、ローマ字表、未使用方向 |
| `tst_modifiers` | 濁点/半濁点/小書きの全対象、対象外、同時ON禁止、リセット |
| `tst_inputcontroller` | かなID→送信、状態遷移、Backspaceリピート、releaseAll |
| `tst_queue` | FIFO順序、溢れ、タイムアウト、エラー時の状態 |
| `tst_settings` | ウィンドウ設定の保存/復元、破損時のデフォルト、入力内容が含まれないこと |

テストは可能な限りUI非依存にする。`InputController`にフェイクの`InputBackend`を注入できるようにし、実際のuinput/ydotoolなしで検証する。

### 3.2 QMLチェック

- `cmake --build build --target all_qmllint`（既存ターゲット）を通す。
- QMLの型エラー、未定義プロパティ、`Accessible`の設定漏れを確認する。
- 可能なら`qmlformat`でフォーマットを統一する（既存スタイルを壊さない範囲で）。

### 3.3 起動スモークテスト

- `QT_QPA_PLATFORM=offscreen`で起動し、QMLのロードエラーがないこと。
- `QT_QPA_PLATFORM=wayland`で数秒起動し、クラッシュ・QMLエラーがないこと。
- 終了コードとログを確認する。

### 3.4 ローカルチェックスクリプト

`scripts/check.sh`を追加する。

```sh
#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
cmake -S . -B build -DCMAKE_BUILD_TYPE=RelWithDebInfo
cmake --build build
ctest --test-dir build --output-on-failure
cmake --build build --target all_qmllint

# 起動スモークテスト。GUIアプリなのでtimeout終了(124)は成功扱い。
status=0
timeout 5 env QT_QPA_PLATFORM=offscreen ./build/kana-flick >/tmp/kana-flick-smoke.log 2>&1 || status=$?
if [ "$status" -ne 0 ] && [ "$status" -ne 124 ]; then
    cat /tmp/kana-flick-smoke.log >&2
    exit 1
fi
cat /tmp/kana-flick-smoke.log >&2
```

- CI（GitHub Actions等）を追加する場合は、Qt 6.5以上をインストールし、上記を実行する。
- リポジトリがGit管理されていない場合は、フェーズ1で`git init`してから追加する。

## 4. 手動テストマトリクス

環境:

- **W**: KDE Plasma 6.8.4 Wayland、Fcitx5/Mozc、scale 1.45。
- **X**: X11（可能なら）。uinputが使える場合は同じ結果を期待。
- **S**: 200%スケール、縦/横向き。
- **T**: タッチ操作。**M**: マウス操作。

優先度: P0=必須、P1=できれば、P2=将来。

### 4.1 基本入力（W/T/M）

| ID | 操作 | 期待 | 優先 |
|---|---|---|---|
| B-01 | 「あ」をタップ | 「あ」が入力される | P0 |
| B-02 | 10キーをタップ | あかさたなはまやらわ | P0 |
| B-03 | 各キーを左フリック | いきしちにひみりを | P0 |
| B-04 | 各キーを上フリック | うくすつぬふむゆるん | P0 |
| B-05 | 各キーを右フリック | えけせてねへめれー | P0 |
| B-06 | 各キーを下フリック | おこそとのほもよろ（や/わは未使用） | P0 |
| B-07 | 未使用方向（や右/下、わ下） | 何も入力されない | P0 |
| B-08 | 高速に20文字 | 欠落・重複・順序入れ替えなし | P0 |

### 4.2 濁点・半濁点・小書き（W/T）

| ID | 操作 | 期待 | 優先 |
|---|---|---|---|
| M-01 | ゛→か行の各かな | がぎぐげご | P0 |
| M-02 | ゛→さ行の各かな | ざじずぜぞ | P0 |
| M-03 | ゛→た行の各かな | だぢづでど | P0 |
| M-04 | ゛→は行の各かな | ばびぶべぼ | P0 |
| M-05 | ゜→は行の各かな | ぱぴぷぺぽ | P0 |
| M-06 | ゛→「う」 | ゔ（実装する場合） | P1 |
| M-07 | ゛→対象外（あ/な/ま/や/ら/わ） | 入力されず警告。状態は維持 | P0 |
| M-08 | 小→あ行 | ぁぃぅぇぉ | P0 |
| M-09 | 小→や行 | ゃゅょ | P0 |
| M-10 | 小→つ | っ | P0 |
| M-11 | 小→対象外 | 入力されず警告 | P0 |
| M-12 | ゛と小を両方ON | 同時にONにならない | P0 |
| M-13 | 正常入力後の状態 | ゛/小がOFFに戻る | P0 |
| M-14 | ゛を再タップ | OFFになる | P0 |

### 4.3 記号・制御（W/T）

| ID | 操作 | 期待 | 優先 |
|---|---|---|---|
| C-01 | 記号レイヤー→「、」 | 「、」 | P0 |
| C-02 | 「。」「？」「！」 | それぞれの記号 | P0 |
| C-03 | 「」「」（）「・」 | それぞれの記号 | P0 |
| C-04 | 「…」「ー」 | それぞれの記号 | P1 |
| C-05 | 記号レイヤー→戻る | かなレイヤーに戻る | P0 |
| C-06 | Backspaceを1回 | 1文字削除 | P0 |
| C-07 | Backspaceを長押し | 連続削除。離すと停止 | P0 |
| C-08 | Backspace長押し中に別キー | リピートが止まる | P1 |
| C-09 | 変換/空白（未確定あり） | 変換 | P0 |
| C-10 | 変換/空白（未確定なし） | 空白 | P0 |
| C-11 | 確定/改行（未確定あり） | 確定 | P0 |
| C-12 | 確定/改行（未確定なし） | 改行 | P0 |
| C-13 | 英数/かな | Fcitx5の有効/無効が切り替わる | P0 |
| C-14 | 英数/かなを連続 | 状態が交互に切り替わる | P0 |

### 4.4 ウィンドウ（W）

| ID | 操作 | 期待 | 優先 |
|---|---|---|---|
| W-01 | エディタの上にOSKを起動 | OSKが前面 | P0 |
| W-02 | OSKのキーを押す | エディタのフォーカスが残る | P0 |
| W-03 | 別ウィンドウをクリック | OSKが前面に残る | P0 |
| W-04 | ウィンドウを移動 | 入力先のフォーカスが変わらない | P0 |
| W-05 | OSKを終了→再起動 | サイズ/位置が復元（可能な範囲） | P1 |
| W-06 | 画面端に移動→再起動 | 画面内にクランプ | P1 |
| W-07 | 2回起動 | 1インスタンスだけ | P1 |
| W-08 | 外部モニタ接続 | 保存画面/プライマリ画面に表示 | P1 |
| W-09 | スクリーンロック→復帰 | キーが残らない。OSKが非表示/復帰 | P1 |
| W-10 | SIGTERM | クリーン終了、キーが残らない | P1 |

### 4.5 スケール・向き（S）

| ID | 操作 | 期待 | 優先 |
|---|---|---|---|
| S-01 | 1.45倍で起動 | 文字が読める。キーがはみ出さない | P0 |
| S-02 | 200%で起動 | レイアウトが破綻しない | P1 |
| S-03 | 横向き | キーが最小サイズ以上。ガイドが見える | P1 |
| S-04 | 縦向き | 同様 | P1 |
| S-05 | 画面回転中 | クラッシュしない。再レイアウト | P2 |

### 4.6 エラー・プライバシー

| ID | 操作 | 期待 | 優先 |
|---|---|---|---|
| E-01 | `/dev/uinput`を読めない | エラー表示。ydotoolフォールバックまたは入力無効 | P0 |
| E-02 | ydotoold停止 | エラー表示。uinputがあれば影響なし | P0 |
| E-03 | Fcitx5停止 | 入力は動くが「直接入力」警告 | P0 |
| E-04 | Mozc以外のIM | 現在IMを表示。入力は可能 | P1 |
| E-05 | 入力中にバックエンド失敗 | 入力を無効化し、全キーrelease、エラー表示 | P0 |
| P-01 | 入力後にログ/設定を検索 | 入力文字列がない | P0 |
| P-02 | エラーダイアログ | 入力文字列が含まれない | P0 |
| P-03 | スクリーンショット | 入力内容が映らない運用 | P1 |

## 5. パフォーマンス検証

- `InputController`で、かなID受信からバックエンドwrite完了までの時間を計測する。
- 1000打鍵のp50/p95/maxを記録する。キー内容は記録しない。
- 目標: p95 < 10ms（uinput）。ydotoolフォールバックは遅くてよいが、欠落なし。
- 1打鍵あたりのプロセス起動がないことを`ps`/`strace`で確認する。
- メモリ/CPU: アイドル時と連続入力時の使用量を確認する。uinputのfdを開きっぱなしにしても問題ないこと。
- 結果は`docs/performance.md`に日付と環境を添えて記録する（実装後）。

## 6. パッケージング

### 6.1 インストール対象

```
bin/kana-flick
share/applications/kana-flick.desktop
share/icons/hicolor/scalable/apps/kana-flick.svg
share/doc/kana-flick/README.md  (任意)
```

`CMakeLists.txt`:

```cmake
install(TARGETS kana-flick RUNTIME DESTINATION bin)
install(FILES packaging/kana-flick.desktop DESTINATION share/applications)
install(FILES packaging/kana-flick.svg DESTINATION share/icons/hicolor/scalable/apps)
```

### 6.2 desktopファイル案

```ini
[Desktop Entry]
Type=Application
Name=かなフリック
Name[en]=Kana Flick
Comment=日本語かなテンキーOSK
Exec=kana-flick
Icon=kana-flick
Terminal=false
Categories=Utility;Accessibility;
Keywords=japanese;kana;keyboard;osk;fcitx;
X-KDE-StartupNotify=false
```

- `OnlyShowIn`は付けない（Wayland/X11両方）。
- 自動起動する場合は`~/.config/autostart/`にコピーする手順をREADMEに書く。アプリが勝手に書き換えない。
- アイコンは単純なSVG（かなキーをモチーフ）。既存のUI色に合わせる。

### 6.3 READMEに追記する内容

- 依存: Qt 6.5+、CMake、C++コンパイラ、Fcitx5/Mozc、uinputまたはydotool。
- ビルド: `cmake -S . -B build && cmake --build build`。
- 起動: `./run.sh`またはインストール後の`kana-flick`。
- uinputの設定:
  - udevルール例: `KERNEL=="uinput", GROUP="input", MODE="0660", OPTIONS+="static_node=uinput"`。
  - ユーザーを`input`グループに追加（セキュリティ上の影響を明記）。
  - 再ログイン/`udevadm control --reload-rules`。
- ydotoolフォールバック: `ydotoold`の起動、`YDOTOOL_SOCKET`、権限。
- Fcitx5: Mozcをひらがな入力にする。切替キーは`Zenkaku_Hankaku`がデフォルト。Ctrl+Spaceにしている場合は設定を変更。
- 既知の制約: 入力先アプリのテキストは読まない、候補UIは出さない、Waylandの位置保存は合成器依存、X11はuinput利用時のみ、など。
- プライバシー: 入力内容を保存しない。
- トラブルシューティング: `fcitx5-diagnose`、`ydotool`のソケット、`/dev/uinput`の権限、ログの確認方法（入力文字列を出さない）。

### 6.4 バージョン

- フェーズ1〜2完了で`0.2.0`。
- フェーズ3〜4完了で`0.3.0`または`1.0.0`。
- `project(KanaFlick VERSION ...)`とREADMEを同期する。
- 変更履歴`CHANGELOG.md`を追加する（任意）。

## 7. リリースチェックリスト

- [ ] `scripts/check.sh`が通る。
- [ ] 手動マトリクスのP0がすべて通る。
- [ ] P1の未達項目は理由と回避策をREADMEに記載。
- [ ] 入力内容がログ/設定にない。
- [ ] 終了後にプロセス/キー/デバイスが残らない。
- [ ] `.desktop`から起動できる。
- [ ] クリーンな`build/`からビルドできる（`rm -rf build && cmake ...`）。
- [ ] READMEの手順を、初見の前提で実行できる。
- [ ] バージョン番号を更新。
- [ ] スクリーンショット（入力内容を含まない）を`docs/`に追加。

## 8. リスク

| リスク | 対策 |
|---|---|
| 手動テストが環境依存で再現しない | 環境（Plasma/Qt/Fcitx5/Mozc/scale）を記録。P0は同じ環境で再実行 |
| UI自動化が難しい | ロジックをC++に寄せ、単体テストで固定。UIは手動マトリクス |
| Waylandのウィンドウ挙動がKWinのバージョンで変わる | 検証したバージョンをREADMEに記載。LayerShellQtのフォールバックを用意 |
| パッケージ形式が未定 | まず`cmake --install`とdesktopファイル。AUR/Flatpakはフェーズ5 |
| テストが入力内容をログに出す | テストでも文字列をログにしない。失敗時はIDと期待値だけ |

## 9. このフェーズでやらないこと

- AUR/Flatpakの正式パッケージ。
- CIの本格整備（Qt 6.5/6.12のマトリクス）。
- QWERTY/設定UI/LayerShellの完成。
- Mozc候補UIのテスト自動化。

次のフェーズ: [05-future.md](05-future.md)
