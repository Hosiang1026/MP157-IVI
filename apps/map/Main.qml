import QtQuick
import Ivi.Services 1.0
import IviShell

Item {
    id: root

    property string query: ""
    property real dragDx: 0
    property real dragDy: 0
    property var tileModel: []
    property int winX0: 0
    property int winX1: -1
    property int winY0: 0
    property int winY1: -1
    property bool followVehicle: true

    readonly property int tileSize: MapTiles.tileSize
    readonly property int zoom: MapTiles.zoom
    readonly property int tilesX: MapTiles.tileCount(zoom)
    readonly property var centerWorld: MapTiles.latLonToWorld(MapTiles.centerLat, MapTiles.centerLon, zoom)
    readonly property real viewCx: centerWorld.x - dragDx
    readonly property real viewCy: centerWorld.y - dragDy
    readonly property color hudBg: "#D910141C"
    readonly property color hudLine: "#40FFFFFF"
    readonly property color accent: "#1A66FF"
    readonly property int speedKmh: Math.max(0, Math.round(GpsSource.speedMps * 3.6))
    readonly property string linkLabel: {
        if (NavSession.usingOsrm)
            return "OSRM 已连接"
        if (MapTiles.useRemote)
            return "NAS 在线"
        if (MapTiles.hasTiles)
            return "本地底图"
        return "离线"
    }

    function wrapTileX(x) {
        const n = tilesX
        let v = x % n
        if (v < 0)
            v += n
        return v
    }

    function updateTileWindow() {
        if (width <= 0 || height <= 0 || tileSize <= 0)
            return
        const x0 = Math.floor((viewCx - width * 0.5) / tileSize)
        const x1 = Math.ceil((viewCx + width * 0.5) / tileSize)
        const y0 = Math.floor((viewCy - height * 0.5) / tileSize)
        const y1 = Math.ceil((viewCy + height * 0.5) / tileSize)
        if (x0 === winX0 && x1 === winX1 && y0 === winY0 && y1 === winY1)
            return
        winX0 = x0
        winX1 = x1
        winY0 = y0
        winY1 = y1
        const list = []
        for (let x = x0; x <= x1; ++x) {
            for (let y = y0; y <= y1; ++y) {
                if (y < 0 || y >= tilesX)
                    continue
                list.push({ tx: x, ty: y })
            }
        }
        tileModel = list
    }

    function markerX(lat, lon) {
        const p = MapTiles.latLonToWorld(lat, lon, zoom)
        return width * 0.5 + (p.x - viewCx)
    }

    function markerY(lat, lon) {
        const p = MapTiles.latLonToWorld(lat, lon, zoom)
        return height * 0.5 + (p.y - viewCy)
    }

    function commitDrag() {
        if (dragDx === 0 && dragDy === 0)
            return
        const dx = dragDx
        const dy = dragDy
        dragDx = 0
        dragDy = 0
        followVehicle = false
        MapTiles.panByPixels(dx, dy)
        updateTileWindow()
    }

    function distLabel(m) {
        if (m <= 0)
            return "--"
        if (m >= 1000)
            return (m / 1000).toFixed(1) + " km"
        return m + " m"
    }

    function remainLabel() {
        const m = NavSession.remainDistanceM > 0 ? NavSession.remainDistanceM : NavSession.distanceM
        return "剩余 " + distLabel(m)
    }

    function etaLabel() {
        return NavSession.etaMin > 0 ? ("预计 " + NavSession.etaMin + " 分钟") : "预计 --"
    }

    function turnGlyph() {
        const t = NavSession.turn
        if (t === "left")
            return "↰"
        if (t === "right")
            return "↱"
        if (t === "arrive")
            return "●"
        return "↑"
    }

    function startNav() {
        if (!MapTiles.canNavigate)
            return
        followVehicle = true
        NavSession.startRouteFrom(
            MapTiles.originLat, MapTiles.originLon,
            MapTiles.destinationLat, MapTiles.destinationLon,
            MapTiles.destinationName, MapTiles.waypoints)
    }

    function roleHint() {
        if (MapTiles.searchRole === "origin")
            return "搜索出发点"
        if (MapTiles.searchRole === "waypoint")
            return "搜索途径点"
        return "搜索目的地"
    }

    function recenter() {
        dragDx = 0
        dragDy = 0
        followVehicle = true
        MapTiles.centerOnVehicle()
        winX1 = -1
        updateTileWindow()
    }

    onViewCxChanged: updateTileWindow()
    onViewCyChanged: updateTileWindow()
    onZoomChanged: {
        winX1 = -1
        updateTileWindow()
    }
    onWidthChanged: {
        winX1 = -1
        updateTileWindow()
    }
    onHeightChanged: {
        winX1 = -1
        updateTileWindow()
    }
    property bool e2eNavTest: false

    Component.onCompleted: {
        updateTileWindow()
        MapTiles.zoom = 15
        MapTiles.centerOnVehicle()
        MapTiles.refreshTileSource()
    }

    Timer {
        id: e2eSearch
        interval: 900
        running: root.e2eNavTest
        repeat: false
        onTriggered: {
            MapTiles.searchRole = "destination"
            MapTiles.searchPlaces("西湖")
        }
    }

    Timer {
        id: e2ePick
        interval: 2600
        running: root.e2eNavTest
        repeat: false
        onTriggered: {
            if (MapTiles.searchResults.length > 0) {
                const r = MapTiles.searchResults[0]
                MapTiles.pickSearchResult(r.name, r.lat, r.lon)
            }
        }
    }

    Timer {
        id: e2eGo
        interval: 3800
        running: root.e2eNavTest
        repeat: false
        onTriggered: root.startNav()
    }

    Connections {
        target: MapTiles
        function onVehicleChanged() {
            if (root.followVehicle && NavSession.active) {
                MapTiles.centerOnVehicle()
                root.updateTileWindow()
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#1C1F26"
    }

    Item {
        id: mapLayer
        anchors.fill: parent
        clip: true
        z: 0

        Repeater {
            model: root.tileModel
            delegate: Image {
                required property var modelData
                readonly property int tileX: root.wrapTileX(modelData.tx)
                readonly property int tileY: modelData.ty
                width: root.tileSize
                height: root.tileSize
                x: Math.round(root.width * 0.5 + modelData.tx * root.tileSize - root.viewCx)
                y: Math.round(root.height * 0.5 + modelData.ty * root.tileSize - root.viewCy)
                asynchronous: true
                cache: true
                fillMode: Image.Pad
                sourceSize.width: root.tileSize
                sourceSize.height: root.tileSize
                source: MapTiles.tileUrl(root.zoom, tileX, tileY)
                visible: status === Image.Ready
            }
        }

        Text {
            anchors.centerIn: parent
            visible: !MapTiles.hasTiles
            z: 2
            text: "无底图数据"
            color: "#88A0B8"
            font.pixelSize: 18
        }

        Canvas {
            id: routeCanvas
            anchors.fill: parent
            visible: NavSession.routePoints.length > 1
            onPaint: {
                const ctx = getContext("2d")
                if (!ctx)
                    return
                ctx.reset()
                const pts = NavSession.routePoints
                if (!pts || pts.length < 2)
                    return
                const path = []
                for (let i = 0; i < pts.length; ++i) {
                    const x = root.markerX(pts[i].lat, pts[i].lon)
                    const y = root.markerY(pts[i].lat, pts[i].lon)
                    if (x < -80 || y < -80 || x > width + 80 || y > height + 80) {
                        if (path.length > 1) {
                            // keep breaks for offscreen segments
                        }
                    }
                    path.push([x, y])
                }
                function strokePath(color, w) {
                    ctx.strokeStyle = color
                    ctx.lineWidth = w
                    ctx.lineCap = "round"
                    ctx.lineJoin = "round"
                    ctx.beginPath()
                    for (let i = 0; i < path.length; ++i) {
                        if (i === 0)
                            ctx.moveTo(path[i][0], path[i][1])
                        else
                            ctx.lineTo(path[i][0], path[i][1])
                    }
                    ctx.stroke()
                }
                // 高德风：白边 + 亮蓝芯
                strokePath("#FFFFFFFF", 14)
                strokePath("#3377FF", 8)
                strokePath("#66A3FF", 3)
            }
            Connections {
                target: NavSession
                function onRouteChanged() { routeCanvas.requestPaint() }
                function onActiveChanged() { routeCanvas.requestPaint() }
            }
            Connections {
                target: root
                function onViewCxChanged() { routeCanvas.requestPaint() }
                function onViewCyChanged() { routeCanvas.requestPaint() }
                function onZoomChanged() { routeCanvas.requestPaint() }
                function onWidthChanged() { routeCanvas.requestPaint() }
                function onHeightChanged() { routeCanvas.requestPaint() }
            }
        }

        Repeater {
            model: MapTiles.markers
            delegate: Item {
                required property var modelData
                width: 1
                height: 1
                x: root.markerX(modelData.lat, modelData.lon)
                y: root.markerY(modelData.lat, modelData.lon)
                visible: x > -60 && x < root.width + 60 && y > -60 && y < root.height + 60

                Rectangle {
                    visible: modelData.id === "origin" || modelData.id === "destination"
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 22
                    width: Math.max(56, labelText.implicitWidth + 20)
                    height: 28
                    radius: 10
                    color: modelData.id === "origin" ? "#E61F8A4C" : "#E6C41E3A"
                    Text {
                        id: labelText
                        anchors.centerIn: parent
                        text: modelData.id === "origin" ? "起点" : (modelData.name.length ? modelData.name : "终点")
                        color: "#FFFFFF"
                        font.pixelSize: 14
                        font.bold: true
                    }
                }

                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    width: modelData.id === "vehicle" ? 30 : 16
                    height: width
                    rotation: modelData.id === "vehicle" && GpsSource.hasFix ? GpsSource.course : 0

                    Canvas {
                        anchors.fill: parent
                        visible: modelData.id === "vehicle"
                        onVisibleChanged: requestPaint()
                        onWidthChanged: requestPaint()
                        Component.onCompleted: requestPaint()
                        onPaint: {
                            const ctx = getContext("2d")
                            if (!ctx)
                                return
                            ctx.reset()
                            ctx.fillStyle = "#F5F8FF"
                            ctx.strokeStyle = "#1A66FF"
                            ctx.lineWidth = 2
                            ctx.beginPath()
                            ctx.moveTo(width * 0.5, 0)
                            ctx.lineTo(width, height)
                            ctx.lineTo(width * 0.5, height * 0.72)
                            ctx.lineTo(0, height)
                            ctx.closePath()
                            ctx.fill()
                            ctx.stroke()
                        }
                    }

                    Rectangle {
                        visible: modelData.id !== "vehicle"
                        anchors.fill: parent
                        radius: width * 0.5
                        color: modelData.color
                        border.color: "#F2FFFFFF"
                        border.width: 2
                    }
                }

                Text {
                    visible: modelData.id !== "origin" && modelData.id !== "destination" && modelData.id !== "vehicle"
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.top
                    anchors.bottomMargin: 6
                    text: modelData.name
                    color: "#FFFFFF"
                    font.pixelSize: 15
                    font.bold: true
                    style: Text.Outline
                    styleColor: "#CC000000"
                }
            }
        }

        DragHandler {
            target: null
            acceptedButtons: Qt.LeftButton
            onActiveChanged: {
                if (!active)
                    root.commitDrag()
            }
            onTranslationChanged: {
                if (!active)
                    return
                root.dragDx = translation.x
                root.dragDy = translation.y
            }
        }

        PinchHandler {
            target: null
            onActiveChanged: {
                if (!active)
                    root.commitDrag()
            }
            onScaleChanged: function() {
                if (!active)
                    return
                if (activeScale > 1.12) {
                    root.commitDrag()
                    MapTiles.zoomIn()
                } else if (activeScale < 0.88) {
                    root.commitDrag()
                    MapTiles.zoomOut()
                }
            }
        }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: function(event) {
                root.commitDrag()
                if (event.angleDelta.y > 0)
                    MapTiles.zoomIn()
                else if (event.angleDelta.y < 0)
                    MapTiles.zoomOut()
            }
        }
    }

    Timer {
        interval: 1000
        running: NavSession.active && !NavSession.usingOsrm && MapTiles.hasDestination
        repeat: true
        onTriggered: {
            MapTiles.stepTowardDestination(0.1)
            if (root.followVehicle)
                MapTiles.centerOnVehicle()
        }
    }

    Item {
        id: uiLayer
        anchors.fill: parent
        z: 10

        Rectangle {
            id: topPill
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 12
            width: Math.min(580, parent.width - 100)
            height: NavSession.active ? 44 : 48
            radius: 22
            color: root.hudBg
            border.color: root.hudLine
            border.width: 1

            Row {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 12
                spacing: 14
                visible: NavSession.active
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * 0.4
                    elide: Text.ElideRight
                    text: MapTiles.hasDestination ? MapTiles.destinationName : NavSession.destination
                    color: "#FFFFFF"
                    font.pixelSize: 16
                    font.bold: true
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "速度 " + root.speedKmh + " km/h"
                    color: "#C8D2E0"
                    font.pixelSize: 14
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.linkLabel
                    color: "#4ADE80"
                    font.pixelSize: 14
                }
            }

            Row {
                anchors.fill: parent
                anchors.margins: 6
                spacing: 8
                visible: !NavSession.active

                Rectangle {
                    width: parent.width - goBtn.width - parent.spacing
                    height: parent.height
                    radius: 18
                    color: "#1A222E"
                    IosSearchField {
                        id: searchField
                        anchors.fill: parent
                        anchors.margins: 2
                        placeholder: root.roleHint()
                        onSubmitted: MapTiles.searchPlaces(text)
                        onCleared: root.query = ""
                        onTextChanged: root.query = text
                    }
                }
                IosPressable {
                    id: goBtn
                    width: 96
                    height: parent.height
                    enabled: MapTiles.canNavigate && !NavSession.routing
                    opacity: enabled ? 1 : 0.45
                    onClicked: root.startNav()
                    Rectangle {
                        anchors.fill: parent
                        radius: 18
                        color: root.accent
                        Text {
                            anchors.centerIn: parent
                            text: NavSession.routing ? "规划中" : "开始导航"
                            color: "#FFFFFF"
                            font.pixelSize: 15
                            font.bold: true
                        }
                    }
                }
            }
        }

        Row {
            anchors.left: parent.left
            anchors.top: topPill.bottom
            anchors.leftMargin: 14
            anchors.topMargin: 8
            spacing: 6
            visible: !NavSession.active
            Repeater {
                model: [
                    { role: "origin", label: "出发" },
                    { role: "destination", label: "目的" },
                    { role: "waypoint", label: "途径" }
                ]
                delegate: IosPressable {
                    required property var modelData
                    width: 56
                    height: 28
                    onClicked: MapTiles.searchRole = modelData.role
                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        color: MapTiles.searchRole === modelData.role ? "#331A66FF" : root.hudBg
                        border.color: MapTiles.searchRole === modelData.role ? root.accent : root.hudLine
                        border.width: 1
                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: "#E8EEF8"
                            font.pixelSize: 13
                        }
                    }
                }
            }
            IosPressable {
                width: 56
                height: 28
                onClicked: MapTiles.setOriginCurrent()
                Rectangle {
                    anchors.fill: parent
                    radius: 8
                    color: MapTiles.originIsCurrent ? "#331A66FF" : root.hudBg
                    border.color: root.hudLine
                    border.width: 1
                    Text {
                        anchors.centerIn: parent
                        text: "定位"
                        color: "#E8EEF8"
                        font.pixelSize: 13
                    }
                }
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.top: topPill.bottom
            anchors.topMargin: 44
            anchors.leftMargin: 14
            width: Math.min(320, parent.width - 90)
            height: Math.min(200, resultCol.implicitHeight + 12)
            radius: 14
            color: root.hudBg
            border.color: root.hudLine
            border.width: 1
            visible: !NavSession.active && MapTiles.searchResults.length > 0
            clip: true

            Flickable {
                anchors.fill: parent
                anchors.margins: 6
                contentHeight: resultCol.height
                clip: true
                Column {
                    id: resultCol
                    width: parent.width
                    Repeater {
                        model: MapTiles.searchResults
                        delegate: IosPressable {
                            required property var modelData
                            width: resultCol.width
                            height: 40
                            onClicked: {
                                MapTiles.pickSearchResult(modelData.name, modelData.lat, modelData.lon)
                                searchField.text = ""
                                root.query = ""
                            }
                            Text {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.margins: 10
                                elide: Text.ElideRight
                                text: modelData.label
                                color: "#F2F6FC"
                                font.pixelSize: 15
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            id: bottomHud
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 12
            height: 68
            radius: 16
            color: root.hudBg
            border.color: root.hudLine
            border.width: 1
            visible: NavSession.active

            Row {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 12

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 120
                    spacing: 2
                    Text {
                        text: root.remainLabel()
                        color: "#FFFFFF"
                        font.pixelSize: 17
                        font.bold: true
                    }
                    Text {
                        text: root.etaLabel()
                        color: "#A8B4C4"
                        font.pixelSize: 13
                    }
                }

                Rectangle {
                    width: 1
                    height: parent.height - 8
                    anchors.verticalCenter: parent.verticalCenter
                    color: "#33FFFFFF"
                }

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    width: parent.width - 120 - 1 - centerBtn.width - endBtn.width - parent.spacing * 4
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.turnGlyph()
                        color: root.accent
                        font.pixelSize: 28
                        font.bold: true
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 40
                        elide: Text.ElideRight
                        text: NavSession.text
                        color: "#FFFFFF"
                        font.pixelSize: 16
                        font.bold: true
                    }
                }

                IosPressable {
                    id: centerBtn
                    width: 64
                    height: 42
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: root.recenter()
                    Rectangle {
                        anchors.fill: parent
                        radius: 12
                        color: root.accent
                        Text {
                            anchors.centerIn: parent
                            text: "居中"
                            color: "#FFFFFF"
                            font.pixelSize: 14
                            font.bold: true
                        }
                    }
                }

                IosPressable {
                    id: endBtn
                    width: 96
                    height: 42
                    anchors.verticalCenter: parent.verticalCenter
                    onClicked: NavSession.stop()
                    Rectangle {
                        anchors.fill: parent
                        radius: 12
                        color: "#3A4454"
                        border.color: "#6A788C"
                        border.width: 1
                        Text {
                            anchors.centerIn: parent
                            text: "取消导航"
                            color: "#FFFFFF"
                            font.pixelSize: 14
                        }
                    }
                }
            }
        }

        Column {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.rightMargin: 12
            spacing: 8
            Repeater {
                model: [
                    { label: "+", fn: function() { root.commitDrag(); MapTiles.zoomIn() } },
                    { label: "⊙", fn: function() { root.recenter() } },
                    { label: "−", fn: function() { root.commitDrag(); MapTiles.zoomOut() } }
                ]
                delegate: IosPressable {
                    required property var modelData
                    width: 40
                    height: 40
                    onClicked: modelData.fn()
                    Rectangle {
                        anchors.fill: parent
                        radius: 20
                        color: root.hudBg
                        border.color: root.hudLine
                        border.width: 1
                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            color: "#FFFFFF"
                            font.pixelSize: 18
                            font.bold: true
                        }
                    }
                }
            }
        }
    }
}
