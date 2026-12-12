.pragma library

var lowRemaining = 12
var resetLetterSpacing = -0.35
var weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
var months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
var cadencePattern = /^(.*?)\s*\b(\d+\s+hours?|\d+\s+minutes?|weekly|session|monthly|daily|limit)$/i

function tint(color, alpha) {
    var parsed = Qt.color(color)
    return Qt.rgba(parsed.r, parsed.g, parsed.b, Math.max(0, Math.min(1, alpha)))
}

function strongWeight(typography) {
    return Math.round(typography.weightMedium + (typography.weightBold - typography.weightMedium)
                      * 0.7)
}

function providerLabel(provider) {
    var name = String(provider)
    return name === "claude" ? "Claude Code" : name === "antigravity" ? "Antigravity" : "Codex"
}

function providerTool(provider) {
    var name = String(provider)
    return name === "claude" ? "Claude Code" : name === "antigravity" ? "agy" : "Codex"
}

function remainingPercent(window) {
    var used = Number(window ? window.used : NaN)
    if (!isFinite(used))
        return -1
    return Math.max(0, Math.min(100, 100 - Math.round(used * 100)))
}

function cadenceLabel(text) {
    var match = /^(\d+)\s+(hour|minute)$/i.exec(String(text))
    if (!match)
        return String(text)
    var count = Number(match[1])
    var unit = match[2].toLowerCase()
    if (unit === "hour" && count >= 48 && count % 24 === 0) {
        count = count / 24
        unit = "day"
    }
    return count + " " + unit + (count === 1 ? "" : "s")
}

function splitLabel(label) {
    var text = String(label || "").trim()
    var match = cadencePattern.exec(text)
    if (!match)
        return {
            family: "",
            name: text || "Limit"
        }
    var cadence = match[2]
    var known = cadence.toLowerCase()
    if (known === "weekly" || known === "session" || known === "monthly" || known === "daily"
            || known === "limit")
        cadence = cadence.charAt(0).toUpperCase() + cadence.slice(1).toLowerCase()
    return {
        family: match[1].trim(),
        name: cadenceLabel(cadence)
    }
}

function groupWindows(windows) {
    var groups = []
    var list = windows && typeof windows.length === "number" ? windows : []
    for (var index = 0; index < list.length; index++) {
        var window = list[index]
        if (!window)
            continue
        var parts = splitLabel(window.label)
        var group = groups.length > 0 && groups[groups.length - 1].family === parts.family
                ? groups[groups.length - 1] : null
        if (!group) {
            group = {
                family: parts.family,
                meters: []
            }
            groups.push(group)
        }
        group.meters.push({
                              id: String(window.id || parts.name),
                              name: parts.name,
                              remaining: remainingPercent(window),
                              resetsAt: String(window.resetsAt || "")
                          })
    }
    return groups
}

function accountMode(account) {
    if (!account)
        return "failed"
    var status = String(account.status || "unavailable")
    var windows = account.windows && account.windows.length > 0
    if (status === "ready" && windows)
        return account.stale === true ? "stale" : "ready"
    if (status === "ready" || status === "empty")
        return "empty"
    if (status === "signed-out" || status === "refresh-required")
        return "away"
    return "failed"
}

function canRetry(account) {
    var mode = accountMode(account)
    if (mode === "stale")
        return true
    var status = String(account && account.status || "")
    return mode === "failed" && (status === "error" || status === "offline")
}

function durationText(milliseconds) {
    var minutes = Math.max(1, Math.ceil(milliseconds / 60000))
    var days = Math.floor(minutes / 1440)
    var hours = Math.floor((minutes % 1440) / 60)
    var rest = minutes % 60
    if (days > 0)
        return days + "d " + hours + "h"
    if (hours > 0)
        return rest > 0 ? hours + "h " + rest + "m" : hours + "h"
    return rest + " min"
}

function clockText(date) {
    var hours = date.getHours()
    var minutes = date.getMinutes()
    var suffix = hours < 12 ? "AM" : "PM"
    var hour = hours % 12 === 0 ? 12 : hours % 12
    return hour + (minutes > 0 ? ":" + (minutes < 10 ? "0" : "") + minutes : "") + " " + suffix
}

function resetText(value, nowMs) {
    var resetMs = Date.parse(String(value || ""))
    if (!isFinite(resetMs))
        return ""
    var remaining = resetMs - nowMs
    if (remaining <= 0)
        return "Resets now"
    if (remaining < 86400000)
        return "Resets in " + durationText(remaining)
    var date = new Date(resetMs)
    if (remaining < 7 * 86400000)
        return "Resets " + weekdays[date.getDay()] + " " + clockText(date)
    return "Resets " + months[date.getMonth()] + " " + date.getDate()
}

function ageText(value, nowMs) {
    var then = Date.parse(String(value || ""))
    if (!isFinite(then))
        return ""
    var elapsed = Math.max(0, nowMs - then)
    if (elapsed < 60000)
        return "just now"
    return durationText(Math.floor(elapsed / 60000) * 60000) + " ago"
}

function staleAgeText(value, nowMs) {
    var age = ageText(value, nowMs)
    if (age === "")
        return ""
    return age === "just now" ? "Just fetched" : age.replace(/ ago$/, " old")
}

function retryText(value, nowMs) {
    var retryMs = Date.parse(String(value || ""))
    if (!isFinite(retryMs) || retryMs <= nowMs)
        return ""
    return "Retrying in " + durationText(retryMs - nowMs)
}

function noteText(account, nowMs) {
    var mode = accountMode(account)
    var parts = []
    if (mode === "stale") {
        parts.push(String(account.staleReason || "Refresh failed"))
        var age = staleAgeText(account.fetchedAt, nowMs)
        if (age !== "")
            parts.push(keepTogether(age))
    } else {
        parts.push(String(account && account.statusText || "Usage unavailable"))
    }
    var retry = retryText(account ? account.retryAt : "", nowMs)
    if (retry !== "")
        parts.push(keepTogether(retry))
    return parts
}

function keepTogether(text) {
    return String(text).replace(/ /g, "\u00a0")
}

function awayLabel(account) {
    return String(account && account.status || "") === "refresh-required" ? "Sign-in expired" :
                                                                            "Signed out"
}

function awayText(account) {
    var text = String(account && account.statusText || "")
    if (text === "" || text === "Not signed in")
        return "Sign in with " + providerTool(account ? account.provider : "") + " to show usage."
    return /[.!?]$/.test(text) ? text : text + "."
}

function accountDetail(account, groups) {
    var parts = []
    if (account && String(account.source || "") !== "default" && String(account.label || "") !== "")
        parts.push(String(account.label))
    var plan = String(account && account.plan || "")
    if (plan !== "")
        parts.push(plan)
    else if (groups.length === 1 && groups[0].family !== "")
        parts.push(groups[0].family)
    return parts.join(" · ")
}

function familyShownInDetail(account, groups) {
    return groups.length === 1 && groups[0].family !== "" && String(account && account.plan || "")
            === ""
}

function meterColumns(accounts, nowMs, measureName, measureReset) {
    var nameWidth = 0
    var resetWidth = 0
    var list = accounts && typeof accounts.length === "number" ? accounts : []
    for (var index = 0; index < list.length; index++) {
        var mode = accountMode(list[index])
        if (mode !== "ready" && mode !== "stale")
            continue
        var groups = groupWindows(list[index].windows)
        for (var group = 0; group < groups.length; group++) {
            var meters = groups[group].meters
            for (var meter = 0; meter < meters.length; meter++) {
                nameWidth = Math.max(nameWidth, measureName(meters[meter].name))
                resetWidth = Math.max(resetWidth, measureReset(resetText(meters[meter].resetsAt,
                                                                         nowMs)))
            }
        }
    }
    return {
        name: Math.max(36, Math.min(64, Math.ceil(nameWidth) + 2)),
        reset: Math.max(84, Math.min(128, Math.ceil(resetWidth) + 2))
    }
}

function headerState(accounts, refreshing, lastError, updatedAt, nowMs) {
    if (refreshing)
        return {
            kind: "refreshing",
            text: "Refreshing"
        }
    if (lastError !== "")
        return {
            kind: "error",
            text: "Update failed"
        }
    var partial = false
    var list = accounts && typeof accounts.length === "number" ? accounts : []
    for (var index = 0; index < list.length; index++) {
        if (accountMode(list[index]) === "stale" || (accountMode(list[index]) === "failed"
                                                     && canRetry(list[index])))
            partial = true
    }
    if (partial)
        return {
            kind: "partial",
            text: "Partial update"
        }
    var age = ageText(updatedAt, nowMs)
    return {
        kind: age === "" ? "idle" : "fresh",
        text: age === "" ? "" : "Updated " + age
    }
}
