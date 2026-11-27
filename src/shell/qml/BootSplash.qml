import QtQuick
import QtQuick.Effects

Item {
    id: root
    anchors.fill: parent
    z: 100
    visible: true
    opacity: 1

    readonly property color brandGreen: "#69F0AE"
    readonly property color brandSilver: "#D5DAE2"
    property real brandScale: 0.25
    property real wipeX: 0
    property real shinePos: 0
    property bool finishedOnce: false

    readonly property int logoFull: 260
    readonly property int textFull: 56
    readonly property int spaceFull: 12
    readonly property int gapFull: 14
    readonly property int brandW: 360
    readonly property int brandH: logoFull + gapFull + 80

    signal finished()

    function finishSplash() {
        if (root.finishedOnce)
            return
        root.finishedOnce = true
        bootAnim.stop()
        failsafe.stop()
        startTimer.stop()
        root.visible = false
        console.warn("boot-splash-finished")
        root.finished()
    }

    function tryStart() {
        if (bootAnim.running || root.finishedOnce)
            return
        if (growLogo.status !== Image.Ready)
            return
        bootAnim.start()
    }

    component BrandMark: Item {
        id: bm
        property color ink: root.brandGreen
        property real tint: 0
        width: root.brandW
        height: root.brandH

        Column {
            anchors.centerIn: parent
            spacing: root.gapFull

            Item {
                width: root.logoFull
                height: root.logoFull
                anchors.horizontalCenter: parent.horizontalCenter

                Image {
                    id: src
                    anchors.fill: parent
                    visible: false
                    source: "qrc:/qt/qml/IviShell/skoda-boot-icon.png"
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width: 512
                    sourceSize.height: 512
                    mipmap: true
                    asynchronous: false
                    cache: true
                    smooth: true
                    antialiasing: true
                }

                MultiEffect {
                    anchors.fill: parent
                    source: src
                    colorization: bm.tint
                    colorizationColor: root.brandSilver
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "SKODA"
                color: bm.ink
                font.pixelSize: root.textFull
                font.bold: true
                font.letterSpacing: root.spaceFull
                renderType: Text.QtRendering
                antialiasing: true
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    Item {
        id: mark
        anchors.centerIn: parent
        width: root.brandW
        height: root.brandH
        opacity: 1
        clip: true

        Column {
            id: growCol
            anchors.centerIn: parent
            visible: true
            spacing: Math.max(2, Math.round(root.gapFull * root.brandScale))

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(8, Math.round(root.logoFull * root.brandScale))
                height: width

                Image {
                    id: growLogo
                    anchors.fill: parent
                    visible: false
                    source: "qrc:/qt/qml/IviShell/skoda-boot-icon.png"
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width: 512
                    sourceSize.height: 512
                    mipmap: true
                    asynchronous: false
                    cache: true
                    smooth: true
                    onStatusChanged: {
                        if (status === Image.Ready)
                            root.tryStart()
                    }
                }

                MultiEffect {
                    anchors.fill: parent
                    source: growLogo
                    colorization: 0
                    colorizationColor: root.brandSilver
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "SKODA"
                color: root.brandGreen
                font.pixelSize: Math.max(8, Math.round(root.textFull * root.brandScale))
                font.bold: true
                font.letterSpacing: Math.max(1, Math.round(root.spaceFull * root.brandScale))
                renderType: Text.QtRendering
                antialiasing: true
            }
        }

        Item {
            id: wipeStage
            anchors.fill: parent
            visible: false

            BrandMark {
                anchors.centerIn: parent
                ink: root.brandSilver
                tint: 1
            }

            Item {
                id: greenClip
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                x: root.wipeX
                width: Math.max(0, parent.width - root.wipeX)
                clip: true

                BrandMark {
                    x: -root.wipeX
                    y: (greenClip.height - height) / 2
                    ink: root.brandGreen
                    tint: 0
                }
            }

            // Shine without offscreen FBO/mask (Vivante hangs on layer+maskSource).
            Item {
                id: shineBand
                anchors.fill: parent
                z: 3
                opacity: 0.9

                Rectangle {
                    width: 88
                    height: parent.height * 1.85
                    y: (parent.height - height) / 2
                    x: root.shinePos - width * 0.45
                    rotation: 22
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#00FFFFFF" }
                        GradientStop { position: 0.42; color: "#E6FFFFFF" }
                        GradientStop { position: 0.58; color: "#E6FFFFFF" }
                        GradientStop { position: 1.0; color: "#00FFFFFF" }
                    }
                }
            }
        }
    }

    SequentialAnimation {
        id: bootAnim
        running: false

        NumberAnimation {
            target: root
            property: "brandScale"
            from: 0.25
            to: 1.0
            duration: 480
            easing.type: Easing.OutExpo
        }

        PauseAnimation { duration: 60 }

        ScriptAction {
            script: {
                root.brandScale = 1.0
                root.wipeX = 0
                root.shinePos = -40
                growCol.visible = false
                wipeStage.visible = true
            }
        }

        PauseAnimation { duration: 16 }

        NumberAnimation {
            target: root
            property: "shinePos"
            to: root.brandW + 40
            duration: 520
            easing.type: Easing.InOutCubic
        }
        PauseAnimation { duration: 40 }

        ScriptAction {
            script: {
                root.shinePos = -40
                root.wipeX = 0
            }
        }
        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "shinePos"
                to: root.brandW + 40
                duration: 520
                easing.type: Easing.InOutCubic
            }
            NumberAnimation {
                target: root
                property: "wipeX"
                to: root.brandW + 40
                duration: 520
                easing.type: Easing.InOutCubic
            }
        }

        ScriptAction {
            script: {
                root.wipeX = root.brandW + 40
                root.shinePos = root.brandW + 40
                shineBand.visible = false
            }
        }

        PauseAnimation { duration: 120 }

        NumberAnimation {
            target: mark
            property: "opacity"
            to: 0
            duration: 280
            easing.type: Easing.InCubic
        }

        ScriptAction { script: root.finishSplash() }
    }

    Timer {
        id: startTimer
        interval: 50
        running: true
        repeat: false
        onTriggered: root.tryStart()
    }

    Timer {
        id: failsafe
        interval: 4500
        running: true
        repeat: false
        onTriggered: root.finishSplash()
    }
}
