const assert = require("node:assert/strict")
const fs = require("node:fs")
const path = require("node:path")

const pluginDir = path.join(__dirname, "../../plugins/builtin/notifications")
const read = file => fs.readFileSync(path.join(pluginDir, file), "utf8")
const cardSource = read("NotificationCard.qml")
const deckSource = read("NotificationDeck.qml")
const toastsSource = read("NotificationToasts.qml")
const widgetSource = read("Widget.qml")
const springSource = read("SpringValue.qml")
const noticeSource = read("QuietNotice.qml")
const actionSource = fs.readFileSync(path.join(__dirname, "../../ui/ShellPlainAction.qml"), "utf8")
const pluginServiceSource = read("Service.qml")
const viewSources = cardSource + deckSource + toastsSource + widgetSource + noticeSource + actionSource
const manifest = JSON.parse(read("manifest.json"))
const serviceSource = fs.readFileSync(path.join(__dirname, "../../services/NotificationService.qml"), "utf8")
const stormPath = path.join(__dirname, "../../../design-lab/fixtures/notification-storm.json")
const storm = JSON.parse(fs.readFileSync(stormPath, "utf8"))
const emptyPath = path.join(__dirname, "../../../design-lab/fixtures/notification-empty.json")
const empty = JSON.parse(fs.readFileSync(emptyPath, "utf8"))

assert(!fs.existsSync(path.join(pluginDir, "NotificationCenter.qml")))
assert.deepEqual(manifest.kinds, ["service", "bar-widget", "overlay"])
assert.equal(manifest.entryPoints.panel, undefined)
assert.equal(manifest.stateSchemaVersion, 3)
assert.match(widgetSource, /onClicked:\s*if \(service\)\s+service\.toggleQuietFrom\(root\.outputId\)/)
assert.match(widgetSource, /iconName:\s*quiet \? "moon" : "notifications"/)
assert.match(widgetSource, /label:\s*service \? service\.heldBadgeText : ""/)
assert.doesNotMatch(widgetSource, /surfaceToggle|unread/)
assert.doesNotMatch(serviceSource, /history|unread|markRead|openCenter|centerRows/i)
assert.doesNotMatch(viewSources + pluginServiceSource, /history|unread|markRead|openCenter|centerRows|NotificationCenter/i,
    "no notification center, history or unread badge")

assert.match(pluginServiceSource, /^Services\.NotificationService \{/m)
assert.doesNotMatch(pluginServiceSource,
    /function (setQuiet|toggleQuiet|hold|holdBlockedRows|replayHeld|dismiss|dismissAll|invokeAction|insertPopup|handleNotification)\(/,
    "the plugin service adds the quiet notice without overriding notification policy")
assert.match(pluginServiceSource, /readonly property int quietNoticeDuration:\s*1350/)
assert.match(pluginServiceSource, /Timer \{[\s\S]*interval:\s*root\.quietNoticeDuration/)
assert.match(pluginServiceSource, /if \(!quiet && held\.length > 0\) \{\s*endQuietNotice\(\)/,
    "replayed cards confirm quiet ending, so no notice covers them")
assert.doesNotMatch(viewSources, /\bTimer \{|PauseAnimation|SequentialAnimation|NumberAnimation|Behavior on/,
    "views time the notice through the service and animate only through springs")
assert.match(noticeSource, /quiet \? "moon" : "notifications"/)
assert.match(noticeSource, /quiet \? "Quiet mode on" : "Notifications on"/)
assert.match(toastsSource, /String\(\s*service\.quietNoticeOutputId \|\| ""\) === outputId/)
assert.match(toastsSource, /overlayVisible:\s*rendered\.length > 0 \|\| noticeMapped/)
assert.match(toastsSource, /y:\s*root\.decksTop\s+width:\s*root\.cardWidth\s+height:\s*Math\.max\(1, root\.extent - root\.decksTop\)/,
    "the notice never takes pointer input")

assert.match(cardSource, /textFormat:\s*Text\.PlainText/)
assert.doesNotMatch(cardSource + deckSource + toastsSource, /openUrlExternally|execDetached/)
assert.doesNotMatch(cardSource, /textFormat:\s*Text\.StyledText/)
assert.match(serviceSource, /bodyMarkupSupported:\s*false/)
assert.match(cardSource, /import "\.\.\/\.\.\/\.\.\/ui" as Ui/)
assert.match(cardSource, /Ui\.ShellPlate \{/)
assert.match(cardSource, /text:\s*"Actions expired"/)
assert.match(cardSource, /readonly property var theme:\s*context\.theme\s*$/m)
assert.doesNotMatch(viewSources, /theme\.colors|theme\.controls|#[0-9a-fA-F]{3,8}/)
assert.equal([...cardSource.matchAll(/textFormat:\s*Text\.PlainText/g)].length, 3,
    "summary, source and body render as plain text")
assert.match(cardSource, /readonly property bool detailed:\s*expanded \|\| critical/)
assert.match(cardSource, /readonly property bool critical:\s*Number\(snapshot\.urgency\) === 2/)
assert.match(cardSource, /showsActionRow:\s*detailed && \(showsButtons \|\| showsLink\)/)
assert.match(cardSource, /bodyLines:\s*detailed \? 6 : 2/)
assert.match(cardSource, /id: viewport[\s\S]*clip: true/, "a growing card reveals its details as its slot grows")
assert.match(deckSource, /Binding \{\s*target: toast\s*property: "expanded"\s*value: root\.expanded\s*when: !slot\.exiting\s*restoreMode: Binding\.RestoreNone/,
    "a leaving card keeps the layout it had")
assert.match(deckSource, /peek:\s*7\b/)
assert.match(deckSource, /ghostInsets:\s*\[0, 10, 22\]/)
assert.doesNotMatch(deckSource, /countText|countFade/, "stacks show depth with ghost plates, not a count")

assert.match(cardSource, /if \(root\.canActivate\)\s+root\.service\.invokeAction\(root\.snapshot\.key, "default"\)\s*else\s+root\.service\.dismiss\(root\.snapshot\.key\)/)
assert.doesNotMatch(cardSource + serviceSource, /mute(Source|s\b)|showOverflow|"more"/,
    "no per-source mutes and no overflow menu")
assert.match(cardSource, /Flow \{[\s\S]*model:\s*root\.actionState === "available" \? root\.buttonActions : \[\]/,
    "every button shows inline, wrapping when needed")
assert.match(cardSource, /dismissThreshold:\s*Math\.min\(width \* 0\.25, 80\)/)
assert.match(cardSource, /flickVelocity:\s*420/)
assert.match(cardSource, /Math\.abs\(dx\) > Math\.abs\(dy\) \* 1\.2/)
assert.match(cardSource, /preventStealing:\s*dragging/)
assert.match(cardSource, /readonly property bool hovered:\s*hoverMouse\.containsMouse/)

assert.match(toastsSource, /Motion\.merge\(rendered, decks\.map/)
assert.match(toastsSource, /model:\s*deckKeys/)
assert.match(toastsSource, /overlayVisible:\s*rendered\.length > 0/,
    "the overlay stays mapped until the last exit finishes")
assert.match(toastsSource, /visible:\s*root\.overlayVisible/)
assert.match(toastsSource, /function onFrameSwapped\(\)\s*\{\s*root\.surfaceReady = true\s*\}/,
    "entrances wait for the overlay's first presented frame")
assert.match(toastsSource, /aboveWindows:\s*true/)
assert.match(toastsSource, /WlrLayershell\.layer:\s*WlrLayer\.Overlay/)
assert.match(toastsSource, /WlrLayershell\.namespace:\s*"stillsuit\.notifications"/)
assert.match(toastsSource, /mask:\s*Region\s*\{\s*item:\s*inputArea\s*\}/)
assert.match(deckSource, /Motion\.merge\(rendered, rows\.map/)
assert.match(deckSource, /model:\s*renderedKeys/)
assert.match(deckSource, /onSettled:\s*if \(slot\.exiting && value === 0\)\s+root\.dropRow\(slot\.rowKey\)/)
assert.match(deckSource, /function syncHovered\(\)/)
assert.match(deckSource, /service\.setDeckHovered\(deckKey, hovered\)/)

assert.match(springSource, /FrameAnimation/)
assert.match(springSource, /Motion\.solve\(spring, offset, velocity\)/)
assert.doesNotMatch(deckSource + toastsSource, /NumberAnimation|Easing\.OutCubic/)
for (const source of [deckSource, toastsSource, cardSource]) {
    const springs = [...source.matchAll(/SpringValue \{[\s\S]*?\n\s*\}/g)]
    assert(springs.length > 0)
    for (const match of springs)
        assert.match(match[0], /instant:\s*root\.reducedMotion/, "every spring honours reduced motion")
}
assert.match(toastsSource, /id: noticePresence[\s\S]*?hold: !root\.surfaceReady/,
    "the notice waits for the overlay's first frame like the cards do")

for (const name of ["closeRow", "invokeAction"]) {
    const body = serviceSource.split(`function ${name}(`)[1].split(/\n    function /)[0]
    assert.doesNotMatch(body, /flushState\(\)/, `${name} goes through the persist() debounce`)
    assert.match(body, /persist\(\)/)
}

const ipc = serviceSource.split("IpcHandler {")[1]
assert.deepEqual([...ipc.matchAll(/function (\w+)\(/g)].map(match => match[1]), ["status", "toggleQuiet", "setQuiet"])

assert.equal(
    storm.notifications.slice(-5).filter(notification => notification.appName === "Slack").length,
    3,
    "the storm fixture ends with a three-card Slack deck"
)
assert.deepEqual(empty.notifications, [], "the workbench has a stable empty notification state")

console.log("notification-card-source: ok")
