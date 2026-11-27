import QtQuick
import QtQuick.Controls
import Ivi.Services 1.0
import IviShell

Item {
    id: root
    focus: true
    property bool showConnectActions: false

    readonly property bool connectEnabled: CarPlaySession.running || CarPlaySession.canStart

    Component.onCompleted: {
        root.showConnectActions = !CarPlaySession.running
        Qt.callLater(function () {
            CarPlaySession.refreshBluetooth()
            CarPlaySession.refreshWifi()
            CarPlaySession.refreshUsb()
        })
    }

    function clearConnectFocus() {
        root.forceActiveFocus()
    }

    Connections {
        target: CarPlaySession
        function onRunningChanged() {
            if (!CarPlaySession.running)
                root.showConnectActions = true
        }
        function onVideoFrameChanged() {
            if (CarPlaySession.hasVideo)
                root.clearConnectFocus()
        }
        function onConnectionLogChanged() {
            Qt.callLater(function () {
                logFlick.contentY = Math.max(0, logFlick.contentHeight - logFlick.height)
            })
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: CarPlaySession.hasVideo
        color: "#000000"
    }

    Loader {
        id: videoLoader
        anchors.fill: parent
        z: 10
        active: CarPlaySession.hasVideo
        sourceComponent: CarPlayVideoItem {
            anchors.fill: parent
            session: CarPlaySession
        }
    }

    MultiPointTouchArea {
        anchors.fill: parent
        visible: CarPlaySession.hasVideo
        z: 20
        maximumTouchPoints: 1
        mouseEnabled: true
        property real lastX: 0.5
        property real lastY: 0.5

        function send(pt, down) {
            const w = Math.max(1, width)
            const h = Math.max(1, height)
            const x = Math.min(1, Math.max(0, pt.x / w))
            const y = Math.min(1, Math.max(0, pt.y / h))
            lastX = x
            lastY = y
            CarPlaySession.sendTouch(x, y, down)
        }

        onPressed: function (points) {
            if (points.length > 0)
                send(points[0], true)
        }
        onUpdated: function (points) {
            if (points.length > 0)
                send(points[0], true)
        }
        onReleased: function (points) {
            if (points.length > 0)
                send(points[0], false)
            else
                CarPlaySession.sendTouch(lastX, lastY, false)
        }
        onCanceled: function () {
            CarPlaySession.sendTouch(lastX, lastY, false)
        }
    }

    Item {
        id: connectPage
        anchors.fill: parent
        visible: !CarPlaySession.hasVideo
        anchors.margins: 16

        Column {
            id: topCol
            width: parent.width
            spacing: 12

            Row {
                width: parent.width
                spacing: 10
                Rectangle {
                    width: 8
                    height: 8
                    radius: 4
                    anchors.verticalCenter: parent.verticalCenter
                    color: CarPlaySession.running ? SystemState.warning
                           : CarPlaySession.identityReady ? SystemState.success : SystemState.danger
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: CarPlaySession.status
                    color: SystemState.ink
                    font.pixelSize: 17
                    font.bold: true
                }
            }

            Row {
                spacing: 8
                Repeater {
                    model: [
                        { label: "无线连接", mode: 0 },
                        { label: "有线连接", mode: 1 }
                    ]
                    Rectangle {
                        required property var modelData
                        width: tabTxt.implicitWidth + 28
                        height: 36
                        radius: 10
                        color: CarPlaySession.linkMode === modelData.mode ? SystemState.tint : SystemState.fill
                        Text {
                            id: tabTxt
                            anchors.centerIn: parent
                            text: modelData.label
                            color: CarPlaySession.linkMode === modelData.mode ? "#FFFFFF" : SystemState.ink
                            font.pixelSize: 14
                            font.bold: true
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: !CarPlaySession.running
                            onClicked: CarPlaySession.linkMode = modelData.mode
                        }
                    }
                }
            }

            Rectangle {
                id: envCard
                width: parent.width
                height: Math.max(envCol.implicitHeight + 20, 72)
                radius: 14
                color: SystemState.card

                Column {
                    id: envCol
                    anchors.left: parent.left
                    anchors.right: connectBtn.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14
                    anchors.rightMargin: 10
                    spacing: 8

                    Row {
                        width: parent.width
                        spacing: 8
                        visible: CarPlaySession.linkMode === 0
                        Rectangle {
                            width: 7
                            height: 7
                            radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            color: CarPlaySession.bluetoothConnected ? SystemState.success : SystemState.danger
                        }
                        Text {
                            width: parent.width - 20
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: CarPlaySession.bluetoothConnected
                                  ? ("蓝牙  " + (CarPlaySession.bluetoothName.length
                                     ? CarPlaySession.bluetoothName + "  ·  " : "")
                                     + CarPlaySession.bluetoothAddress)
                                  : "蓝牙  未连接"
                            color: CarPlaySession.bluetoothConnected ? SystemState.ink : SystemState.secondary
                            font.pixelSize: 14
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 8
                        visible: CarPlaySession.linkMode === 0
                        Rectangle {
                            width: 7
                            height: 7
                            radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            color: CarPlaySession.wifiConnected ? SystemState.success : SystemState.danger
                        }
                        Text {
                            width: parent.width - 20
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: CarPlaySession.wifiConnected
                                  ? ("Wi‑Fi  " + CarPlaySession.wifiSsid
                                     + (CarPlaySession.wifiIpv4.length
                                        ? ("  ·  " + CarPlaySession.wifiIpv4 + ":7000") : ""))
                                  : "Wi‑Fi  未连接"
                            color: CarPlaySession.wifiConnected ? SystemState.ink : SystemState.secondary
                            font.pixelSize: 14
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 8
                        visible: CarPlaySession.linkMode === 1
                        Rectangle {
                            width: 7
                            height: 7
                            radius: 4
                            anchors.verticalCenter: parent.verticalCenter
                            color: CarPlaySession.usbPhoneConnected ? SystemState.success : SystemState.danger
                        }
                        Text {
                            width: parent.width - 20
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            text: CarPlaySession.usbPhoneConnected
                                  ? ("USB  " + (CarPlaySession.usbPhoneLabel.length
                                     ? CarPlaySession.usbPhoneLabel : "已连接手机"))
                                  : "USB  未检测到手机"
                            color: CarPlaySession.usbPhoneConnected ? SystemState.ink : SystemState.secondary
                            font.pixelSize: 14
                        }
                    }
                }

                Rectangle {
                    id: connectBtn
                    width: 108
                    height: 44
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    radius: 12
                    color: CarPlaySession.running ? SystemState.danger
                           : root.connectEnabled ? SystemState.tint : SystemState.fill
                    opacity: !root.connectEnabled ? 0.45
                             : (connectMa.pressed ? 0.85 : 1)

                    Text {
                        anchors.centerIn: parent
                        text: CarPlaySession.running ? "断开" : "连接"
                        color: root.connectEnabled || CarPlaySession.running ? "#FFFFFF" : SystemState.secondary
                        font.pixelSize: 15
                        font.bold: true
                    }

                    MouseArea {
                        id: connectMa
                        anchors.fill: parent
                        enabled: root.connectEnabled
                        property bool armed: true
                        onClicked: {
                            if (!armed)
                                return
                            armed = false
                            armTimer.restart()
                            if (CarPlaySession.running) {
                                CarPlaySession.stop()
                                root.showConnectActions = true
                            } else {
                                CarPlaySession.clearConnectionLog()
                                CarPlaySession.start()
                            }
                        }
                        Timer {
                            id: armTimer
                            interval: 800
                            onTriggered: connectMa.armed = true
                        }
                    }
                }
            }

            Text {
                width: parent.width
                visible: (!CarPlaySession.canStart && !CarPlaySession.running) || CarPlaySession.running
                wrapMode: Text.WordWrap
                text: CarPlaySession.running
                      ? "正在连接，可再点「断开」取消"
                      : !CarPlaySession.identityReady ? "MFi 身份未就绪"
                      : CarPlaySession.linkMode === 1
                        ? (CarPlaySession.usbPhoneConnected ? "" : "等待 USB 口接入 iPhone")
                      : !CarPlaySession.bluetoothConnected ? "等待蓝牙已连接"
                      : !CarPlaySession.wifiConnected ? "等待 Wi‑Fi 连接"
                      : ""
                color: SystemState.warning
                font.pixelSize: 13
            }

            Text {
                text: "连接日志"
                color: SystemState.secondary
                font.pixelSize: 13
                font.bold: true
            }
        }

        Rectangle {
            id: logBox
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: topCol.bottom
            anchors.topMargin: 8
            anchors.bottom: parent.bottom
            radius: 14
            color: SystemState.card
            clip: true

            Flickable {
                id: logFlick
                anchors.fill: parent
                anchors.margins: 12
                contentWidth: width
                contentHeight: logText.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick

                Text {
                    id: logText
                    width: logFlick.width
                    text: CarPlaySession.connectionLog.length
                          ? CarPlaySession.connectionLog
                          : "等待开始…"
                    color: SystemState.ink
                    font.family: "monospace"
                    font.pixelSize: 12
                    wrapMode: Text.WrapAnywhere
                    lineHeight: 1.25
                }
            }
        }

        Timer {
            interval: 800
            running: true
            repeat: false
            onTriggered: {
                if (!CarPlaySession.running)
                    root.showConnectActions = true
            }
        }

        Timer {
            interval: 5000
            running: !CarPlaySession.running && !CarPlaySession.hasVideo
            repeat: true
            onTriggered: {
                CarPlaySession.refreshBluetooth()
                CarPlaySession.refreshWifi()
                CarPlaySession.refreshUsb()
            }
        }
    }
}
