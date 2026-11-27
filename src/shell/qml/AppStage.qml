import QtQuick
import Ivi.Services 1.0

Item {
    id: root
    property Item glassSource
    property var running: []
    property var background: []
    property string currentId: ""
    property string currentEntry: ""
    property string currentName: ""
    property string currentColor: "#3A3A3C"
    property string holdId: ""
    property bool loadError: false
    property var warmCache: ({})
    property var warmQueue: []
    property int warmIndex: 0
    readonly property bool opened: currentId !== ""
    readonly property bool useGlass: false
    readonly property bool appReady: appLoader.status === Loader.Ready

    function refreshGlass() {
        if (frost.visible)
            frost.refresh()
    }

    function publish() {
        if (currentId === "" && holdId === "") {
            running = []
            background = []
            return
        }
        const row = {
            appId: currentId !== "" ? currentId : holdId,
            name: currentName,
            entry: currentEntry,
            color: currentColor
        }
        running = currentId !== "" ? [row] : []
        background = currentId === "" && holdId !== "" ? [row] : []
    }

    function releaseApp(id) {
        if (id === "music")
            MediaSession.pause()
        if (id === "map" && NavSession.active)
            NavSession.stop()
        if (id === "radio") {
            if (RadioSession.playing)
                RadioSession.stop()
            if (PodcastSession.playing)
                PodcastSession.stop()
        }
        if (id === "carplay" && CarPlaySession.running)
            CarPlaySession.stop()
        if (id === "androidauto" && AndroidAutoSession.running)
            AndroidAutoSession.stop()
        if (id === "files" && FileBrowser.shareRunning)
            FileBrowser.stopShare()
    }

    // 重应用：关页卸载，不驻留 Loader
    function isHeavy(id) {
        return id === "carplay" || id === "map" || id === "androidauto"
                || id === "video" || id === "weather" || id === "dashcam"
    }

    // 轻应用：关页可驻留，二次打开更快
    function isResident(id) {
        return id === "settings" || id === "music" || id === "phone"
                || id === "radio" || id === "files" || id === "vehicle"
    }

    function warm(entry) {
        if (!entry || warmCache[entry])
            return
        const c = Qt.createComponent(entry)
        if (c.status === Component.Ready || c.status === Component.Loading)
            warmCache[entry] = c
        else if (c.status === Component.Error)
            c.destroy()
        else {
            c.statusChanged.connect(function () {
                if (c.status === Component.Ready)
                    warmCache[entry] = c
                else if (c.status === Component.Error)
                    c.destroy()
            })
        }
    }

    function warmById(id) {
        const info = AppCatalog.appInfo(id)
        if (info && info.entry)
            warm(info.entry)
    }

    function prewarm() {
        warmQueue = ["settings", "music", "phone", "radio", "files", "vehicle"]
        warmIndex = 0
        if (!warmTimer.running)
            warmTimer.start()
        heavyWarmTimer.restart()
    }

    Timer {
        id: warmTimer
        interval: 450
        repeat: true
        onTriggered: {
            if (root.warmIndex >= root.warmQueue.length) {
                stop()
                return
            }
            root.warmById(root.warmQueue[root.warmIndex])
            root.warmIndex += 1
        }
    }

    Timer {
        id: heavyWarmTimer
        interval: 2800
        repeat: false
        onTriggered: {
            root.warmById("weather")
            root.warmById("map")
        }
    }

    Timer {
        id: switchTimer
        interval: 1
        repeat: false
        property string pendingEntry: ""
        property int phase: 0
        property bool heavy: false
        onTriggered: {
            if (phase === 0) {
                root.currentEntry = ""
                root.loadError = false
                phase = 1
                interval = heavy ? 20 : 1
                restart()
                return
            }
            phase = 0
            root.currentEntry = pendingEntry
            root.publish()
        }
    }

    function unload() {
        switchTimer.stop()
        holdId = ""
        currentEntry = ""
        loadError = false
    }

    function open(entry) {
        const info = AppCatalog.appInfo(entry)
        const nextId = info.appId || ""
        const nextEntry = info.entry || ""
        loadError = false
        if (nextId === "" || nextEntry === "")
            return
        if (nextId === currentId && currentEntry === nextEntry) {
            publish()
            return
        }
        if (nextId === holdId && currentEntry === nextEntry && currentId === "") {
            currentName = info.name || currentName
            currentColor = info.color || currentColor
            currentId = nextId
            publish()
            return
        }

        const prev = currentId !== "" ? currentId : holdId
        if (prev !== "" && prev !== nextId)
            releaseApp(prev)

        currentName = info.name || ""
        currentColor = info.color || "#3A3A3C"
        holdId = isResident(nextId) ? nextId : ""
        currentId = nextId
        publish()
        warm(nextEntry)

        switchTimer.stop()
        if (currentEntry === nextEntry) {
            publish()
            return
        }

        const needGap = currentEntry !== "" && (isHeavy(prev) || isHeavy(nextId) || prev !== nextId)
        if (!needGap || currentEntry === "") {
            currentEntry = nextEntry
            return
        }

        switchTimer.pendingEntry = nextEntry
        switchTimer.heavy = isHeavy(prev) || isHeavy(nextId)
        switchTimer.phase = 0
        switchTimer.interval = 1
        switchTimer.restart()
    }

    function dismiss(id) {
        releaseApp(currentId !== "" ? currentId : holdId)
        switchTimer.stop()
        currentId = ""
        holdId = ""
        currentEntry = ""
        currentName = ""
        loadError = false
        publish()
    }

    function close() {
        const id = currentId
        if (id === "")
            return
        releaseApp(id)
        currentId = ""
        if (isResident(id) && currentEntry !== "") {
            holdId = id
        } else {
            holdId = ""
            currentEntry = ""
        }
        loadError = false
        publish()
    }

    visible: opened

    GlassPanel {
        id: frost
        anchors.fill: parent
        visible: root.useGlass
        sourceItem: root.glassSource
        radius: 0
        sheen: false
        fill: SystemState.dark ? "#A61C1C1E" : "#B3F2F2F7"
        stroke: "transparent"
        strokeWidth: 0
        blurAmount: 1.0
        blurMax: 64
    }

    Rectangle {
        anchors.fill: parent
        visible: root.opened && !root.useGlass && root.currentId !== "weather"
        color: SystemState.page
        z: -1
    }

    Item {
        anchors.fill: parent
        visible: root.opened && appLoader.status !== Loader.Ready && !root.loadError
        z: 0

        Rectangle {
            anchors.fill: parent
            color: SystemState.page
        }

        IosSpinner {
            anchors.centerIn: parent
            width: 32
            height: 32
            ink: SystemState.tint
            running: parent.visible
        }
    }

    Connections {
        target: SystemState
        function onDarkChanged() {
            if (frost.visible)
                frost.refresh()
        }
    }

    Connections {
        target: root
        function onCurrentIdChanged() {
            if (frost.visible)
                frost.refresh()
        }
    }

    onVisibleChanged: {
        if (visible && frost.visible)
            frost.refresh()
    }

    Loader {
        id: appLoader
        anchors.fill: parent
        anchors.topMargin: (root.currentId === "weather" || (root.currentId === "carplay" && CarPlaySession.hasVideo)) ? 0 : 8
        anchors.bottomMargin: (root.currentId === "weather" || (root.currentId === "carplay" && CarPlaySession.hasVideo)) ? 0 : 16
        active: root.currentEntry !== ""
        asynchronous: true
        readonly property var warmComp: {
            const c = root.warmCache[root.currentEntry]
            return (c && c.status === Component.Ready) ? c : null
        }
        source: warmComp ? "" : root.currentEntry
        sourceComponent: warmComp
        z: 1
        onStatusChanged: {
            if (root.currentId !== "")
                root.loadError = status === Loader.Error
        }
    }

    Text {
        anchors.centerIn: parent
        z: 2
        visible: root.loadError
        text: "无法打开应用"
        color: SystemState.ink
        font.pixelSize: 18
    }
}
