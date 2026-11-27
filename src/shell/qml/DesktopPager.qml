import QtQuick

Item {
    id: root
    property int pageCount: 1
    property int currentPage: 0
    property bool dragLocked: false
    readonly property real pagePos: flick.width > 0 ? flick.contentX / flick.width : 0
    readonly property bool pageMoving: flick.moving || flick.flicking || snap.running
    readonly property alias contentItem: flick.contentItem
    readonly property real pageWidth: flick.width
    readonly property real pageHeight: flick.height

    function clampPage(page) {
        const n = root.pageCount
        if (n <= 0)
            return 0
        return Math.max(0, Math.min(n - 1, Math.round(page)))
    }

    function goTo(page, animated) {
        if (root.pageCount <= 0)
            return
        const w = Math.max(1, flick.width)
        const target = root.clampPage(page)
        const dest = target * w
        flick.cancelFlick()
        snap.stop()
        root.currentPage = target
        if (animated === false || Math.abs(flick.contentX - dest) < 2) {
            flick.contentX = dest
            return
        }
        snap.from = flick.contentX
        snap.to = dest
        snap.start()
    }

    function resetIdle() {
        flick.fingerDown = false
        flick.settling = false
        if (snap.running)
            snap.stop()
        const w = Math.max(1, flick.width)
        flick.contentX = clampPage(currentPage) * w
    }

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        anchors.topMargin: 8
        anchors.bottomMargin: 12
        contentWidth: Math.max(1, root.pageCount) * width
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        interactive: !root.dragLocked
        pixelAligned: true
        synchronousDrag: true
        maximumFlickVelocity: 4200
        flickDeceleration: 3500
        pressDelay: 0
        rebound: Transition {}
        property int pressPage: 0
        property bool fingerDown: false
        property bool settling: false

        function settleAt(releaseX, releaseV) {
            if (root.dragLocked || settling)
                return
            settling = true
            cancelFlick()
            snap.stop()
            const w = Math.max(1, width)
            const dx = releaseX - pressPage * w
            const thresh = Math.max(72, w * 0.22)
            let page = pressPage
            if (Math.abs(dx) >= thresh)
                page = pressPage + (dx > 0 ? 1 : -1)
            else if (releaseV > 480)
                page = pressPage + 1
            else if (releaseV < -480)
                page = pressPage - 1
            root.goTo(page, true)
            settling = false
        }

        onDragStarted: {
            if (snap.running)
                snap.stop()
            fingerDown = true
            settling = false
            const w = Math.max(1, width)
            pressPage = root.clampPage(contentX / w)
            root.currentPage = pressPage
        }
        onDragEnded: {
            const rx = contentX
            const rv = horizontalVelocity
            fingerDown = false
            settleAt(rx, rv)
        }
        onMovementEnded: {
            if (root.dragLocked || fingerDown || snap.running || settling)
                return
            const w = Math.max(1, width)
            const p = root.clampPage(contentX / w)
            if (Math.abs(contentX - p * w) > 1.5)
                root.goTo(p, true)
            else
                root.currentPage = p
        }

        NumberAnimation {
            id: snap
            target: flick
            property: "contentX"
            duration: 220
            easing.type: Easing.OutCubic
            onStopped: {
                if (flick.fingerDown)
                    return
                const w = Math.max(1, flick.width)
                const dest = root.currentPage * w
                if (Math.abs(flick.contentX - dest) > 0.5)
                    flick.contentX = dest
            }
        }
    }

    onPageCountChanged: goTo(clampPage(currentPage), false)
}
