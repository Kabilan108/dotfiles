pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../ui" as Ui

ColumnLayout {
    id: root

    required property var context
    required property var meeting
    readonly property var theme: context.theme
    property string detailsJobId: ""
    readonly property int rowLimit: 5
    readonly property var failedJobs: _failed(root.meeting ? root.meeting.jobs : []).slice(0,
                                                                                           rowLimit)
    readonly property int failedCount: _failed(root.meeting ? root.meeting.jobs : []).length
    readonly property int rowCount: failedJobs.length
    spacing: 0

    function conciseError(value) {
        var firstLine = String(value || "Meeting processing failed").split("\n")[0].trim()
        return firstLine.length > 110 ? firstLine.slice(0, 107) + "..." : firstLine
    }

    function displayTitle(job) {
        var title = String(job && job.title || "").trim()
        var jobId = String(job && job.jobId || "")
        return title === "" || title === jobId || /^[a-f0-9]{24,}$/i.test(title) ? "Meeting processing failed" :
                                                                                   title
    }

    function hasJob(jobId) {
        var value = String(jobId || "")
        return value !== "" && failedJobs.some(function (job) {
            return job.jobId === value
        })
    }

    function toggleDetails(jobId) {
        detailsJobId = detailsJobId === jobId ? "" : jobId
    }

    function _failed(jobs) {
        var rows = (Array.isArray(jobs) ? jobs : []).filter(function (job) {
            return job && String(job.phase || "") === "error"
        })
        rows.sort(function (left, right) {
            var timeDifference = Number(right.updatedAt || right.createdAt || 0) - Number(left.updatedAt
                                                                                          || left.createdAt
                                                                                          || 0)
            if (timeDifference !== 0)
                return timeDifference
            return String(left.jobId || "").localeCompare(String(right.jobId || ""))
        })
        return rows
    }

    ListHead {
        Layout.fillWidth: true
        theme: root.theme
        text: root.failedCount > root.rowLimit ? "Failed meeting jobs · showing " + root.rowLimit
                                                 + " of " + root.failedCount : "Failed meeting jobs"
    }

    Ui.ShellScrollArea {
        id: failedScroll

        theme: root.theme
        Layout.fillWidth: true
        Layout.fillHeight: true
        maximumHeight: 260
        contentHeight: failedColumn.implicitHeight

        Column {
            id: failedColumn

            width: failedScroll.width

            Repeater {
                model: root.failedJobs

                Item {
                    id: jobRow

                    required property var modelData
                    required property int index
                    readonly property bool detailsOpen: root.detailsJobId === modelData.jobId

                    width: failedColumn.width
                    implicitHeight: jobContent.implicitHeight + root.theme.metrics.spaceUnit * 4

                    Rectangle {
                        visible: jobRow.index > 0
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            leftMargin: root.theme.metrics.spaceUnit * 3 - 1
                            rightMargin: root.theme.metrics.spaceUnit * 3 - 1
                        }
                        height: 1
                        color: root.theme.semantic.outline.subtle
                    }

                    ColumnLayout {
                        id: jobContent

                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            leftMargin: root.theme.metrics.spaceUnit * 3 - 1
                            rightMargin: root.theme.metrics.spaceUnit
                        }
                        spacing: root.theme.metrics.spaceUnit

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: root.theme.metrics.spaceUnit * 3

                            Ui.ShellIcon {
                                Layout.alignment: Qt.AlignTop
                                Layout.topMargin: 1
                                theme: root.theme
                                name: "warning"
                                pixelSize: root.theme.metrics.iconMedium
                                color: root.theme.semantic.status.danger
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Ui.ShellText {
                                    Layout.fillWidth: true
                                    theme: root.theme
                                    text: root.displayTitle(jobRow.modelData)
                                    sizeRole: "label"
                                    elide: Text.ElideRight
                                }

                                Ui.ShellText {
                                    Layout.fillWidth: true
                                    theme: root.theme
                                    text: root.conciseError(jobRow.modelData.error)
                                    sizeRole: "caption"
                                    role: "danger"
                                    elide: Text.ElideRight
                                }

                                Ui.ShellText {
                                    Layout.fillWidth: true
                                    theme: root.theme
                                    text: "Attempt " + jobRow.modelData.attempt
                                    sizeRole: "caption"
                                    role: "muted"
                                }
                            }

                            IconAction {
                                Layout.alignment: Qt.AlignTop
                                theme: root.theme
                                iconName: "info"
                                iconColor: jobRow.detailsOpen ? root.theme.semantic.accent.primary :
                                                                root.theme.semantic.content.secondary
                                accessibleName: jobRow.detailsOpen ? "Hide error details" :
                                                                     "Show error details"
                                Accessible.checked: jobRow.detailsOpen
                                onClicked: root.toggleDetails(jobRow.modelData.jobId)
                            }

                            IconAction {
                                Layout.alignment: Qt.AlignTop
                                Layout.leftMargin: -root.theme.metrics.spaceUnit * 3
                                theme: root.theme
                                iconName: "refresh"
                                iconColor: root.theme.semantic.content.secondary
                                accessibleName: "Retry " + root.displayTitle(jobRow.modelData)
                                busy: Boolean(root.meeting && root.meeting.retryingJobId
                                              === jobRow.modelData.jobId)
                                enabled: Boolean(root.meeting && root.meeting.retryConfigured &&
                                                 !root.meeting.actionRunning)
                                onClicked: root.meeting.retry(jobRow.modelData.jobId)
                            }

                            IconAction {
                                Layout.alignment: Qt.AlignTop
                                Layout.leftMargin: -root.theme.metrics.spaceUnit * 3
                                theme: root.theme
                                iconName: "delete"
                                iconColor: root.theme.semantic.status.danger
                                accessibleName: "Discard " + root.displayTitle(jobRow.modelData)
                                busy: Boolean(root.meeting && root.meeting.discardingJobId
                                              === jobRow.modelData.jobId)
                                enabled: Boolean(root.meeting && root.meeting.retryConfigured &&
                                                 !root.meeting.actionRunning)
                                onClicked: root.meeting.discard(jobRow.modelData.jobId)
                            }
                        }

                        Ui.ShellText {
                            visible: jobRow.detailsOpen
                            Layout.fillWidth: true
                            Layout.leftMargin: root.theme.metrics.iconMedium
                                               + root.theme.metrics.spaceUnit * 3
                            Layout.rightMargin: root.theme.metrics.spaceUnit * 2
                            theme: root.theme
                            text: jobRow.modelData.error || "No error details were recorded."
                            sizeRole: "caption"
                            role: "secondary"
                            monospace: true
                            wrapMode: Text.Wrap
                            maximumLineCount: 8
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
