import QtQuick

Item {
    id: root
    property string label: ""
    // Values sent on commit, in [tap, left, up, right, down] order.
    property var syllables: []
    // Display labels (kana) for the guide/preview, same order. Falls back
    // to syllables when not provided.
    property var displayLabels: []
    property string accessibleName: ""
    property string accessibleDescription: ""
    property bool highlighted: false
    property int labelFontSize: 25
    signal commit(string value)
    property real pressX: 0
    property real pressY: 0
    property int selection: 0
    Accessible.role: Accessible.Button
    Accessible.name: accessibleName || (label + "行")
    Accessible.description: accessibleDescription
        || "タップまたは上下左右にフリックしてかなを入力"

    function displayAt(index) {
        const text = displayLabels[index] !== undefined
            ? displayLabels[index] : syllables[index]
        return text ? text : "—"
    }

    Rectangle {
        anchors.fill: parent
        radius: 12
        color: pointer.pressed ? "#4b67a3"
             : root.highlighted ? "#3d4a6b" : "#292e3d"
        border.color: root.highlighted ? "#ffd166" : "#454d60"
        border.width: root.highlighted ? 2 : 1
    }
    Text {
        anchors.centerIn: parent
        width: parent.width - 8
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: root.label
        color: "white"
        font.pixelSize: root.labelFontSize
        font.bold: true
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: -8
        radius: 16
        color: "#e91e2938"
        border.color: "#91b8ff"
        visible: pointer.pressed
        z: 1
        Text {
            anchors.centerIn: parent
            text: root.displayAt(0)
            color: root.selection === 0 ? "#ffd166" : "white"
            font.pixelSize: 20
            font.bold: root.selection === 0
        }
        Text {
            anchors.left: parent.left
            anchors.leftMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            text: "← " + root.displayAt(1)
            color: root.selection === 1 ? "#ffd166" : "white"
            font.pixelSize: 14
        }
        Text {
            anchors.top: parent.top
            anchors.topMargin: 2
            anchors.horizontalCenter: parent.horizontalCenter
            text: "↑ " + root.displayAt(2)
            color: root.selection === 2 ? "#ffd166" : "white"
            font.pixelSize: 14
        }
        Text {
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            text: root.displayAt(3) + " →"
            color: root.selection === 3 ? "#ffd166" : "white"
            font.pixelSize: 14
        }
        Text {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 2
            anchors.horizontalCenter: parent.horizontalCenter
            text: "↓ " + root.displayAt(4)
            color: root.selection === 4 ? "#ffd166" : "white"
            font.pixelSize: 14
        }
    }
    MouseArea {
        id: pointer
        anchors.fill: parent
        preventStealing: true
        onPressed: function(mouse) { root.pressX = mouse.x; root.pressY = mouse.y; root.selection = 0 }
        onPositionChanged: function(mouse) {
            if (!pressed) return
            const dx = mouse.x - root.pressX, dy = mouse.y - root.pressY
            if (Math.max(Math.abs(dx), Math.abs(dy)) < 26) return
            if (Math.abs(dx) > Math.abs(dy)) root.selection = dx < 0 ? 1 : 3
            else root.selection = dy < 0 ? 2 : 4
        }
        onReleased: {
            const value = root.syllables[root.selection]
            if (value) root.commit(value)
            root.selection = 0
        }
        onCanceled: root.selection = 0
    }
}
