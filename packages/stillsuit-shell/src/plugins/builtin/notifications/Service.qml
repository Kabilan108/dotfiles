import QtQuick
import "../../../services" as Services

Services.NotificationService {
    id: root

    readonly property int quietNoticeDuration: 1350
    property string quietNoticeOutputId: ""
    property bool quietNoticeQuiet: false
    property string requestedNoticeOutputId: ""

    function toggleQuietFrom(outputId) {
        requestedNoticeOutputId = String(outputId || "")
        var result = toggleQuiet()
        requestedNoticeOutputId = ""
        return result
    }

    function endQuietNotice() {
        quietNoticeTimer.stop()
        quietNoticeOutputId = ""
    }

    onQuietChanged: {
        if (!ready || hydrating)
            return
        if (!quiet && held.length > 0) {
            endQuietNotice()
            return
        }
        quietNoticeQuiet = quiet
        quietNoticeOutputId = requestedNoticeOutputId !== "" ? requestedNoticeOutputId :
                                                               focusedOutputId()
        quietNoticeTimer.restart()
    }

    Timer {
        id: quietNoticeTimer
        interval: root.quietNoticeDuration
        repeat: false
        onTriggered: root.quietNoticeOutputId = ""
    }
}
