import QtQuick
import Ivi.Services 1.0

Item {
    id: root
    property var wallpaper
    property real pagePos: 0
    property bool pageMoving: false
    property bool active: true
    readonly property bool onHome: root.active && root.pagePos < 0.72
    readonly property bool fxLive: root.onHome && !root.pageMoving && root.pagePos < 0.35
    opacity: root.onHome ? Math.max(0, 1 - root.pagePos * 1.35) : 0
    visible: opacity > 0.02
    enabled: false
    readonly property bool covering: false
    clip: true

    readonly property string kind: Weather.kind
    readonly property bool day: Weather.day

    readonly property bool showSun: kind === "clear" && day
    readonly property bool showMoon: kind === "clear" && !day
    readonly property bool showRain: kind === "rain" || kind === "rainMid" || kind === "rainHard"
            || kind === "thunder" || kind === "ponding" || kind === "typhoon"
    readonly property bool showSnow: kind === "snow" || kind === "snowMid" || kind === "snowHard"
            || kind === "blizzard"
    readonly property bool showFog: kind === "fog"
    readonly property bool showDust: kind === "dust" || kind === "sandLift" || kind === "haze"
    readonly property bool showDark: kind === "thunder" || kind === "typhoon" || kind === "rainHard"
            || kind === "ponding" || kind === "blizzard"

    readonly property int rainN: kind === "rainHard" || kind === "thunder" || kind === "typhoon" || kind === "ponding" ? 12
            : (kind === "rainMid" ? 9 : 7)
    readonly property int snowN: kind === "blizzard" || kind === "snowHard" ? 10
            : (kind === "snowMid" ? 8 : 6)
    readonly property int rainDur: kind === "rainHard" || kind === "thunder" || kind === "typhoon" ? 720
            : (kind === "rainMid" ? 980 : 1300)
    readonly property real rainAngle: kind === "typhoon" ? 22 : (kind === "rainHard" || kind === "thunder" ? 12 : 6)

    property int clockTick: 0
    readonly property real nowMins: {
        clockTick
        const d = new Date()
        return d.getHours() * 60 + d.getMinutes() + d.getSeconds() / 60
    }
    readonly property real dayFrac: Math.max(0, Math.min(1, (nowMins - 360) / 720))
    readonly property real nightFrac: {
        if (Weather.preview === "night")
            return 0.42
        const mins = nowMins
        const elapsed = mins >= 1080 ? (mins - 1080) : (mins + 360)
        return Math.max(0, Math.min(1, elapsed / 720))
    }
    readonly property real sunCx: root.width * (0.08 + dayFrac * 0.84)
    readonly property real sunCy: root.height * (0.36 - Math.sin(dayFrac * Math.PI) * 0.26)
    readonly property real moonCx: root.width * (0.10 + nightFrac * 0.80)
    readonly property real moonCy: root.height * (0.40 - Math.sin(nightFrac * Math.PI) * 0.16)

    Timer {
        interval: 30000
        running: root.fxLive && (root.showSun || root.showMoon)
        repeat: true
        triggeredOnStart: true
        onTriggered: root.clockTick++
    }

    Rectangle {
        anchors.fill: parent
        visible: root.showDark || root.showFog || root.showDust
        color: root.showDust ? (kind === "haze" ? "#55B8A888" : "#66C49A5A")
              : (root.showFog ? "#55E6EAEE"
              : (kind === "blizzard" ? "#338CA0B4" : "#44201838"))
    }

    Canvas {
        id: sun
        visible: root.showSun
        width: 240
        height: 240
        x: root.sunCx - width / 2
        y: root.sunCy - height / 2
        antialiasing: true
        renderTarget: Canvas.Image
        renderStrategy: Canvas.Cooperative
        Behavior on x { NumberAnimation { duration: 1200; easing.type: Easing.InOutSine } }
        Behavior on y { NumberAnimation { duration: 1200; easing.type: Easing.InOutSine } }
        onVisibleChanged: if (visible) requestPaint()
        onWidthChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            const c = width * 0.5
            ctx.reset()
            let g = ctx.createRadialGradient(c, c, 0, c, c, c)
            g.addColorStop(0.0, "#F2FFFFFF")
            g.addColorStop(0.08, "#CCFFF6D8")
            g.addColorStop(0.18, "#66FFE08A")
            g.addColorStop(0.34, "#33FFD060")
            g.addColorStop(0.55, "#18FFC050")
            g.addColorStop(0.78, "#0AFFB040")
            g.addColorStop(1.0, "#00FFB040")
            ctx.fillStyle = g
            ctx.beginPath()
            ctx.arc(c, c, c, 0, Math.PI * 2)
            ctx.fill()
            g = ctx.createRadialGradient(c, c, 0, c, c, 15)
            g.addColorStop(0.0, "#FFFFFFFF")
            g.addColorStop(0.5, "#E6FFF8E0")
            g.addColorStop(1.0, "#00FFF0C0")
            ctx.fillStyle = g
            ctx.beginPath()
            ctx.arc(c, c, 15, 0, Math.PI * 2)
            ctx.fill()
        }
    }

    Item {
        visible: root.showMoon
        anchors.fill: parent
        Image {
            id: moon
            width: 96
            height: 96
            x: root.moonCx - width / 2
            y: root.moonCy - height / 2
            source: "qrc:/qt/qml/IviShell/moon-crescent.png"
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            Behavior on x { NumberAnimation { duration: 1200; easing.type: Easing.InOutSine } }
            Behavior on y { NumberAnimation { duration: 1200; easing.type: Easing.InOutSine } }
        }
        Repeater {
            model: 14
            delegate: Rectangle {
                required property int index
                width: (index % 5 === 0) ? 3 : 2
                height: width
                radius: width / 2
                color: "#FFFFFF"
                opacity: 0.3 + (index % 4) * 0.12
                x: ((index * 137 + 41) % Math.max(1, Math.floor(root.width)))
                y: 14 + ((index * 89 + 17) % Math.max(1, Math.floor(root.height * 0.4)))
            }
        }
    }

    Repeater {
        model: root.fxLive && root.showRain ? root.rainN : 0
        delegate: Rectangle {
            required property int index
            width: 2.5
            height: kind === "rainHard" || kind === "typhoon" ? 20 + (index % 4) * 3
                    : (kind === "rainMid" ? 15 + (index % 3) * 2 : 11 + (index % 3) * 2)
            radius: 1
            color: "#DDE8F4FF"
            opacity: 0.55 + (index % 3) * 0.1
            x: (index * 71 + 19) % Math.max(1, Math.floor(root.width))
            rotation: root.rainAngle
            NumberAnimation on y {
                from: -28 - (index % 6) * 14
                to: root.height + 16
                duration: root.rainDur + (index % 5) * 80
                loops: Animation.Infinite
                running: root.fxLive && root.showRain
            }
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: kind === "ponding" || kind === "rainHard" || kind === "typhoon" ? 56
                : (root.showRain ? 28 : 0)
        visible: height > 0
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#00000000" }
            GradientStop { position: 1.0; color: "#552A3540" }
        }
    }

    Repeater {
        model: root.fxLive && root.showSnow ? root.snowN : 0
        delegate: Rectangle {
            id: flake
            required property int index
            width: 4 + (index % 3)
            height: width
            radius: width / 2
            color: "#F8FFFFFF"
            opacity: 0.65 + (index % 3) * 0.1
            property real x0: (index * 83 + 19) % Math.max(1, Math.floor(root.width))
            x: x0
            NumberAnimation on y {
                from: -14 - (index % 5) * 10
                to: root.height + 10
                duration: (kind === "blizzard" ? 2000 : 3400) + (index % 5) * 280
                loops: Animation.Infinite
                running: root.fxLive && root.showSnow
            }
            SequentialAnimation on x {
                loops: Animation.Infinite
                running: root.fxLive && root.showSnow
                NumberAnimation {
                    from: flake.x0 - (kind === "blizzard" ? 28 : 12)
                    to: flake.x0 + (kind === "blizzard" ? 28 : 12)
                    duration: 1600 + index * 40
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    from: flake.x0 + (kind === "blizzard" ? 28 : 12)
                    to: flake.x0 - (kind === "blizzard" ? 28 : 12)
                    duration: 1600 + index * 40
                    easing.type: Easing.InOutSine
                }
            }
        }
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: kind === "snowHard" || kind === "blizzard" ? 42
                : (kind === "snowMid" ? 28 : (kind === "snow" ? 18 : 0))
        visible: height > 0
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#00FFFFFF" }
            GradientStop { position: 1.0; color: "#CCF2F6FA" }
        }
    }

    Repeater {
        model: root.fxLive && root.showDust ? (kind === "dust" ? 8 : 5) : 0
        delegate: Rectangle {
            required property int index
            width: 3 + (index % 2)
            height: width
            radius: width / 2
            color: index % 2 ? "#C9A06A" : "#B88955"
            opacity: 0.4
            y: (index * 51 + 40) % Math.max(1, Math.floor(root.height))
            NumberAnimation on x {
                from: -16
                to: root.width + 16
                duration: 4500 + (index % 5) * 500
                loops: Animation.Infinite
                running: root.fxLive && root.showDust
            }
        }
    }
}
