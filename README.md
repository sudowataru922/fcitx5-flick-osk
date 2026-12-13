# かなフリック

Qt Quick製の日本語かなテンキーOSKです。かなをローマ字の**キーイベント**として送り、変換はFcitx5/Mozcに委ねます。入力先の文字列は読み取らず、入力内容をファイル・設定・ログへ保存しません。

## 依存関係とビルド

- Qt 6.5以降（Quick）、CMake 3.21以降、C++17コンパイラ
- 推奨: Fcitx5 + Mozc、`/dev/uinput`への書き込み権限
- フォールバック: ydotoolと稼働中のydotoold

必要な開発パッケージを導入した後、リポジトリのルートで実行します。

```sh
cmake -S . -B build
cmake --build build
./run.sh
```

`scripts/check.sh`でビルドとQML lint、offscreen起動を確認できます。インストールは`cmake --install build --prefix ~/.local`です。

## 入力バックエンド

アプリは起動時に`/dev/uinput`へ仮想キーボードを作成し、利用できない場合はydotoolをFIFOで直列実行します。どちらも使えない場合は入力を無効にして理由を表示します。uinputを利用するには、管理者がディストリビューションに合わせて権限を設定してください。設定例:

```udev
KERNEL=="uinput", GROUP="input", MODE="0660", OPTIONS+="static_node=uinput"
```

`input`グループへの追加はキー入力注入権限を広げるため、セキュリティ上の影響を理解した上で行ってください。ydotoolフォールバックではydotooldを起動し、必要に応じて`YDOTOOL_SOCKET`を設定してください。

## Fcitx5/Mozc

「英数 / かな」は`KEY_ZENKAKUHANKAKU`を送ります。Fcitx5の切替キー設定が異なる場合はFcitx5側で同キーを割り当ててください。Mozcをひらがな入力にしてから利用します。アプリはFcitx5の状態表示を試みますが、入力先のpreeditや候補状態は読みません。

## 操作

- タップで各行の先頭、上下左右フリックで同じ行のかなを入力
- 「゛」「゜」「小」は次のかなに適用
- 「、。」で記号レイヤーへ移動
- Backspaceは押下で1回、長押しでリピート
- Spaceは変換/空白、Enterは確定/改行

## インストールと自動起動

`cmake --install build --prefix ~/.local`後、アプリ一覧の「かなフリック」から起動できます。自動起動する場合は`~/.local/share/applications/kana-flick.desktop`をKDEの自動起動設定へ追加してください。アプリ自身が自動起動設定を書き換えることはありません。

## 既知の制約

- uinput/ydotoolにはシステム側の権限・サービス設定が必要です。
- 通常ウィンドウの最前面・非フォーカス動作、およびFcitx5への実際の入力結果はコンポジター・アプリ・Mozc設定に依存し、環境ごとの実機確認が必要です。
- 記号はJP配列/Mozcのキー解釈に依存します。Unicode貼り付けや候補UIの独自実装はしません。
- Waylandでのウィンドウ位置記憶、単一インスタンス制御、設定UIは未実装です。
- X11はuinput利用時のみを想定し、XTestは実装していません。

## ライセンス

このプロジェクトはMIT Licenseで公開しています。詳細は[LICENSE](LICENSE)を参照してください。
