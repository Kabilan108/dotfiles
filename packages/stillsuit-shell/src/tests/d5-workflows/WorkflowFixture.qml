import QtQuick
import Quickshell
import Quickshell.Io
import "plugins/builtin/workflows" as Workflows
import "plugins/builtin/osd" as Osd
import "plugins/builtin/recording" as Recording
import "tests/FixtureTheme.js" as FixtureTheme

ShellRoot {
    id: fixture

    QtObject {
        id: fixtureContext
        property var settings: ({
                                    values: {
                                        meetingStatusPath: Quickshell.env(
                                                               "STILLSUIT_FIXTURE_MEETING_STATE"),
                                        meetingJobsPath: Quickshell.env(
                                                             "STILLSUIT_FIXTURE_MEETING_JOBS"),
                                        meetingHelperPath: Quickshell.env(
                                                               "STILLSUIT_FIXTURE_MEETING_HELPER"),
                                        openHelperPath: Quickshell.env(
                                                            "STILLSUIT_FIXTURE_OPEN_HELPER"),
                                        dictatorSocketPath: Quickshell.env(
                                                                "STILLSUIT_FIXTURE_SOCKET")
                                    }
                                })
        property var compositor: ({
                                      focusedOutputId: "DP-1"
                                  })
        property var theme: FixtureTheme.create()
    }

    Workflows.Service {
        id: workflows
        context: fixtureContext
    }
    Osd.Service {
        id: osdService
        context: fixtureContext
    }
    Recording.CompletionCountdown {
        id: completionCountdown
        property int expirationCount: 0
        onExpired: expirationCount += 1
    }
    Recording.FailedMeetingJobsView {
        id: meetingQueue
        context: fixtureContext
        meeting: workflows.meeting
    }
    property var overlayViews: [
        {
            outputId: "fixture-a",
            service: osdService
        },
        {
            outputId: "fixture-b",
            service: osdService
        }
    ]

    IpcHandler {
        target: "stillsuit-d5-fixture"
        function state(): string {
            return JSON.stringify({
                                      aggregateApiVersion: workflows.apiVersion,
                                      serviceObjects: 1,
                                      osdServiceObjects: 1,
                                      overlays: overlayViews.length,
                                      overlaySharesOsdService: overlayViews[0].service
                                      === overlayViews[1].service,
                                      recording: {
                                          apiVersion: workflows.recording.apiVersion,
                                          phase: workflows.recording.phase,
                                          active: workflows.recording.active
                                      },
                                      meeting: {
                                          apiVersion: workflows.meeting.apiVersion,
                                          phase: workflows.meeting.phase,
                                          status: workflows.meeting.stateStatus,
                                          jobsStatus: workflows.meeting.jobsStateStatus,
                                          visible: workflows.meeting.visible,
                                          failed: workflows.meeting.failed,
                                          completed: workflows.meeting.completed,
                                          completionVisible: workflows.meeting.completionVisible,
                                          failureVisible: workflows.meeting.failureVisible,
                                          label: workflows.meeting.label,
                                          errorMessage: workflows.meeting.errorMessage,
                                          copiedNotePath: workflows.meeting.copiedNotePath,
                                          snapshotSchemaVersion:
                                          workflows.meeting.snapshot.schemaVersion,
                                          command: workflows.meeting.lastCommandJson,
                                          retryingJobId: workflows.meeting.retryingJobId,
                                          jobs: workflows.meeting.jobs
                                      },
                                      queue: {
                                          failedCount: meetingQueue.failedCount,
                                          rowLimit: meetingQueue.rowLimit,
                                          jobs: meetingQueue.failedJobs
                                      },
                                      completion: {
                                          remainingMs: completionCountdown.remainingMs,
                                          remainingSeconds: completionCountdown.remainingSeconds,
                                          running: completionCountdown.running,
                                          interactionActive: completionCountdown.interactionActive,
                                          expirationCount: completionCountdown.expirationCount
                                      },
                                      dictator: {
                                          apiVersion: workflows.dictator.apiVersion,
                                          state: workflows.dictator.visualizerState,
                                          socketConnections: workflows.dictator.socketConnections,
                                          connectionState: workflows.dictator.connectionState,
                                          reconnectAttempts: workflows.dictator.reconnectAttempts,
                                          visible: workflows.dictator.visible,
                                          duration: workflows.dictator.durationText,
                                          levels: workflows.dictator.levels.length
                                      }
                                  })
        }
        function refresh(): string {
            workflows.meeting.refresh()
            return "ok"
        }
        function openResult(): string {
            return workflows.meeting.openResult()
        }
        function copyMeetingPath(): string {
            return workflows.meeting.copyNotePath()
        }
        function openJob(jobId: string): string {
            return workflows.meeting.openResult(jobId)
        }
        function retry(jobId: string): string {
            return workflows.meeting.retry(jobId)
        }
        function doubleRetry(jobId: string): string {
            return JSON.stringify([workflows.meeting.retry(jobId), workflows.meeting.retry(jobId)])
        }
        function completionStart(): string {
            completionCountdown.start()
            return "ok"
        }
        function completionInteract(active: bool): string {
            completionCountdown.interactionActive = active
            return "ok"
        }
        function completionTick(milliseconds: int): string {
            return completionCountdown.tick(milliseconds) ? "expired" : "waiting"
        }
    }
}
