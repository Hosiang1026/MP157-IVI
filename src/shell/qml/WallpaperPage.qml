import QtQuick
import QtQuick.Effects
import Ivi.Services 1.0

Item {
    id: root
    signal requestAdd()

    Grid {
        id: wallGrid
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 16
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 52
        columns: 5
        columnSpacing: 12
        rowSpacing: 10
        width: parent.width - 24

        Repeater {
            model: WallpaperStore.items
            delegate: Item {
                required property var modelData
                width: (wallGrid.width - 4 * wallGrid.columnSpacing) / 5
                height: (wallGrid.height - 2 * wallGrid.rowSpacing) / 3
                readonly property bool selected: WallpaperStore.current === modelData.path
                readonly property bool isCustom: modelData.custom === true
                readonly property bool inkLight: WallpaperStore.darkBackdrop

                Item {
                    id: thumb
                    width: parent.width
                    height: parent.height - nameLabel.height - 6
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top

                    Image {
                        id: wallImg
                        anchors.fill: parent
                        source: modelData.path
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                        visible: false
                        sourceSize.width: Math.max(64, Math.ceil(width) * 2)
                        sourceSize.height: Math.max(64, Math.ceil(height) * 2)
                        layer.enabled: true
                        layer.smooth: true
                    }

                    Item {
                        id: wallMask
                        anchors.fill: parent
                        visible: false
                        layer.enabled: true
                        layer.smooth: true
                        Rectangle {
                            anchors.fill: parent
                            radius: 10
                            color: "#FFFFFF"
                        }
                    }

                    MultiEffect {
                        anchors.fill: parent
                        source: wallImg
                        maskEnabled: true
                        maskSource: wallMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: "transparent"
                        border.width: selected ? 3 : 1
                        border.color: selected ? "#FFFFFFFF" : "#66FFFFFF"
                    }

                    Rectangle {
                        visible: selected
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 6
                        width: 48
                        height: 22
                        radius: 11
                        color: "#E6FFFFFF"
                        Text {
                            anchors.centerIn: parent
                            text: "使用中"
                            color: "#E6000000"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }

                    Rectangle {
                        visible: isCustom
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.margins: 4
                        width: 26
                        height: 26
                        radius: 13
                        color: "#CC000000"
                        z: 2
                        Text {
                            anchors.centerIn: parent
                            text: "×"
                            color: "#FFFFFF"
                            font.pixelSize: 16
                        }
                        MouseArea {
                            anchors.fill: parent
                            onClicked: WallpaperStore.removeCustom(modelData.path)
                        }
                    }
                }

                Text {
                    id: nameLabel
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: thumb.bottom
                    anchors.topMargin: 6
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData.name
                    color: inkLight ? "#FFFFFFFF" : "#E6000000"
                    font.pixelSize: 15
                    font.weight: Font.Medium
                    style: Text.Raised
                    styleColor: inkLight ? "#66000000" : "#66FFFFFF"
                }

                MouseArea {
                    anchors.fill: parent
                    anchors.topMargin: isCustom ? 30 : 0
                    onClicked: WallpaperStore.select(modelData.path)
                }
            }
        }

        Item {
            id: addCell
            visible: WallpaperStore.customCount < 5
            width: (wallGrid.width - 4 * wallGrid.columnSpacing) / 5
            height: (wallGrid.height - 2 * wallGrid.rowSpacing) / 3
            readonly property bool inkLight: WallpaperStore.darkBackdrop

            Rectangle {
                width: parent.width
                height: parent.height - 21
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                radius: 10
                color: addCell.inkLight ? "#33FFFFFF" : "#22000000"
                border.width: 1
                border.color: addCell.inkLight ? "#88FFFFFF" : "#66000000"
                Text {
                    anchors.centerIn: parent
                    text: "+"
                    color: addCell.inkLight ? "#F5FFFFFF" : "#E6000000"
                    font.pixelSize: 42
                    font.weight: Font.Light
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: root.requestAdd()
            }
        }
    }
}
