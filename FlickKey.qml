import QtQuick

Item {
    id: root
    property string label: ""
    property var syllables: []
    signal commit(string value)
    property real pressX: 0
    property real pressY: 0
    property int selection: 0
    Accessible.role: Accessible.Button
    Accessible.name: label + "行"
    Accessible.description: "タップまたは上下左右にフリックしてかなを入力"

    Rectangle {
        anchors.fill: parent
        radius: 12
        color: pointer.pressed ? "#4b67a3" : "#292e3d"
        border.color: "#454d60"
        border.width: 1
    }
    Text {
        anchors.centerIn: parent
        text: root.label
        color: "white"
        font.pixelSize: 25
        font.bold: true
    }
    Text {
        anchors.centerIn: parent
        visible: pointer.pressed && root.selection > 0
        text: visible ? (root.syllables[root.selection] || "—") : ""
        color: (root.syllables[root.selection] || "") === "" ? "#ff9e9e" : "white"
        font.pixelSize: 30
        font.bold: true
        z: 2
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: -8
        radius: 16
        color: "#e91e2938"
        border.color: "#91b8ff"
        visible: pointer.pressed
        z: 1
        Text { anchors.centerIn: parent; text: root.syllables[0] || "—"; color: "white"; font.pixelSize: 22 }
        Text { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; text: "← " + (root.syllables[1] || "—"); color: root.selection === 1 ? "#ffd166" : "white"; font.pixelSize: 15 }
        Text { anchors.top: parent.top; anchors.horizontalCenter: parent.horizontalCenter; text: "↑ " + (root.syllables[2] || "—"); color: root.selection === 2 ? "#ffd166" : "white"; font.pixelSize: 15 }
        Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: (root.syllables[3] || "—") + " →"; color: root.selection === 3 ? "#ffd166" : "white"; font.pixelSize: 15 }
        Text { anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; text: "↓ " + (root.syllables[4] || "—"); color: root.selection === 4 ? "#ffd166" : "white"; font.pixelSize: 15 }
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
