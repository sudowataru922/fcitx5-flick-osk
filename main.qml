pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window

ApplicationWindow {
    id: window
    visible: true
    width: 480
    height: 700
    minimumWidth: 400
    minimumHeight: 560
    title: "かなフリック"
    flags: Qt.Tool | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
    color: "#171923"
    property string statusText: KeyboardBridge.statusText
    property bool smallNext: false
    property int voiceMode: 0
    property bool symbols: false

    Connections {
        target: KeyboardBridge
        function onMessage(text) { window.statusText = text }
        function onStatusChanged() { window.statusText = KeyboardBridge.statusText }
    }
    Component.onCompleted: KeyboardBridge.checkStatus()

    function typeText(value) {
        if (voiceMode !== 0) {
            const voiced = voiceMode === 1
                ? ({ka:"ga",ki:"gi",ku:"gu",ke:"ge",ko:"go",sa:"za",shi:"ji",su:"zu",se:"ze",so:"zo",
                    ta:"da",chi:"di",tsu:"du",te:"de",to:"do",ha:"ba",hi:"bi",fu:"bu",he:"be",ho:"bo",u:"vu"})
                : ({ha:"pa",hi:"pi",fu:"pu",he:"pe",ho:"po"})
            if (!voiced[value]) { statusText = "このかなには濁点を付けられません"; return }
            value = voiced[value]
            voiceMode = 0
        } else if (smallNext) {
            const small = ({a:"xa",i:"xi",u:"xu",e:"xe",o:"xo",ya:"xya",yu:"xyu",yo:"xyo",tsu:"xtsu"})[value]
            if (!small) { statusText = "このキーに小書き文字はありません"; return }
            value = small
            smallNext = false
        }
        KeyboardBridge.typeText(value)
    }
    function sendKey(value) { KeyboardBridge.sendKey(value) }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8
        RowLayout {
            Layout.fillWidth: true
            Label { text: "かなフリック"; color: "white"; font.pixelSize: 20; font.bold: true; Layout.fillWidth: true }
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
            text: window.symbols ? "記号レイヤー" : "タップ: 行の先頭　／　上下左右: フリック"
            color: "#aebbd0"; font.pixelSize: 11; horizontalAlignment: Text.AlignHCenter
        }
        GridLayout {
            Layout.fillWidth: true; Layout.fillHeight: true
            columns: 3; rowSpacing: 7; columnSpacing: 7
            Repeater {
                model: window.symbols
                    ? [{label:"、",value:","},{label:"。",value:"."},{label:"？",value:"?"},
                       {label:"！",value:"!"},{label:"「",value:"["},{label:"」",value:"]"},
                       {label:"（",value:"("},{label:"）",value:")"},{label:"・",value:"/"},
                       {label:"…",value:"..."},{label:"ー",value:"-"},{label:"戻る",back:true}]
                    : [{label:"あ",flick:["a","i","u","e","o"]},
                       {label:"か",flick:["ka","ki","ku","ke","ko"]},{label:"さ",flick:["sa","shi","su","se","so"]},
                       {label:"た",flick:["ta","chi","tsu","te","to"]},{label:"な",flick:["na","ni","nu","ne","no"]},
                       {label:"は",flick:["ha","hi","fu","he","ho"]},{label:"ま",flick:["ma","mi","mu","me","mo"]},
                       {label:"や",flick:["ya","yu","yo","",""]},{label:"ら",flick:["ra","ri","ru","re","ro"]},
                       {label:"わ",flick:["wa","wo","nn","-",""]},
                       {label:"、。",symbols:true},{label:"⌫",backspace:true}]
                delegate: Item {
                    id: cell
                    required property var modelData
                    Layout.fillWidth: true; Layout.fillHeight: true
                    FlickKey {
                        anchors.fill: parent
                        visible: cell.modelData.flick !== undefined
                        label: cell.modelData.label
                        syllables: cell.modelData.flick || []
                        onCommit: function(value) { window.typeText(value) }
                    }
                    Button {
                        anchors.fill: parent
                        visible: cell.modelData.flick === undefined
                        text: cell.modelData.label
                        Accessible.name: cell.modelData.backspace ? "1文字削除" : cell.modelData.symbols ? "記号レイヤー" : cell.modelData.value || "戻る"
                        onClicked: {
                            if (cell.modelData.back) window.symbols = false
                            else if (cell.modelData.symbols) window.symbols = true
                            else if (cell.modelData.backspace) { /* press handler sends the first delete */ }
                            else window.typeText(cell.modelData.value)
                        }
                        onPressed: if (cell.modelData.backspace) KeyboardBridge.pressBackspace()
                        onReleased: if (cell.modelData.backspace) KeyboardBridge.releaseBackspace()
                        onCanceled: if (cell.modelData.backspace) KeyboardBridge.releaseBackspace()
                    }
                }
            }
        }
        GridLayout {
            Layout.fillWidth: true; columns: 3; rowSpacing: 5; columnSpacing: 5
            Button {
                Layout.fillWidth: true; text: window.voiceMode === 1 ? "゛ON" : "゛濁点"
                Accessible.name: "濁点切替"
                onClicked: { window.voiceMode = window.voiceMode === 1 ? 0 : 1; window.smallNext = false }
            }
            Button {
                Layout.fillWidth: true; text: window.voiceMode === 2 ? "゜ON" : "゜半濁点"
                Accessible.name: "半濁点切替"
                onClicked: { window.voiceMode = window.voiceMode === 2 ? 0 : 2; window.smallNext = false }
            }
            Button {
                Layout.fillWidth: true; text: window.smallNext ? "小書き ON" : "小書き"
                Accessible.name: "小書き切替"
                onClicked: { window.smallNext = !window.smallNext; if (window.smallNext) window.voiceMode = 0 }
            }
            Button { Layout.fillWidth: true; text:"変換 / 空白"; Accessible.name:"変換または空白"; onClicked: window.sendKey("KEY_SPACE") }
            Button { Layout.fillWidth: true; text:"確定 / 改行"; Accessible.name:"確定または改行"; onClicked: window.sendKey("KEY_ENTER") }
            Button { Layout.fillWidth: true; text:"英数 / かな"; Accessible.name:"英数かな切替"; onClicked: window.sendKey("KEY_ZENKAKUHANKAKU") }
        }
    }
}
