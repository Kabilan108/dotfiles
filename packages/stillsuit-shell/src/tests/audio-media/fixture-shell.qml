import QtQuick
import Quickshell
import "services" as Services
import "plugins/builtin/audio" as AudioPlugin

ShellRoot {
    id: root

    property int checks: 0
    property var fixtureTheme: ({
                                    semantic: {
                                        surface: {
                                            panel: "#101010",
                                            raised: "#1a1a1a",
                                            overlay: "#141414",
                                            hover: "#262626",
                                            pressed: "#202020"
                                        },
                                        content: {
                                            primary: "#f0f0f0",
                                            secondary: "#d0d0d0",
                                            muted: "#a0a0a0",
                                            disabled: "#707070"
                                        },
                                        outline: {
                                            subtle: "#303030",
                                            default: "#404040",
                                            strong: "#606060",
                                            focus: "#5050ff"
                                        },
                                        accent: {
                                            primary: "#b4befe",
                                            onAccent: "#080808"
                                        },
                                        status: {
                                            info: "#50a0ff",
                                            success: "#50d080",
                                            warning: "#e0c050",
                                            danger: "#f05060"
                                        },
                                        signal: {
                                            audio: "#50d080",
                                            microphone: "#f05060",
                                            brightness: "#e0c050"
                                        }
                                    },
                                    component: {
                                        bar: {
                                            background: "#101010",
                                            border: "#303030",
                                            clusterHover: "#202020",
                                            clusterActive: "#252545",
                                            clusterText: "#d0d0d0",
                                            clusterActiveText: "#f0f0f0"
                                        },
                                        panel: {
                                            background: "#101010",
                                            border: "#404040",
                                            section: "#202020",
                                            rowHover: "#252525",
                                            rowSelected: "#252545",
                                            rowDanger: "#402028",
                                            shadow: "#000000"
                                        },
                                        control: {
                                            background: "#202020",
                                            hover: "#303030",
                                            pressed: "#404040",
                                            active: "#6060ff",
                                            disabled: "#181818",
                                            outline: "#404040",
                                            focus: "#5050ff",
                                            text: "#f0f0f0",
                                            textDisabled: "#707070",
                                            onActive: "#080808"
                                        },
                                        notification: {
                                            background: "#101010",
                                            border: "#404040"
                                        },
                                        osd: {
                                            border: "#404040",
                                            track: "#404040",
                                            fill: "#6060ff",
                                            text: "#f0f0f0"
                                        }
                                    },
                                    typography: {
                                        bodyFamily: "Inter",
                                        monoFamily: "monospace",
                                        iconFamily: "Material Symbols Rounded",
                                        baseSize: 13,
                                        captionSize: 12,
                                        headingSize: 16,
                                        weightRegular: 400,
                                        weightMedium: 500,
                                        weightBold: 700
                                    },
                                    metrics: {
                                        spaceUnit: 4,
                                        radiusSmall: 5,
                                        radiusMedium: 7,
                                        radiusLarge: 11,
                                        barHeight: 26,
                                        iconSmall: 15,
                                        iconMedium: 18,
                                        iconLarge: 24,
                                        panelWidth: 354,
                                        panelPadding: 16,
                                        rowHeight: 38
                                    },
                                    motion: {
                                        fast: 66,
                                        normal: 99,
                                        slow: 143
                                    },
                                    effects: {
                                        surfaceOpacity: 0.8,
                                        shadowOpacity: 0.5
                                    }
                                })
    property var fakeContext: QtObject {
        property var theme: root.fixtureTheme
    }
    property real lastOutputVolume: -1
    property real lastInputVolume: -1
    property string selectedOutput: ""
    property int outputMuteCalls: 0
    property int inputMuteCalls: 0
    property int previousCalls: 0
    property int playPauseCalls: 0
    property int nextCalls: 0
    property real seekTarget: -1
    property bool requestedShuffle: false
    property string requestedRepeat: ""
    property var viewComponents: []
    property var geometryPanel: null

    FloatingWindow {
        id: geometryWindow

        visible: true
        implicitWidth: 420
        implicitHeight: 720
        color: "transparent"
    }

    Timer {
        id: geometryTimer

        interval: 400
        repeat: false
        onTriggered: root.runGeometry()
    }

    QtObject {
        id: fakeAudioModel

        property int revision: 4
        property real volume: 1.4
        property bool muted: false
        property real inputVolume: 0.3
        property bool inputMuted: true
        property string selectStatus: "ok"
        property var sink: ({
                                description: "Fixture speakers"
                            })
        property var source: ({
                                  description: "Fixture microphone"
                              })
        property var outputs: [
            {
                name: "sink.speakers",
                description: "Speakers",
                active: true,
                iconName: "audio"
            },
            {
                name: "sink.headset",
                description: "Headset",
                active: false,
                iconName: "headphones"
            }
        ]

        function setVolume(value) {
            root.lastOutputVolume = value
            volume = value
            return "ok"
        }
        function toggleMuted() {
            root.outputMuteCalls++
            muted = !muted
            return "ok"
        }
        function setInputVolume(value) {
            root.lastInputVolume = value
            inputVolume = value
            return "ok"
        }
        function toggleInputMuted() {
            root.inputMuteCalls++
            inputMuted = !inputMuted
            return "ok"
        }
        function selectOutput(name) {
            root.selectedOutput = name
            return selectStatus
        }
    }

    QtObject {
        id: pausedPlayer

        property string dbusName: "paused"
        property string identity: "Paused Player"
        property string trackTitle: "Paused track"
        property string trackArtist: "Artist A"
        property string trackAlbum: "Album A"
        property string trackArtUrl: ""
        property bool isPlaying: false
        property real position: 12
        property real length: 90
        property bool lengthSupported: true
        property bool canSeek: false
        property bool canGoPrevious: false
        property bool canTogglePlaying: true
        property bool canGoNext: false
        property bool shuffleSupported: false
        property bool shuffle: false
        property bool loopSupported: false
        property string loopState: "none"
    }

    QtObject {
        id: playingPlayer

        property string dbusName: "playing"
        property string identity: "Playing Player"
        property string trackTitle: "Playing track"
        property string trackArtist: "Artist B"
        property string trackAlbum: "Album B"
        property string trackArtUrl: "file:///fixture-cover.png"
        property bool isPlaying: true
        property real position: 45
        property real length: 240
        property bool lengthSupported: true
        property bool canSeek: true
        property bool canGoPrevious: true
        property bool canTogglePlaying: true
        property bool canGoNext: true
        property bool shuffleSupported: true
        property bool shuffle: false
        property bool loopSupported: true
        property string loopState: "none"
    }

    QtObject {
        id: fallbackPlayer

        property string dbusName: "fallback"
        property string identity: "Fallback Player"
        property string trackTitle: ""
        property string trackArtist: ""
        property string trackAlbum: ""
        property string trackArtUrl: ""
        property bool isPlaying: false
        property real position: 0
        property real length: 0
        property bool lengthSupported: false
        property bool canSeek: false
        property bool canGoPrevious: false
        property bool canTogglePlaying: false
        property bool canGoNext: false
        property bool shuffleSupported: false
        property bool shuffle: false
        property bool loopSupported: false
        property string loopState: "none"
    }

    QtObject {
        id: fakeMediaModel

        property var players: [pausedPlayer, playingPlayer]
        property bool failed: false
        property string errorMessage: ""

        function previous(player) {
            root.previousCalls++
            return "ok"
        }
        function togglePlaying(player) {
            root.playPauseCalls++
            return "ok"
        }
        function next(player) {
            root.nextCalls++
            return "ok"
        }
        function seekTo(player, target) {
            root.seekTarget = target
            return "ok"
        }
        function setShuffle(player, enabled) {
            root.requestedShuffle = enabled
            player.shuffle = enabled
            return "ok"
        }
        function setRepeatMode(player, mode) {
            root.requestedRepeat = mode
            player.loopState = mode
            return "ok"
        }
    }

    QtObject {
        id: fallbackMediaModel
        property var players: [fallbackPlayer]
        property bool failed: false
        property string errorMessage: ""
    }

    QtObject {
        id: failedMediaModel
        property var players: []
        property bool failed: true
        property string errorMessage: "Fixture MPRIS failure"
    }

    Services.AudioService {
        id: audio
        context: root.fakeContext
        model: fakeAudioModel
        mediaModel: fakeMediaModel
    }

    Services.AudioService {
        id: unavailableAudio
        context: root.fakeContext
        model: fakeAudioModel
        forceUnavailable: true
    }

    Services.MediaService {
        id: media
        context: root.fakeContext
        model: fakeMediaModel
    }

    Component.onCompleted: {
        viewComponents = [Qt.createComponent("plugins/builtin/audio/Widget.qml"), Qt.createComponent(
                              "plugins/builtin/audio/Panel.qml")]
    }

    Services.MediaService {
        id: fallbackMedia
        context: root.fakeContext
        model: fallbackMediaModel
    }

    Services.MediaService {
        id: failedMedia
        context: root.fakeContext
        model: failedMediaModel
    }

    Services.MediaService {
        id: unavailableMedia
        context: root.fakeContext
        model: fakeMediaModel
        forceUnavailable: true
    }

    Timer {
        interval: 50
        running: true
        repeat: false
        onTriggered: root.runContracts()
    }

    function runContracts() {
        _assert(viewComponents[0].status === Component.Ready, "bar widget compiles: "
                + viewComponents[0].errorString())
        _assert(viewComponents[1].status === Component.Ready, "audio panel compiles: "
                + viewComponents[1].errorString())
        _assert(Quickshell.screens.length > 0, "fixture screen available")
        var outputScreen = Quickshell.screens[0]
        var outputId = String(outputScreen.name || "fixture-output")
        var widget = viewComponents[0].createObject(root, {
                                                        context: fakeContext,
                                                        service: audio,
                                                        outputId: outputId
                                                    })
        _assert(widget !== null, "audio bar widget constructs")
        _assert(widget.label === "100%" && widget.tooltipText === ""
                && widget.accessibleName.includes("100 percent"),
                "bar shows clamped volume without repeating its screen reader description")
        var volumePointer = _findObject(widget, "audio-volume-pointer")
        _assert(volumePointer !== null && volumePointer.acceptedButtons === Qt.MiddleButton,
                "volume gestures leave left-click panel activation available")
        fakeAudioModel.volume = 0.5
        volumePointer.adjustVolume({
                                       angleDelta: {
                                           y: 120
                                       },
                                       accepted: false
                                   })
        _assert(widget.label === "55%" && Math.abs(audio.volume - 0.55) < 0.00001,
                "scroll up raises volume five percent")
        volumePointer.adjustVolume({
                                       angleDelta: {
                                           y: -120
                                       },
                                       accepted: false
                                   })
        _assert(Math.abs(audio.volume - 0.5) < 0.00001, "scroll down lowers volume five percent")
        volumePointer.adjustVolume({
                                       angleDelta: {
                                           y: 2400
                                       },
                                       accepted: false
                                   })
        _assert(audio.volume === 1, "scroll volume clamps at maximum")
        volumePointer.adjustVolume({
                                       angleDelta: {
                                           y: -2400
                                       },
                                       accepted: false
                                   })
        _assert(audio.volume === 0, "scroll volume clamps at minimum")
        var horizontalWheel = {
            angleDelta: {
                y: 0
            },
            accepted: true
        }
        volumePointer.adjustVolume(horizontalWheel)
        _assert(!horizontalWheel.accepted && audio.volume === 0,
                "horizontal scrolling leaves volume unchanged")
        volumePointer.toggleMute()
        _assert(audio.muted, "middle-click mutes output")
        volumePointer.toggleMute()
        _assert(!audio.muted, "middle-click unmutes output")
        audio.forceUnavailable = true
        _assert(!volumePointer.enabled && widget.label === "",
                "volume gestures disabled without output")
        audio.forceUnavailable = false
        fakeAudioModel.volume = 1.4
        root.outputMuteCalls = 0
        widget.destroy()
        var panel = viewComponents[1].createObject(geometryWindow.contentItem, {
                                                       context: fakeContext,
                                                       service: audio,
                                                       screen: outputScreen,
                                                       outputId: outputId
                                                   })
        _assert(panel !== null, "audio panel accepts host construction properties: "
                + viewComponents[1].errorString())
        _assert(panel.context === fakeContext && panel.service === audio && panel.screen
                === outputScreen && panel.outputId === outputId,
                "audio panel retains host construction properties")
        _assert(panel.hostedPanel === true, "audio supplies content for the core panel host")
        _assert(panel.implicitWidth === root.fixtureTheme.metrics.panelWidth,
                "panel content advertises its preferred width")
        panel.visible = true
        panel.width = panel.implicitWidth
        var mainPlate = _findObject(panel, "audio-main-plate")
        var companionPlate = _findObject(panel, "audio-companion-plate")
        _assert(mainPlate !== null && companionPlate !== null && companionPlate.companion === true
                && mainPlate.companion === false, "sound uses a hero plate and a companion plate")
        _assert(_descendants(panel).filter(function (item) {
            return item.contentY !== undefined && item.contentHeight !== undefined
        }).length === 1, "only the output choice list can scroll")
        _assert(panel.companionMode === "media" && companionPlate.visible,
                "media plate is the default companion")

        var route = _findObject(panel, "audio-output-route")
        _assert(route.effectiveAccessibleName === "Choose sound output, Speakers",
                "hero names the active output")
        var outputLevel = _findObject(panel, "audio-output-level")
        _assert(outputLevel.reading === "100%", "output reading clamps at full volume")
        fakeAudioModel.volume = 0.63
        _assert(outputLevel.reading === "63%", "output reading shows an arbitrary level")
        outputLevel.slider.handleKey(Qt.Key_Right)
        _assert(Math.abs(lastOutputVolume - 0.68) < 0.00001,
                "keyboard raises volume five percent from the true level")
        _assert(outputLevel.reading === "68%", "reading follows a five percent step")
        fakeAudioModel.volume = 0.63
        outputLevel.slider.wheelBy(-120)
        _assert(Math.abs(lastOutputVolume - 0.58) < 0.00001,
                "wheel lowers volume five percent from the true level")
        outputLevel.slider.moveTo(0.371)
        _assert(Math.abs(lastOutputVolume - 0.371) < 0.00001 && outputLevel.reading === "37%",
                "dragging keeps arbitrary levels")
        outputLevel.slider.handleKey(Qt.Key_End)
        outputLevel.slider.handleKey(Qt.Key_Right)
        _assert(lastOutputVolume === 1 && audio.volume === 1, "keyboard volume clamps at maximum")
        fakeAudioModel.volume = 0.63
        outputLevel.slider.pointerPress(0)
        _assert(lastOutputVolume === 0 && outputLevel.slider.pointerFocus &&
                !outputLevel.slider.focusVisible,
                "clicking the slider moves it without a focus ring")
        route.forceActiveFocus(Qt.TabFocusReason)
        _assert(!outputLevel.slider.pointerFocus, "leaving the slider forgets pointer focus")
        fakeAudioModel.volume = 0.63

        var micReading = _findObject(panel, "audio-microphone-reading")
        var micMute = _findObject(panel, "audio-microphone-mute")
        var micMeter = _findObject(panel, "audio-microphone-meter")
        var micAction = _findObject(panel, "audio-microphone-choice")
        _assert(_contains(micAction, micMeter) && _contains(micAction, micReading) && _contains(
                    micAction, _findObject(panel, "audio-microphone-caret")) && !_contains(micAction,
                                                                                           micMute), "microphone name, level and caret form one action beside an independent mute")
        _assert(micReading.visible && micReading.text === "Muted" && !micMeter.visible && micMute.silent
                && micMute.iconName === "microphone-off",
                "muted microphone shows its state in place of the meter")
        outputLevel.muteButton.trigger()
        _assert(audio.muted && outputLevel.reading === "Muted" && outputLevel.muteButton.silent
                && outputLevel.muteButton.iconName === "volume-mute",
                "output mute button mutes and the reading says so")
        _assert(Qt.colorEqual(outputLevel.readingText.color, fixtureTheme.semantic.status.danger)
                && Qt.colorEqual(micReading.color, outputLevel.readingText.color),
                "output and microphone mute share the danger colour")
        _assert(outputLevel.slider.position === 0.63, "muted slider keeps the true level")
        outputLevel.slider.moveTo(0.5)
        _assert(!audio.muted && outputMuteCalls === 2 && Math.abs(lastOutputVolume - 0.5) < 0.00001,
                "raising the muted output volume unmutes it")
        micMute.trigger()
        _assert(!audio.inputMuted && micMeter.visible && !micReading.visible,
                "microphone mute button unmutes")
        fakeAudioModel.inputVolume = 0.4
        _assert(micMeter.lit === 6, "microphone dots show the input level")

        _assert(panel.tracksPosition === false, "closed panel does not track position")
        panel.open("{}")
        _assert(panel.tracksPosition && audio.media.positionTrackingRefs === 1,
                "open media plate holds a position ref")
        route.trigger()
        var outputChoices = _findObject(panel, "audio-output-choices")
        _assert(panel.companionMode === "outputs" && outputChoices.visible,
                "hero opens the output choices")
        _assert(audio.media.positionTrackingRefs === 0,
                "hidden media plate releases its position ref")
        var headset = _choice(outputChoices, "Headset")
        _assert(headset !== null && !headset.picked && _choice(outputChoices, "Speakers").picked,
                "output choices mark the active output")
        _assert(headset.iconName === "headphones" && _choice(outputChoices, "Speakers").iconName
                === "speaker", "output choices use device icons")
        headset.trigger()
        _assert(selectedOutput === "sink.headset" && panel.drawer === "" && panel.companionMode
                === "media", "choosing an output closes the choices")
        _assert(audio.media.positionTrackingRefs === 1, "media plate reacquires its position ref")

        var micChoice = _findObject(panel, "audio-microphone-choice")
        micChoice.trigger()
        var inputLevel = _findObject(panel, "audio-input-level")
        _assert(panel.companionMode === "input" && inputLevel.visible && inputLevel.reading
                === "40%", "microphone name opens the input level")
        inputLevel.slider.handleKey(Qt.Key_Left)
        _assert(Math.abs(lastInputVolume - 0.35) < 0.00001, "input level moves five percent")
        inputLevel.muteButton.trigger()
        _assert(audio.inputMuted && inputLevel.reading === "Muted" && Qt.colorEqual(
                    inputLevel.readingText.color, fixtureTheme.semantic.status.danger),
                "input level mute matches the output mute colour")
        inputLevel.slider.moveTo(0.6)
        _assert(audio.inputMuted && Math.abs(lastInputVolume - 0.6) < 0.00001,
                "moving the input level leaves the microphone muted")
        micChoice.trigger()
        _assert(panel.drawer === "", "microphone name closes the input level")

        var mediaPlate = _findObject(panel, "audio-media-plate")
        _assert(mediaPlate.visible && mediaPlate.choosesPlayer, "media plate shows")
        _assert(mediaPlate.formatTime(147 * 60 + 27) === "2:27:27",
                "long playback duration uses hours minutes and seconds")
        _assert(mediaPlate.formatTime(147) === "2:27",
                "short playback duration uses minutes and seconds")
        var albumArt = _findObject(panel, "audio-album-art")
        _assert(albumArt.asynchronous === true, "album art decodes off the GUI thread")
        var artPixels = Math.ceil(panel.artSize * panel.artPixelRatio)
        _assert(albumArt.sourceSize.width === artPixels && albumArt.sourceSize.height === artPixels,
                "album art decodes at displayed size")
        _assert(String(albumArt.source) === "file:///fixture-cover.png",
                "open panel loads album art")
        _findObject(panel, "audio-previous").trigger()
        _findObject(panel, "audio-play-pause").trigger()
        _findObject(panel, "audio-next").trigger()
        _assert(previousCalls === 1 && playPauseCalls === 1 && nextCalls === 1,
                "transport buttons drive the selected player")
        var title = _findObject(panel, "audio-track-title")
        var artist = _findObject(panel, "audio-track-artist")
        var source = _findObject(panel, "audio-player-choice")
        var sourceCaret = _findObject(panel, "audio-player-caret")
        _assert(title.text === "Playing track" && artist.visible && artist.text === "Artist B"
                && source.visible && source.effectiveAccessibleName
                === "Choose media player, Playing Player",
                "title, artist and player source sit on their own lines")
        _assert(source.canActivate && sourceCaret.visible && _contains(source, sourceCaret) &&
                !_contains(source, title) && !_contains(source, artist),
                "only the source line chooses a player")
        fakeMediaModel.players = [playingPlayer]
        _assert(!mediaPlate.choosesPlayer && source.visible && !source.canActivate &&
                !sourceCaret.visible && !source.trigger() && panel.drawer === "",
                "a lone player shows its name without a dead selector")
        fakeMediaModel.players = [pausedPlayer, playingPlayer]
        audio.mediaModel = fallbackMediaModel
        _assert(title.text === "Unknown track" && !artist.visible && source.visible && !source.canActivate,
                "artist line hides when it would repeat the player name")
        audio.mediaModel = fakeMediaModel
        var seek = _findObject(panel, "audio-seek")
        _assert(Math.abs(seek.fraction - 45 / 240) < 0.00001,
                "seek scrubber shows the real position")
        seek.seekToFraction(0.5)
        _assert(seekTarget === 120, "scrubber seeks to the chosen point")
        seek.handleKey(Qt.Key_Right)
        _assert(seekTarget === 55, "scrubber keys seek ten seconds")
        seek.pointerPress(seek.trackStart + seek.trackSpan / 4)
        _assert(seek.pointerFocus && !seek.focusVisible && Math.abs(seek.fraction - 0.25) < 0.00001,
                "clicking the scrubber previews without a focus ring")
        seek.seekToFraction(seek.fraction)
        _assert(seekTarget === 60 && seek.previewFraction === -1,
                "releasing the scrubber seeks to the pressed tick")
        var repeat = _findObject(panel, "audio-repeat")
        _assert(repeat.iconName === "repeat" && !repeat.lit, "repeat starts off")
        audio.media.cycleRepeat()
        _assert(repeat.iconName === "repeat" && repeat.lit, "repeat all lights the repeat icon")
        audio.media.cycleRepeat()
        _assert(repeat.iconName === "repeat-one" && repeat.lit && _descendants(repeat).filter(
                    function (item) {
                        return item.text !== undefined
                    }).length === 0, "repeat one uses its own icon without a badge")
        _assert(repeat.effectiveAccessibleName === "Repeat track", "repeat one keeps its label")
        audio.media.cycleRepeat()
        _assert(playingPlayer.loopState === "none", "repeat cycles back to off")
        _assert(_findObject(panel, "audio-shuffle").visible && _findObject(panel,
                                                                           "audio-repeat").visible,
                "shuffle and repeat stay available")
        playingPlayer.lengthSupported = false
        _assert(!seek.visible && _findObject(panel, "audio-shuffle").visible && _findObject(panel,
                                                                                            "audio-repeat").visible,
                "streams without a duration keep supported playback controls")
        playingPlayer.lengthSupported = true
        _findObject(panel, "audio-player-choice").trigger()
        var playerChoices = _findObject(panel, "audio-player-choices")
        _assert(panel.companionMode === "players" && playerChoices.visible,
                "track details open the player choices")
        _choice(playerChoices, "Paused Player").trigger()
        _assert(audio.media.playerId === "paused" && panel.drawer === "",
                "choosing a player closes the choices")
        _assert(!_findObject(panel, "audio-seek").enabled,
                "scrubber follows the player seek capability")
        audio.media.selectPlayer("playing")

        fakeMediaModel.players = []
        _assert(panel.companionMode === "" && !companionPlate.visible
                && audio.media.positionTrackingRefs === 0, "no player leaves only the hero plate")
        fakeMediaModel.players = [pausedPlayer, playingPlayer]
        audio.mediaModel = failedMediaModel
        _assert(panel.companionMode === "media-error" && _findObject(panel,
                                                                     "audio-media-error").visible,
                "media failure shows in the companion plate")
        audio.mediaModel = fakeMediaModel
        _assert(audio.media.positionTrackingRefs === 1, "media plate returns after a failure")

        var secondPanel = viewComponents[1].createObject(geometryWindow.contentItem, {
                                                             context: fakeContext,
                                                             service: audio,
                                                             screen: outputScreen,
                                                             outputId: outputId + "-second"
                                                         })
        secondPanel.open("{}")
        _assert(audio.media.positionTrackingRefs === 2,
                "each open panel holds a position tracking ref")
        panel.open("{}")
        _assert(audio.media.positionTrackingRefs === 2, "reopening does not double count")
        secondPanel.close()
        _assert(audio.media.positionTrackingRefs === 1, "closing releases its ref")
        route.trigger()
        panel.close()
        _assert(audio.media.positionTrackingRefs === 0 && !audio.media.positionTracking
                && panel.drawer === "", "closing every panel stops tracking and resets the drawer")
        _assert(String(albumArt.source) === "", "closed panel does not load album art")
        secondPanel.destroy()
        panel.destroy()

        var downPanel = viewComponents[1].createObject(geometryWindow.contentItem, {
                                                           context: fakeContext,
                                                           service: unavailableAudio,
                                                           screen: outputScreen,
                                                           outputId: outputId
                                                       })
        downPanel.visible = true
        var downRoute = _findObject(downPanel, "audio-output-route")
        _assert(downRoute.effectiveAccessibleName === "PipeWire unavailable" &&
                !downRoute.canActivate && !_findObject(downPanel, "audio-output-level").visible &&
                !_findObject(downPanel, "audio-microphone-row").visible,
                "unavailable PipeWire leaves a disabled hero")
        downRoute.trigger()
        _assert(downPanel.drawer === "", "unavailable hero does not open choices")
        var settings = _findObject(downPanel, "audio-unavailable-settings")
        _assert(settings.visible && settings.canActivate,
                "settings remain reachable without a device")
        downPanel.destroy()

        fakeAudioModel.volume = 1.4
        fakeAudioModel.inputVolume = 0.3
        fakeAudioModel.inputMuted = true
        outputMuteCalls = 0
        inputMuteCalls = 0
        selectedOutput = ""
        previousCalls = 0
        playPauseCalls = 0
        nextCalls = 0
        seekTarget = -1
        _assert(audio.apiVersion === "1", "audio API version")
        _assert(audio.volume === 1, "read volume clamp")
        _assert(audio.inputVolume === 0.3, "microphone level")
        _assert(audio.outputName === "Fixture speakers", "output metadata")
        _assert(audio.inputName === "Fixture microphone", "input metadata")
        _assert(audio.outputs.length === 2, "output device list")
        _assert(audio.setVolume(2.5) === "ok" && lastOutputVolume === 1, "write volume upper clamp")
        _assert(audio.setVolume(-4) === "ok" && lastOutputVolume === 0, "write volume lower clamp")
        _assert(audio.setInputVolume(9) === "ok" && lastInputVolume === 1, "microphone upper clamp")
        _assert(audio.toggleMuted() === "ok" && outputMuteCalls === 1, "output mute")
        _assert(audio.toggleInputMuted() === "ok" && inputMuteCalls === 1, "microphone mute")
        _assert(audio.selectOutput("sink.headset") === "ok" && selectedOutput === "sink.headset",
                "output selection")
        fakeAudioModel.selectStatus = "error"
        _assert(audio.selectOutput("sink.speakers") === "error", "output selection failure")
        fakeAudioModel.selectStatus = "ok"
        _assert(audio.selectOutput("not-an-output") === "unavailable" && selectedOutput
                === "sink.speakers", "unknown output containment")
        audio._parseOutputs('[{"name":"z","description":"Bluetooth Headset"},'
                            + '{"name":"a","description":"Speakers"}]')
        _assert(audio.systemOutputs.length === 2 && audio.systemOutputs[0].name === "z",
                "output list parsing")
        _assert(audio.systemOutputs[0].iconName === "headphones", "output icon classification")
        audio._parseOutputs("not-json")
        _assert(audio.errorMessage === "Could not read output devices"
                && audio.systemOutputs.length === 0, "output list parse failure")
        _assert(unavailableAudio.setVolume(0.5) === "unavailable"
                && unavailableAudio.toggleInputMuted() === "unavailable",
                "unavailable audio containment")

        _assert(media.playerId === "playing", "active player first")
        _assert(media.title === "Playing track" && media.artist === "Artist B" && media.album === "Album B",
                "media metadata")
        _assert(media.playerSummaries.length === 2 && media.playerSummaries[1].selected,
                "multiple player summaries")
        _assert(media.previous() === "ok" && previousCalls === 1, "previous transport")
        _assert(media.togglePlaying() === "ok" && playPauseCalls === 1, "play pause transport")
        _assert(media.next() === "ok" && nextCalls === 1, "next transport")
        _assert(media.seekTo(999) === "ok" && seekTarget === 240, "absolute seek clamp")
        _assert(media.seekBy(-10) === "ok" && seekTarget === 35, "relative seek backward")
        _assert(media.seekBy(10) === "ok" && seekTarget === 55, "relative seek forward")
        _assert(media.toggleShuffle() === "ok" && requestedShuffle, "shuffle control")
        _assert(media.cycleRepeat() === "ok" && requestedRepeat === "playlist", "repeat playlist")
        _assert(media.cycleRepeat() === "ok" && requestedRepeat === "track", "repeat track")
        _assert(media.cycleRepeat() === "ok" && requestedRepeat === "none", "repeat none")
        _assert(media.selectPlayer("paused") === "ok" && media.playerId === "paused",
                "explicit player selection")
        _assert(media.previous() === "unavailable" && previousCalls === 1,
                "previous capability gate")
        _assert(media.seekTo(30) === "unavailable" && seekTarget === 55, "seek capability gate")
        _assert(media.seekBy(10) === "unavailable" && seekTarget === 55,
                "relative seek capability gate")
        _assert(media.toggleShuffle() === "unavailable", "shuffle capability gate")
        _assert(media.cycleRepeat() === "unavailable", "repeat capability gate")
        _assert(fallbackMedia.title === "Unknown track" && fallbackMedia.artist
                === "Fallback Player" && fallbackMedia.artUrl.toString() === "",
                "metadata fallback")
        _assert(failedMedia.state === "error" && failedMedia.errorMessage
                === "Fixture MPRIS failure", "media failure state")
        _assert(unavailableMedia.state === "unavailable" && unavailableMedia.next()
                === "unavailable", "media unavailable state")

        startGeometry()
    }

    function startGeometry() {
        geometryPanel = viewComponents[1].createObject(geometryWindow.contentItem, {
                                                           context: fakeContext,
                                                           service: audio,
                                                           screen: Quickshell.screens[0],
                                                           outputId: "geometry"
                                                       })
        geometryPanel.visible = true
        geometryPanel.width = Qt.binding(function () {
            return geometryPanel.implicitWidth
        })
        geometryPanel.height = Qt.binding(function () {
            return geometryPanel.implicitHeight
        })
        geometryPanel.open("{}")
        geometryTimer.start()
    }

    function runGeometry() {
        var panel = geometryPanel
        var mainPlate = _findObject(panel, "audio-main-plate")
        var companionPlate = _findObject(panel, "audio-companion-plate")
        var gap = fixtureTheme.metrics.spaceUnit * 2 + 2
        _assert(panel.plateGap === gap && Math.abs(companionPlate.y - mainPlate.y - mainPlate.height
                                                   - gap) < 0.5,
                "plates are separated by the plate gap")
        _assert(mainPlate.width === fixtureTheme.metrics.panelWidth && companionPlate.width
                === mainPlate.width, "plates span the panel width")
        _assert(Math.abs(panel.implicitHeight - companionPlate.y - companionPlate.height) < 0.5,
                "panel height follows both plates")
        var route = _findObject(panel, "audio-output-route")
        _assert(route.height === fixtureTheme.metrics.spaceUnit * 15 && route.width
                === fixtureTheme.metrics.panelWidth - 14, "hero output selector keeps its size")
        _assert(mainPlate.height > route.height + 70,
                "hero plate holds the level and microphone rows")
        var seek = _findObject(panel, "audio-seek")
        _assert(seek.width > 120 && seek.tickCount > 20, "seek ticks fill the scrub row")
        var tickBars = _findObject(seek, "audio-seek-ticks").children.filter(function (item) {
            return item.center !== undefined
        }).sort(function (a, b) {
            return a.x - b.x
        })
        var evenTicks = tickBars.length === seek.tickCount
        for (var t = 0; t < tickBars.length; t++) {
            evenTicks = evenTicks && tickBars[t].height === seek.tickHeight && tickBars[t].width
                    === seek.tickWidth && tickBars[t].radius === seek.tickWidth / 2
            if (t > 0)
                evenTicks = evenTicks && Math.abs(tickBars[t].x - tickBars[t - 1].x - seek.pitch)
                        < 0.001

        }
        _assert(evenTicks && seek.tickHeight >= fixtureTheme.metrics.spaceUnit * 3,
                "seek ticks are tall, rounded, equal and evenly spaced")
        _assert(seek.trackStart - seek.tickWidth / 2 >= 0 && seek.trackStart + seek.trackSpan
                + seek.tickWidth / 2 <= seek.width, "seek ticks stay inside the scrubber")
        var playhead = seek.playhead
        _assert(playhead.visible && playhead.height > seek.tickHeight + 4 && Math.abs(playhead.x
                                                                                      + playhead.width
                                                                                      / 2 - seek.playheadCenter)
                <= 0.5 && Math.abs(seek.playheadCenter - seek.trackStart - seek.trackSpan * 45
                                   / 240) < 0.001, "playhead marks the real position without hover")
        var litBefore = true
        var dimAfter = true
        var clearAround = true
        for (var u = 0; u < tickBars.length; u++) {
            var bar = tickBars[u]
            if (Math.abs(bar.center - seek.playheadCenter) <= (playhead.width + bar.width) / 2 + 1)
                clearAround = clearAround && !bar.visible
            else if (bar.center < seek.playheadCenter)
                litBefore = litBefore && Qt.colorEqual(bar.color,
                                                       fixtureTheme.semantic.content.primary)
            else
                dimAfter = dimAfter && Qt.colorEqual(bar.color,
                                                     fixtureTheme.semantic.outline.strong)
        }
        _assert(litBefore && dimAfter && clearAround,
                "ticks fill up to a playhead that stands clear of them")
        var micAction = _findObject(panel, "audio-microphone-choice")
        var micCaret = _findObject(panel, "audio-microphone-caret")
        var micMute = _findObject(panel, "audio-microphone-mute")
        var micMeter = _findObject(panel, "audio-microphone-meter")
        var routeCaretRight = route.mapToItem(panel, route.width, 0).x - fixtureTheme.metrics.spaceUnit
                * 3 - 1
        micAction.focusFromPointer()
        _assert(micAction.activeFocus && !micAction.focusVisible,
                "clicking the microphone drawer should not leave an outline")
        route.forceActiveFocus(Qt.TabFocusReason)
        _assert(route.focusVisible && !micAction.pointerFocus,
                "tabbing away from a clicked action should restore visible keyboard focus")
        route.focusFromPointer()
        route.handleKey(Qt.Key_Left, 0, false)
        _assert(route.focusVisible, "using the keyboard should restore focus on the same action")
        var caretRight = micCaret.mapToItem(panel, micCaret.width, 0).x
        _assert(micMeter.visible && micCaret.mapToItem(panel, 0, 0).x >= micMeter.mapToItem(panel,
                                                                                            micMeter.width,
                                                                                            0).x && Math.abs(
                    caretRight - routeCaretRight) < 0.5,
                "microphone caret sits at the far right after the level")
        _assert(micMute.mapToItem(panel, micMute.width, 0).x <= micAction.mapToItem(panel, 0, 0).x
                + 0.5, "microphone mute stays outside the level action")
        var title = _findObject(panel, "audio-track-title")
        var artist = _findObject(panel, "audio-track-artist")
        var source = _findObject(panel, "audio-player-choice")
        var sourceName = source.mapToItem(panel, 0, 0)
        _assert(title.mapToItem(panel, 0, 0).y + title.height <= artist.mapToItem(panel, 0, 0).y
                + 0.5 && artist.mapToItem(panel, 0, 0).y + artist.height <= sourceName.y + 0.5,
                "title, artist and source stack top to bottom")
        var outputLevel = _findObject(panel, "audio-output-level")
        var thumb = _findObject(outputLevel, "sound-slider-thumb")
        fakeAudioModel.volume = 0.63
        _assert(Math.abs(thumb.x - 0.63 * (outputLevel.slider.width - thumb.width)) < 0.5,
                "slider thumb sits at the true level")
        outputLevel.slider.moveTo(outputLevel.slider.fractionAt(outputLevel.slider.width / 2))
        _assert(Math.abs(lastOutputVolume - 0.5) < 0.00001, "pointer position maps onto the track")
        fakeAudioModel.volume = 1.4
        geometryPanel.close()
        geometryPanel.destroy()
        console.log("AUDIO_MEDIA_FIXTURE_OK checks=" + checks)
        Qt.quit()
    }

    function _descendants(item) {
        var result = [item]
        var children = item.children || []
        for (var i = 0; i < children.length; i++)
            result = result.concat(_descendants(children[i]))
        return result
    }

    function _contains(container, item) {
        return _descendants(container).indexOf(item) >= 0
    }

    function _choice(container, label) {
        var items = _descendants(container)
        for (var index = 0; index < items.length; index++)
            if (items[index].label === label && typeof items[index].trigger === "function")
                return items[index]
        return null
    }

    function _findObject(item, name) {
        if (!item)
            return null
        if (item.objectName === name)
            return item
        var children = item.children || []
        for (var index = 0; index < children.length; index++) {
            var found = _findObject(children[index], name)
            if (found)
                return found
        }
        return null
    }

    function _assert(condition, name) {
        if (!condition) {
            console.error("AUDIO_MEDIA_FIXTURE_FAIL " + name)
            Qt.quit()
            throw new Error(name)
        }
        checks++
    }
}
