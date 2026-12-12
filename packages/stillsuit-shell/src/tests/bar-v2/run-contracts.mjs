import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const fixtureDir = dirname(fileURLToPath(import.meta.url));
const sourceRoot = join(fixtureDir, "../..");
const ownedFiles = [
  "plugins/builtin/bar/Bar.qml",
  "plugins/builtin/bar/WidgetSlot.qml",
  "plugins/builtin/clock/ClockService.qml",
  "plugins/builtin/clock/ClockWidget.qml",
  "plugins/builtin/workspaces/WorkspaceWidget.qml",
  "plugins/builtin/osd/OsdBar.qml",
  "plugins/builtin/osd/OsdBeacon.qml",
  "plugins/builtin/osd/OsdMeter.qml",
  "plugins/builtin/osd/OsdOverlay.qml",
  "plugins/builtin/osd/Service.qml",
];
const sources = Object.fromEntries(ownedFiles.map((path) => [
  path,
  readFileSync(join(sourceRoot, path), "utf8"),
]));
const allSource = Object.values(sources).join("\n");

assert.doesNotMatch(allSource, /theme\.(?:colors|geometry|controls)\b/);
assert.doesNotMatch(allSource, /\.palette\b/);
assert.doesNotMatch(allSource, /#[0-9a-fA-F]{6}/);
assert.doesNotMatch(allSource, /component\.osd\.background/);
assert.doesNotMatch(allSource, /Behavior on (?:implicitWidth|implicitHeight|width|height)/);

const bar = sources["plugins/builtin/bar/Bar.qml"];
assert.match(bar, /context\.theme\.metrics\.barHeight/);
assert.match(bar, /context\.theme\.metrics\.barOuterGap/);
assert.match(bar, /top: true[\s\S]*left: true[\s\S]*right: true/);
assert.match(bar, /exclusiveZone: root\.shadowMode \? 0 : root\.exclusionZone/);
assert.match(bar, /Ui\.ShellSurface/);
assert.match(bar, /kind: "bar"\s*\n\s*radius: 0/);
assert.match(bar, /id: centerSlot[\s\S]*anchors\.centerIn: parent/);
assert.match(bar, /visible: root\.centerRegistrations\.length === 0/);
assert.match(bar, /readonly property var centerRegistrations: registrationsFor\("center"\)/);
assert.doesNotMatch(bar, /model: root\.recordsFor\(/);
assert.match(bar, /values: root\.leftRegistrations\s*\n\s*comparisonMode: ObjectComparison\.Identity/);

const workspaces = sources["plugins/builtin/workspaces/WorkspaceWidget.qml"];
assert.match(workspaces, /id: contentRow[\s\S]*id: workspaceStrip[\s\S]*id: separator[\s\S]*id: columnStrip/);
assert.match(workspaces, /component\.bar\.workspaceActive/);
assert.match(workspaces, /component\.bar\.workspaceIdle/);
assert.match(workspaces, /objectName: "workspace-scroll"[\s\S]*width: workspaceStrip\.width[\s\S]*acceptedButtons: Qt\.NoButton[\s\S]*onWheel[\s\S]*root\.scrollWorkspaces\(wheel\.angleDelta\.y\)/);
assert.doesNotMatch(workspaces, /WheelHandler/);
assert.doesNotMatch(workspaces, /Behavior on|NumberAnimation/);

const clock = sources["plugins/builtin/clock/ClockWidget.qml"];
assert.match(clock, /Ui\.ShellText/);
assert.match(clock, /required property string outputId/);
assert.match(clock, /accessibleName/);

const osdBar = sources["plugins/builtin/osd/OsdBar.qml"];
const osdBeacon = sources["plugins/builtin/osd/OsdBeacon.qml"];
const osdMeter = sources["plugins/builtin/osd/OsdMeter.qml"];
const osdSources = [osdBar, osdBeacon, osdMeter].join("\n");
for (const plate of [osdBar, osdBeacon]) {
  assert.match(plate, /Ui\.ShellPlate \{[\s\S]*radius: height \/ 2[\s\S]*topColor: OsdPlateTone\.lift/);
  assert.match(plate, /Ui\.ShellIcon \{/);
}
assert.match(osdBar, /OsdMeter \{/);
assert.match(osdBar, /component\.osd\.(?:track|fill|text)/);
assert.match(osdMeter, /component\.osd\.track/);
assert.match(osdMeter, /RectangularShadow \{/);
assert.match(osdBar, /semantic\.signal\[signalRole\]/);
assert.match(osdBar, /reducedMotion \? 0 : context\.theme\.motion\.normal/);
assert.doesNotMatch(osdSources, /MultiEffect|layer\.enabled|OsdPlate \{|OsdGlyph|ShellSurface/);

const overlay = sources["plugins/builtin/osd/OsdOverlay.qml"];
assert.match(overlay, /signalRole: "audio"/);
assert.match(overlay, /signalRole: "brightness"/);
assert.match(overlay, /signalRole: "microphone"/);
assert.match(overlay, /OsdBeacon \{[\s\S]*iconName: "microphone-off"/);
assert.match(overlay, /required property string outputId/);
assert.match(overlay,
  /readonly property bool visible: service\.volumeVisible \|\| service\.microphoneVisible\s*\|\| service\.brightnessVisible\n/);
assert.match(overlay, /focusable: false/);
assert.match(overlay, /mask: Region \{\}/);
assert.match(overlay, /WlrLayershell\.keyboardFocus: WlrKeyboardFocus\.None/);
assert.match(overlay, /WlrLayershell\.layer: WlrLayer\.Overlay/);
assert.match(overlay, /exclusiveZone: 0/);
assert.doesNotMatch(overlay, /[Dd]ictat|services\.get/);
const osdService = sources["plugins/builtin/osd/Service.qml"];
assert.doesNotMatch(osdService, /[Dd]ictat/);
assert.match(osdService, /objects: \[Pipewire\.defaultAudioSink, Pipewire\.defaultAudioSource\]/);
assert.match(osdService, /function onDefaultAudioSourceChanged\(\)/);
assert.doesNotMatch(osdService, /\.(?:volume|muted) = |setVolume|setMuted/);

const osdManifest = JSON.parse(readFileSync(
  join(sourceRoot, "plugins/builtin/osd/manifest.json"), "utf8"));
assert.equal(osdManifest.scope.service, "global");
assert.equal(osdManifest.scope.overlay, "per-output");
assert.equal(osdManifest.dependencies, undefined);
assert.ok(!osdManifest.capabilities.includes("workflow-state"));

const themeSource = readFileSync(
  join(sourceRoot, "../themes/catppuccin-mocha.nix"), "utf8");
assert.match(themeSource, /barHeight = 28;/);
assert.match(themeSource, /barOuterGap = 0;/);

console.log("bar v2 source contracts: ok");
