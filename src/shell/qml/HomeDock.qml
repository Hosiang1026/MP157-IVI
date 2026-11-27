import QtQuick
import Ivi.Services 1.0

Item {
    id: root
    property real fade: 1
    property bool hot: false
    property int iconSize: 118
    property int labelSize: 18
    property int cellW: iconSize
    property int gap: 18
    property int padH: 22
    property int padV: 12
    property bool dragging: false
    property bool dragFromDock: false
    property string dragId: ""
    readonly property int barH: iconSize + 8 + padV * 2
    readonly property alias iconRepeater: dockIcons
    signal openApp(string entry)
    signal holdDrag(string id, string label, string color, string icon, real sx, real sy)
    signal holdMove(real sx, real sy)
    signal holdDrop(real sx, real sy)

    visible: fade > 0.01
    opacity: fade
    width: Math.max(120, dockRow.implicitWidth + padH * 2)
    height: barH

    Rectangle {
        id: dockBar
        anchors.fill: parent
        radius: Math.max(16, Math.round(root.barH * 0.18))
        color: "transparent"
        border.width: root.hot ? 1.25 : (1 / Screen.devicePixelRatio)
        border.color: root.hot ? "#E6FFFFFF" : (SystemState.dark ? "#59FFFFFF" : "#99FFFFFF")
    }

    Row {
        id: dockRow
        anchors.centerIn: parent
        spacing: root.gap
        Repeater {
            id: dockIcons
            model: AppCatalog.dock
            delegate: AppIcon {
                width: root.cellW
                height: root.iconSize + 10
                showLabel: false
                iconSize: root.iconSize
                labelSize: root.labelSize
                label: model.name
                appId: model.appId
                tileColor: model.color
                iconSource: model.icon
                dimmed: root.dragging && root.dragFromDock && root.dragId === model.appId
                onClicked: root.openApp(model.entry)
                onHoldDrag: function (sx, sy) {
                    root.holdDrag(model.appId, model.name, model.color, model.icon, sx, sy)
                }
                onHoldMove: function (sx, sy) { root.holdMove(sx, sy) }
                onHoldDrop: function (sx, sy) { root.holdDrop(sx, sy) }
            }
        }
    }

    function containsPoint(sx, sy) {
        const d = mapFromItem(null, sx, sy)
        return d.x >= -16 && d.y >= -24 && d.x <= width + 16 && d.y <= height + 24
    }

    function indexAt(sx, sy) {
        for (let i = 0; i < dockIcons.count; ++i) {
            const item = dockIcons.itemAt(i)
            if (!item)
                continue
            const p = item.mapFromItem(null, sx, sy)
            if (p.x >= 0 && p.y >= 0 && p.x <= item.width && p.y <= item.height)
                return i
        }
        return -1
    }

    function containsApp(id) {
        for (let i = 0; i < dockIcons.count; ++i) {
            const item = dockIcons.itemAt(i)
            if (item && item.appId === id)
                return true
        }
        return false
    }
}
