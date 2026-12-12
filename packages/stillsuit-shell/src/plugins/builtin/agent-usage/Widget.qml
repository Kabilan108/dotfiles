import QtQuick
import "../../../ui" as Ui

Ui.ShellBarCluster {
    id: root

    required property var context
    required property var service
    required property string outputId

    readonly property real defaultMaxUsed: _defaultMaxUsed()
    readonly property int usedPercent: defaultMaxUsed >= 0 ? Math.round(defaultMaxUsed * 100) : -1
    readonly property int remainingPercent: usedPercent >= 0 ? Math.max(0, 100 - usedPercent) : -1
    readonly property bool hasCodex: codexRemaining >= 0
    readonly property bool hasClaude: claudeRemaining >= 0
    readonly property int reportingDefaultCount: (hasCodex ? 1 : 0) + (hasClaude ? 1 : 0)
    readonly property bool stale: _stale("codex") || _stale("claude")

    theme: context.theme
    readonly property bool collapsed: reportingDefaultCount === 0
    iconName: "agent"
    iconSource: hasCodex ? Qt.resolvedUrl("assets/codex.svg") : hasClaude ? Qt.resolvedUrl(
                                                                                "assets/claude.svg") :
                                                                            ""
    secondaryIconSource: hasCodex && hasClaude ? Qt.resolvedUrl("assets/claude.svg") : ""
    readonly property int codexRemaining: _remaining("codex")
    readonly property int claudeRemaining: _remaining("claude")
    readonly property string codexLabel: (_stale("codex") ? "~" : "") + codexRemaining + "%"
    readonly property string claudeLabel: (_stale("claude") ? "~" : "") + claudeRemaining + "%"
    label: hasCodex ? codexLabel : hasClaude ? claudeLabel : ""
    secondaryLabel: hasCodex && hasClaude ? claudeLabel : ""
    tooltipText: stale ? "Weekly limits · Last known usage" : "Weekly limits remaining"
    selected: context.panels && context.panels.selectedId === "stillsuit.agent-usage"
              && context.panels.selectedOutputId === outputId
    accessibleName: !service || !service.available ? "Agent usage unavailable" :
                                                     reportingDefaultCount === 0
                                                     ? "No default agent accounts reporting" : (
                                                           hasCodex ? "Codex weekly "
                                                                      + codexRemaining
                                                                      + "% remaining" : "") + (
                                                           hasCodex && hasClaude ? "; " : "") + (
                                                           hasClaude ? "Claude weekly "
                                                                       + claudeRemaining
                                                                       + "% remaining" : "") + (
                                                           stale ? " (stale)" : "")
    onClicked: context.actions.surfaceToggle("stillsuit.agent-usage", JSON.stringify({
                                                                                         outputId: root.outputId
                                                                                     }))

    function _isReportingDefault(account) {
        return account && String(account.source || "") === "default" && String(account.status
                                                                               || "") === "ready"
                && account.windows && account.windows.length > 0
    }

    function _stale(provider) {
        var accounts = service && service.accounts ? service.accounts : []
        return accounts.some(function (account) {
            return _isReportingDefault(account) && account.provider === provider && account.stale
                    === true && _weeklyUsed(account) >= 0
        })
    }

    function _weeklyUsed(account) {
        var windows = account && account.windows ? account.windows : []
        for (var index = 0; index < windows.length; index++) {
            var window = windows[index]
            if (!window || String(window.label || "") !== "Weekly")
                continue
            var used = Number(window.used)
            if (isFinite(used))
                return Math.max(0, Math.min(1, used))
        }
        return -1
    }

    function _remaining(provider) {
        var accounts = service && service.accounts ? service.accounts : []
        var maximum = -1
        for (var index = 0; index < accounts.length; index++) {
            var account = accounts[index]
            if (!_isReportingDefault(account) || account.provider !== provider)
                continue
            maximum = Math.max(maximum, _weeklyUsed(account))
        }
        return maximum < 0 ? -1 : 100 - Math.round(maximum * 100)
    }

    function _defaultMaxUsed() {
        var accounts = service && service.accounts ? service.accounts : []
        var maximum = -1
        for (var accountIndex = 0; accountIndex < accounts.length; accountIndex++) {
            var account = accounts[accountIndex]
            if (!_isReportingDefault(account))
                continue
            maximum = Math.max(maximum, _weeklyUsed(account))
        }
        return maximum
    }
}
