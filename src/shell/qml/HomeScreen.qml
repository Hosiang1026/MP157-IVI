import QtQuick
import Ivi.Services 1.0
import IviShell

Item {
    id: root
    property Item glassSource
    signal openApp(string entry)

    function refreshGlass() { }

    onVisibleChanged: {
        if (visible) {
            refreshGlass()
            dragging = false
            dragId = ""
            dock.hot = false
            pager.resetIdle()
        }
    }

    readonly property int columns: 5
    readonly property int rows: 3
    readonly property int perPage: columns * rows
    readonly property int gapX: 24
    readonly property int gapY: 18
    readonly property int dockBottomMargin: 18
    readonly property int dockMax: 5
    readonly property int slotW: pager.pageWidth > 0
            ? Math.floor((pager.pageWidth - (columns - 1) * gapX) / columns) : 100
    readonly property int carPlayIconPx: 118
    readonly property int dockGap: 18
    readonly property int dockCellW: homeIconSize
    readonly property int dockBarPadV: Math.max(12, Math.round(carPlayIconPx * 0.1))
    readonly property int dockBarPadH: Math.max(22, Math.round(carPlayIconPx * 0.22))
    readonly property int gridReserveHome: carPlayIconPx + 10 + dockBarPadV * 2 + dockBottomMargin + 26
    readonly property int gridReserve: dockBottomMargin + 22
    readonly property int slotH: pager.pageHeight > 0
            ? Math.floor((pager.pageHeight - gridReserve - (rows - 1) * gapY) / rows) : 100
    readonly property int gridW: columns * slotW + (columns - 1) * gapX
    readonly property int gridH: rows * slotH + (rows - 1) * gapY
    readonly property int gridTop: Math.max(6, Math.floor((pager.pageHeight - gridReserveHome - gridH) / 2))
    readonly property int homeIconSize: Math.min(carPlayIconPx, Math.min(Math.round(slotW * 0.78), Math.round(slotH * 0.78)))
    readonly property int homeLabelSize: Math.max(18, Math.round(homeIconSize * 0.155))
    readonly property int appPages: Math.max(1, Math.ceil(AppCatalog.installed.count / perPage))
    readonly property int wallpaperPage: 1 + appPages
    readonly property int pageCount: wallpaperPage + 1
    property alias currentPage: pager.currentPage
    readonly property alias pagePos: pager.pagePos
    readonly property alias pageMoving: pager.pageMoving
    property bool wallPickerOpen: false
    property var wallPickList: []
    property bool dragging: false
    property bool dragFromDock: false
    property string dragId: ""
    property string dragLabel: ""
    property string dragColor: "#3A3A3C"
    property string dragIcon: ""
    property real dragX: 0
    property real dragY: 0
    property real lastEdgeFlip: 0

    function goTo(page, animated) { pager.goTo(page, animated) }

    function updateDrag(sx, sy) {
        const p = mapFromItem(null, sx, sy)
        dragX = p.x
        dragY = p.y
        const canDock = root.dragFromDock || dock.containsApp(root.dragId) || dock.iconRepeater.count < root.dockMax
        dock.hot = dock.containsPoint(sx, sy) && canDock
        const now = Date.now()
        if (now - root.lastEdgeFlip >= 450) {
            if (p.x < 48) {
                root.lastEdgeFlip = now
                goTo(root.currentPage - 1)
            } else if (p.x > root.width - 48) {
                root.lastEdgeFlip = now
                goTo(root.currentPage + 1)
            }
        }
    }

    function beginDrag(id, label, color, icon, fromDock, sx, sy) {
        dragging = true
        dragFromDock = fromDock
        dragId = id
        dragLabel = label
        dragColor = color
        dragIcon = icon
        lastEdgeFlip = 0
        updateDrag(sx, sy)
    }

    function indexAt(repeater, sx, sy) {
        for (let i = 0; i < repeater.count; ++i) {
            const item = repeater.itemAt(i)
            if (!item)
                continue
            const p = item.mapFromItem(null, sx, sy)
            if (p.x >= 0 && p.y >= 0 && p.x <= item.width && p.y <= item.height)
                return i
        }
        return -1
    }

    function finishDrag(sx, sy) {
        updateDrag(sx, sy)
        const dockIndex = dock.indexAt(sx, sy)
        const homeIndex = indexAt(homeIcons, sx, sy)
        if (dragFromDock) {
            if (!dock.hot)
                AppCatalog.removeFromDock(dragId)
            else if (dockIndex >= 0)
                AppCatalog.moveDock(dragId, dockIndex)
        } else if (dock.hot) {
            if (dockIndex >= 0)
                AppCatalog.moveDock(dragId, dockIndex)
            else
                AppCatalog.addToDock(dragId)
        } else if (homeIndex >= 0) {
            AppCatalog.moveHome(dragId, homeIndex)
        }
        dragging = false
        dragId = ""
        dock.hot = false
    }

    readonly property real dockFade: {
        if (root.dragging)
            return 1
        const p = root.pagePos
        if (p <= 0.01)
            return 1
        if (p >= 0.06)
            return 0
        return 1 - (p - 0.01) / 0.05
    }

    DesktopPager {
        id: pager
        anchors.fill: parent
        pageCount: root.pageCount
        dragLocked: root.dragging

        Repeater {
            id: homeIcons
            parent: pager.contentItem
            model: AppCatalog.installed
            delegate: AppIcon {
                readonly property int pageIndex: 1 + Math.floor(index / root.perPage)
                readonly property int cellIndex: index % root.perPage
                width: root.slotW
                height: root.slotH
                visible: Math.abs(pageIndex - root.pagePos) < 1.05
                x: {
                    const col = cellIndex % root.columns
                    const ox = (pager.pageWidth - root.gridW) / 2
                    return pageIndex * pager.pageWidth + ox + col * (root.slotW + root.gapX)
                }
                y: {
                    const row = Math.floor(cellIndex / root.columns)
                    return root.gridTop + row * (root.slotH + root.gapY)
                }
                label: model.name
                appId: model.appId
                tileColor: model.color
                iconSource: model.icon
                iconSize: root.homeIconSize
                labelSize: root.homeLabelSize
                lite: false
                dimmed: root.dragging && !root.dragFromDock && root.dragId === model.appId
                onClicked: root.openApp(model.entry)
                onHoldDrag: function (sx, sy) {
                    root.beginDrag(model.appId, model.name, model.color, model.icon, false, sx, sy)
                }
                onHoldMove: function (sx, sy) { if (root.dragging) root.updateDrag(sx, sy) }
                onHoldDrop: function (sx, sy) { root.finishDrag(sx, sy) }
            }
        }

        WallpaperPage {
            parent: pager.contentItem
            x: root.wallpaperPage * pager.pageWidth
            width: pager.pageWidth
            height: pager.pageHeight
            visible: Math.abs(root.wallpaperPage - root.pagePos) < 1.05
            onRequestAdd: {
                root.wallPickList = WallpaperStore.pickableImages()
                root.wallPickerOpen = true
            }
        }
    }

    HomeDock {
        id: dock
        z: 2
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.dockBottomMargin
        fade: root.dockFade
        iconSize: root.homeIconSize
        labelSize: root.homeLabelSize
        cellW: root.dockCellW
        gap: root.dockGap
        padH: root.dockBarPadH
        padV: root.dockBarPadV
        dragging: root.dragging
        dragFromDock: root.dragFromDock
        dragId: root.dragId
        onOpenApp: function (entry) { root.openApp(entry) }
        onHoldDrag: function (id, label, color, icon, sx, sy) {
            root.beginDrag(id, label, color, icon, true, sx, sy)
        }
        onHoldMove: function (sx, sy) { if (root.dragging) root.updateDrag(sx, sy) }
        onHoldDrop: function (sx, sy) { root.finishDrag(sx, sy) }
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.dockFade > 0.5
                ? root.dockBottomMargin + dock.barH + 10
                : root.dockBottomMargin + 10
        spacing: 8
        z: 3
        Repeater {
            model: root.pageCount
            delegate: Item {
                width: root.currentPage === index ? 18 : 10
                height: 10
                Rectangle {
                    anchors.centerIn: parent
                    width: root.currentPage === index ? 18 : 7
                    height: 7
                    radius: 3.5
                    color: "#FFFFFF"
                    opacity: root.currentPage === index ? 1.0 : 0.28
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.goTo(index)
                }
            }
        }
    }

    AppIcon {
        z: 30
        visible: root.dragging
        enabled: false
        x: root.dragX - width / 2
        y: root.dragY - height / 2
        width: root.dragFromDock ? root.dockCellW : root.slotW
        height: root.dragFromDock ? (root.homeIconSize + 10) : root.slotH
        showLabel: false
        iconSize: root.homeIconSize
        labelSize: root.homeLabelSize
        label: root.dragLabel
        appId: root.dragId
        tileColor: root.dragColor
        iconSource: root.dragIcon
    }

    Connections {
        target: AppCatalog.installed
        function onModelReset() {
            if (root.currentPage >= root.pageCount)
                root.goTo(0)
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: root.wallPickerOpen
        color: "#99000000"
        z: 40
        MouseArea {
            anchors.fill: parent
            onClicked: root.wallPickerOpen = false
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: Math.min(parent.height * 0.72, 420)
            radius: 16
            color: "#F2F2F7"
            MouseArea { anchors.fill: parent }

            Column {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 10

                Text {
                    text: "从文件选择壁纸"
                    color: "#000000"
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: "来自图片 / 无线接收 / U盘，最多 5 张"
                    color: "#3C3C43"
                    font.pixelSize: 13
                    opacity: 0.7
                }

                Flickable {
                    width: parent.width
                    height: Math.max(80, parent.height - 140)
                    contentHeight: pickGrid.implicitHeight
                    clip: true
                    Grid {
                        id: pickGrid
                        width: parent.width
                        columns: 4
                        columnSpacing: 8
                        rowSpacing: 8
                        Repeater {
                            model: root.wallPickList
                            delegate: Item {
                                required property var modelData
                                width: (pickGrid.width - 24) / 4
                                height: width * 0.7
                                Image {
                                    anchors.fill: parent
                                    source: modelData.url
                                    fillMode: Image.PreserveAspectCrop
                                }
                                Text {
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 4
                                    elide: Text.ElideMiddle
                                    text: modelData.name
                                    color: "#FFFFFF"
                                    font.pixelSize: 11
                                    style: Text.Outline
                                    styleColor: "#99000000"
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        if (WallpaperStore.importFrom(modelData.path))
                                            root.wallPickerOpen = false
                                    }
                                }
                            }
                        }
                    }
                }

                Text {
                    visible: root.wallPickList.length === 0
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: "暂无图片，请先在文件应用中添加"
                    color: "#3C3C43"
                    font.pixelSize: 13
                    opacity: 0.7
                }

                Item {
                    width: parent.width
                    height: 36
                    Rectangle {
                        anchors.right: parent.right
                        width: 88
                        height: 34
                        radius: 17
                        color: "#007AFF"
                        Text {
                            anchors.centerIn: parent
                            text: "关闭"
                            color: "#FFFFFF"
                            font.pixelSize: 14
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.wallPickerOpen = false
                        }
                    }
                }
            }
        }
    }
}
