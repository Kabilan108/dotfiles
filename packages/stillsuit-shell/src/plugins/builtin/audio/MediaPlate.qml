import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "../../../ui" as Ui
import "Sound.js" as Sound

Item {
    id: root

    required property var theme
    required property var media
    property bool loadArt: false
    property real coverSize: theme.metrics.spaceUnit * 12
    property real pixelRatio: 1
    readonly property bool choosesPlayer: Boolean(media && media.playerSummaries.length > 1)
    readonly property bool hasDuration: Boolean(media && media.lengthSupported)
    readonly property string byline: !media ? "" : !choosesPlayer ? media.artist : [media.playerName,
                                                                                    media.artist].filter(
                                                                        Boolean).join("  ·  ")
    readonly property alias scrubber: scrubber
    readonly property alias albumArt: albumArt

    signal playersRequested

    implicitHeight: content.implicitHeight + theme.metrics.panelPadding + theme.metrics.spaceUnit
                    * 3

    ColumnLayout {
        id: content

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            leftMargin: root.theme.metrics.panelPadding + 1
            rightMargin: root.theme.metrics.panelPadding + 1
            topMargin: root.theme.metrics.panelPadding
        }
        spacing: root.theme.metrics.spaceUnit + 1

        RowLayout {
            Layout.fillWidth: true
            spacing: root.theme.metrics.spaceUnit * 3 + 1

            Rectangle {
                Layout.preferredWidth: root.coverSize
                Layout.preferredHeight: root.coverSize
                radius: root.theme.metrics.radiusMedium
                color: root.theme.semantic.surface.raised

                Image {
                    id: albumArt

                    objectName: "audio-album-art"
                    anchors.fill: parent
                    visible: false
                    source: root.loadArt && root.media ? root.media.artUrl : ""
                    sourceSize.width: Math.ceil(root.coverSize * root.pixelRatio)
                    sourceSize.height: Math.ceil(root.coverSize * root.pixelRatio)
                    asynchronous: true
                    fillMode: Image.PreserveAspectCrop
                    layer.enabled: status === Image.Ready
                }

                Rectangle {
                    id: coverMask

                    anchors.fill: parent
                    visible: false
                    radius: parent.radius
                    layer.enabled: true
                }

                MultiEffect {
                    anchors.fill: parent
                    visible: albumArt.status === Image.Ready
                    source: albumArt
                    maskEnabled: true
                    maskSource: coverMask
                }

                Ui.ShellIcon {
                    visible: albumArt.status !== Image.Ready
                    anchors.centerIn: parent
                    theme: root.theme
                    name: "audio"
                    sizeRole: "large"
                    role: "muted"
                }
            }

            Ui.ShellAction {
                id: songButton

                objectName: "audio-player-choice"
                Layout.fillWidth: true
                Layout.preferredHeight: song.implicitHeight
                interactive: root.choosesPlayer
                accessibleName: root.choosesPlayer ? "Choose media player, " + (root.media
                                                                                ? root.media.playerName :
                                                                                  "") : ""
                Accessible.role: root.choosesPlayer ? Accessible.Button : Accessible.StaticText
                Accessible.name: root.choosesPlayer ? effectiveAccessibleName : (root.media
                                                                                 ? root.media.title :
                                                                                   "")
                onActivated: root.playersRequested()

                ColumnLayout {
                    id: song

                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }
                    spacing: 2

                    Ui.ShellText {
                        Layout.fillWidth: true
                        theme: root.theme
                        text: root.media ? root.media.title : ""
                        elide: Text.ElideRight
                        font.weight: Sound.strongWeight(root.theme.typography)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: root.theme.metrics.spaceUnit

                        Ui.ShellText {
                            Layout.fillWidth: !root.choosesPlayer
                            Layout.maximumWidth: song.width - (chooser.visible ? chooser.width
                                                                                 + parent.spacing :
                                                                                 0)
                            theme: root.theme
                            text: root.byline
                            sizeRole: "caption"
                            role: "secondary"
                            elide: Text.ElideRight
                        }

                        Ui.ShellIcon {
                            id: chooser

                            visible: root.choosesPlayer
                            theme: root.theme
                            name: "chevron-down"
                            pixelSize: root.theme.metrics.iconSmall - 1
                            color: songButton.hovered ? root.theme.semantic.content.primary :
                                                        root.theme.semantic.content.muted
                        }
                    }
                }
            }

            RowLayout {
                spacing: root.theme.metrics.spaceUnit - 1

                SoundIconButton {
                    objectName: "audio-previous"
                    theme: root.theme
                    iconName: "skip-previous"
                    iconSize: root.theme.metrics.iconSmall + 1
                    enabled: Boolean(root.media && root.media.canGoPrevious)
                    accessibleName: "Previous track"
                    onClicked: root.media.previous()
                }

                SoundIconButton {
                    objectName: "audio-play-pause"
                    implicitWidth: root.theme.metrics.spaceUnit * 8 + 2
                    theme: root.theme
                    iconName: root.media && root.media.isPlaying ? "pause" : "play"
                    iconSize: root.theme.metrics.iconLarge - 2
                    enabled: Boolean(root.media && root.media.canTogglePlaying)
                    accessibleName: root.media && root.media.isPlaying ? "Pause" : "Play"
                    onClicked: root.media.togglePlaying()
                }

                SoundIconButton {
                    objectName: "audio-next"
                    theme: root.theme
                    iconName: "skip-next"
                    iconSize: root.theme.metrics.iconSmall + 1
                    enabled: Boolean(root.media && root.media.canGoNext)
                    accessibleName: "Next track"
                    onClicked: root.media.next()
                }
            }
        }

        RowLayout {
            visible: root.hasDuration || Boolean(root.media && (root.media.shuffleSupported
                                                                || root.media.repeatSupported))
            Layout.fillWidth: true
            Layout.preferredHeight: root.theme.metrics.spaceUnit * 7 + 2
            Layout.leftMargin: 2
            Layout.rightMargin: 2
            spacing: root.theme.metrics.spaceUnit * 3 - 1

            SoundIconButton {
                objectName: "audio-shuffle"
                visible: Boolean(root.media && root.media.shuffleSupported)
                implicitWidth: root.theme.metrics.spaceUnit * 6
                implicitHeight: root.theme.metrics.spaceUnit * 6
                Layout.leftMargin: -root.theme.metrics.spaceUnit
                Layout.rightMargin: -root.theme.metrics.spaceUnit
                theme: root.theme
                iconName: "shuffle"
                iconSize: root.theme.metrics.iconSmall - 1
                iconColor: root.theme.semantic.content.muted
                lit: Boolean(root.media && root.media.shuffle)
                accessibleName: root.media && root.media.shuffle ? "Disable shuffle" :
                                                                   "Enable shuffle"
                onClicked: root.media.toggleShuffle()
            }

            Ui.ShellText {
                visible: root.hasDuration
                Layout.minimumWidth: root.theme.metrics.spaceUnit * 6 + 2
                theme: root.theme
                text: root.formatTime(scrubber.fraction * (root.media ? root.media.length : 0))
                sizeRole: "caption"
                font.features: {
                    "tnum": 1
                }
            }

            Item {
                visible: !root.hasDuration
                Layout.fillWidth: true
            }

            DottedScrubber {
                id: scrubber

                objectName: "audio-seek"
                visible: root.hasDuration
                Layout.fillWidth: true
                Layout.fillHeight: true
                theme: root.theme
                position: root.media ? root.media.position : 0
                length: root.media ? root.media.length : 0
                enabled: Boolean(root.media && root.media.canSeek)
                Accessible.description: root.formatTime(position) + " of " + root.formatTime(length)
                onSeekRequested: function (seconds) {
                    root.media.seekTo(seconds)
                }
            }

            Ui.ShellText {
                visible: root.hasDuration
                Layout.minimumWidth: root.theme.metrics.spaceUnit * 6 + 2
                horizontalAlignment: Text.AlignRight
                theme: root.theme
                text: root.formatTime(root.media ? root.media.length : 0)
                sizeRole: "caption"
                role: "secondary"
                font.features: {
                    "tnum": 1
                }
            }

            SoundIconButton {
                objectName: "audio-repeat"
                visible: Boolean(root.media && root.media.repeatSupported)
                implicitWidth: root.theme.metrics.spaceUnit * 6
                implicitHeight: root.theme.metrics.spaceUnit * 6
                Layout.leftMargin: -root.theme.metrics.spaceUnit
                Layout.rightMargin: -root.theme.metrics.spaceUnit
                theme: root.theme
                iconName: "repeat"
                iconSize: root.theme.metrics.iconSmall - 1
                iconColor: root.theme.semantic.content.muted
                lit: Boolean(root.media && root.media.repeatMode !== "none")
                badge: root.media && root.media.repeatMode === "track" ? "1" : ""
                accessibleName: "Repeat " + (root.media ? root.media.repeatMode : "none")
                onClicked: root.media.cycleRepeat()
            }
        }
    }

    function formatTime(seconds) {
        var safe = Math.max(0, Number(seconds || 0))
        var hours = Math.floor(safe / 3600)
        var minutes = Math.floor(safe % 3600 / 60)
        var remainder = Math.floor(safe % 60)
        if (hours > 0)
            return hours + ":" + String(minutes).padStart(2, "0") + ":" + String(remainder).padStart(
                        2, "0")
        return minutes + ":" + String(remainder).padStart(2, "0")
    }
}
