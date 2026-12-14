pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import "KanaLogic.js" as KanaLogic

ApplicationWindow {
    id: window
    visible: true
    width: 540
    height: 700
    minimumWidth: 440
    minimumHeight: 560
    title: "かなフリック"
    // Always-on-top without taking focus from the target app. Wayland
    // compositors may ignore this; see README for the KWin window rule.
    flags: Qt.Tool | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
    color: "#171923"
    property string statusText: KeyboardBridge.statusText
    // Pre-input modifier: "" | "dakuten" | "handakuten" | "small"
    property string preMode: ""
    property bool symbols: false
    // Last OSK-sent kana for the post-input ゛゜小 transform. In memory
    // only; never persisted or logged (see KanaLogic.js).
    property var transformState: KanaLogic.createTransformState()

    Connections {
        target: KeyboardBridge
        function onMessage(text) { window.statusText = text }
        function onStatusChanged() { window.statusText = KeyboardBridge.statusText }
    }
    Component.onCompleted: {
        const errors = KanaLogic.validateLayout()
        if (errors.length > 0)
            statusText = "キー配列の定義に問題があります: " + errors.join("; ")
        KeyboardBridge.checkStatus()
        KeyboardBridge.flushPendingKwinMessage()
    }

    Timer {
        id: expiryTimer
        interval: KanaLogic.TRANSFORM_EXPIRY_MS
        onTriggered: window.invalidateTransform()
    }

    function invalidateTransform() {
        transformState = KanaLogic.invalidateTransform(transformState)
        expiryTimer.stop()
    }
    function recordKana(value) {
        transformState = KanaLogic.recordKana(transformState, value, Date.now())
        expiryTimer.restart()
    }
    function preModeLabel() {
        return preMode === "dakuten" ? "゛先行中"
             : preMode === "handakuten" ? "゜先行中"
             : preMode === "small" ? "小先行中" : ""
    }

    function typeKana(value) {
        if (!KeyboardBridge.inputEnabled) {
            invalidateTransform()
            statusText = "入力バックエンドが利用できません"
            return
        }
        if (preMode !== "") {
            const result = KanaLogic.applyPreMode(preMode, value)
            if (!result.ok) { statusText = result.message; return }
            value = result.value
            preMode = ""
        }
        KeyboardBridge.typeText(value)
        recordKana(value)
    }
    function typeSymbol(value) {
        invalidateTransform()
        if (!KeyboardBridge.inputEnabled) {
            statusText = "入力バックエンドが利用できません"
            return
        }
        KeyboardBridge.typeText(value)
    }
    function sendUtility(action) {
        invalidateTransform()
        if (!KeyboardBridge.inputEnabled) {
            statusText = "入力バックエンドが利用できません"
            return
        }
        if (action === "space") KeyboardBridge.sendKey("KEY_SPACE")
        else if (action === "enter") KeyboardBridge.sendKey("KEY_ENTER")
        else if (action === "eisu") KeyboardBridge.sendKey("KEY_ZENKAKUHANKAKU")
    }

    function modifierAction(token) {
        if (token === KanaLogic.MODIFIER_CYCLE_TOKEN) {
            cycleLastKana()
            return
        }
        // Arming/cancelling pre-mode invalidates the post-input target:
        // the next thing sent will not be a plain continuation.
        invalidateTransform()
        if (token === KanaLogic.PRE_DAKUTEN_TOKEN) {
            preMode = "dakuten"
            statusText = "次のかなに濁点を付けます（゛゜小を下フリックで取消）"
        } else if (token === KanaLogic.PRE_HANDAKUTEN_TOKEN) {
            preMode = "handakuten"
            statusText = "次のかなに半濁点を付けます（゛゜小を下フリックで取消）"
        } else if (token === KanaLogic.PRE_SMALL_TOKEN) {
            preMode = "small"
            statusText = "次のかなを小書きにします（゛゜小を下フリックで取消）"
        } else if (token === KanaLogic.PRE_CANCEL_TOKEN) {
            preMode = ""
            statusText = "先行指定を取り消しました"
        }
    }

    function cycleLastKana() {
        // Check local eligibility first so fcitx5-remote only runs when a
        // transform is actually possible. Never send Backspace unless
        // every condition holds: a wrong Backspace would delete text
        // this OSK did not type.
        let result = KanaLogic.transformEligibility(transformState, Date.now(), true)
        if (!result.eligible) {
            if (result.reason === "no-cycle")
                statusText = "直前のかなには濁点・半濁点・小書きを付けられません"
            else if (result.reason === "expired")
                statusText = "直前のかなを変更できる時間が過ぎました。先行指定（゛゜小を左右・上フリック）を使ってください"
            else
                statusText = "変更できる直前のかながありません。かなを打った直後に押すか、先行指定（゛゜小を左右・上フリック）を使ってください"
            invalidateTransform()
            return
        }
        if (!KeyboardBridge.inputEnabled) {
            invalidateTransform()
            statusText = "入力バックエンドが利用できません"
            return
        }
        if (!KeyboardBridge.fcitxActive()) {
            invalidateTransform()
            statusText = "Fcitx5が有効でないため直前のかなを変更しません。先行指定（゛゜小を左右・上フリック）を使ってください"
            return
        }
        // One Backspace removes the uncommitted kana in Mozc, then the
        // replacement romaji is sent. Both backends preserve order:
        // uinput writes synchronously, ydotool goes through a FIFO queue.
        KeyboardBridge.sendKey("KEY_BACKSPACE")
        KeyboardBridge.typeText(result.next)
        recordKana(result.next)
    }

    function punctuationAction(value) {
        if (value === KanaLogic.SYMBOL_LAYER_TOKEN) {
            invalidateTransform()
            symbols = true
            return
        }
        typeSymbol(value)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8
        RowLayout {
            Layout.fillWidth: true
            Label { text: "かなフリック"; color: "white"; font.pixelSize: 20; font.bold: true; Layout.fillWidth: true }
            ToolButton {
                text: "最前面"
                Accessible.name: "KWinの最前面・フォーカスルールを登録"
                Accessible.description: "KDEで常に最前面に表示し、フォーカスを受け取らないウィンドウルールを登録します"
                onClicked: KeyboardBridge.installKwinRule()
            }
            ToolButton { text: "×"; Accessible.name: "終了"; onClicked: Qt.quit() }
        }
        Label {
            Layout.fillWidth: true
            text: window.statusText
            color: "#d9e2f2"; wrapMode: Text.Wrap; font.pixelSize: 11
            padding: 7
            background: Rectangle { color: "#222938"; radius: 8; border.color: "#38445a" }
        }
        Label {
            Layout.fillWidth: true
            text: window.symbols ? "記号レイヤー（戻るでかなへ）"
                : window.preMode !== "" ? window.preModeLabel() + "：次のかなに適用します"
                : "タップ／フリックで入力　゛゜小タップで直前のかなを変更"
            color: window.preMode !== "" ? "#ffd166" : "#aebbd0"
            font.pixelSize: 11; horizontalAlignment: Text.AlignHCenter
        }
        GridLayout {
            Layout.fillWidth: true; Layout.fillHeight: true
            columns: 4; rowSpacing: 7; columnSpacing: 7
            Repeater {
                model: KanaLogic.allCells(window.symbols)
                delegate: Item {
                    id: cell
                    required property var modelData
                    Layout.fillWidth: true; Layout.fillHeight: true
                    Layout.preferredWidth: cell.modelData.col === 3 ? 72 : 110
                    Layout.minimumWidth: cell.modelData.col === 3 ? 56 : 72
                    Layout.minimumHeight: 64
                    FlickKey {
                        anchors.fill: parent
                        visible: cell.modelData.flick !== undefined
                        label: cell.modelData.type === "modifier" && window.preMode !== ""
                            ? window.preModeLabel() : cell.modelData.label
                        labelFontSize: cell.modelData.type === "kana" ? 25 : 17
                        highlighted: cell.modelData.type === "modifier"
                            && window.preMode !== ""
                        syllables: cell.modelData.flick || []
                        displayLabels: cell.modelData.flickLabels || []
                        accessibleName: cell.modelData.accessibleName || ""
                        accessibleDescription: cell.modelData.accessibleDescription || ""
                        onCommit: function(value) {
                            if (cell.modelData.type === "kana") window.typeKana(value)
                            else if (cell.modelData.type === "modifier") window.modifierAction(value)
                            else if (cell.modelData.type === "punctuation") window.punctuationAction(value)
                        }
                    }
                    Button {
                        anchors.fill: parent
                        visible: cell.modelData.flick === undefined
                        text: cell.modelData.label
                        font.pixelSize: cell.modelData.type === "utility" ? 15 : 22
                        Accessible.name: cell.modelData.accessibleName || cell.modelData.label
                        Accessible.description: cell.modelData.accessibleDescription || ""
                        onClicked: {
                            if (cell.modelData.type === "back") {
                                window.invalidateTransform()
                                window.symbols = false
                            } else if (cell.modelData.type === "symbol") {
                                window.typeSymbol(cell.modelData.value)
                            } else if (cell.modelData.action === "backspace") {
                                // press handler sends the first delete
                            } else if (cell.modelData.type === "utility") {
                                window.sendUtility(cell.modelData.action)
                            }
                        }
                        onPressed: if (cell.modelData.action === "backspace") {
                            window.invalidateTransform()
                            KeyboardBridge.pressBackspace()
                        }
                        onReleased: if (cell.modelData.action === "backspace")
                            KeyboardBridge.releaseBackspace()
                        onCanceled: if (cell.modelData.action === "backspace")
                            KeyboardBridge.releaseBackspace()
                    }
                }
            }
        }
    }
}
