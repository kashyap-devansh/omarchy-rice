import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "omarchy.workspaces"

  // Every monitor has workspaces 1-10 of its own, which Hyprland numbers in a
  // block of ten per monitor: 1-10, 11-20, and so on (see
  // default/hypr/monitor-workspaces.lua). Each bar shows its own monitor's block,
  // numbered 1-10, and the one that monitor shows, whichever monitor has focus.
  readonly property int slots: 10

  readonly property var monitor: {
    var window = root.QsWindow.window
    var screen = window ? window.screen : null
    return screen ? Hyprland.monitorFor(screen) : Hyprland.focusedMonitor
  }
  readonly property string monitorName: root.monitor ? root.monitor.name : ""

  // Connector -> block, from the file Hyprland keeps them in.
  property var blocks: ({})

  function readBlocks(text) {
    var next = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var fields = lines[i].split("\t")
      if (fields.length >= 3 && fields[1] !== "") next[fields[1]] = parseInt(fields[0], 10)
    }
    root.blocks = next
  }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitor-workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readBlocks(text())
    onLoadFailed: root.readBlocks("")
  }

  function blockOf(id) {
    return Math.floor((id - 1) / root.slots)
  }

  function slotOf(id) {
    return (id - 1) % root.slots + 1
  }

  function activeWorkspaceId() {
    return root.monitor && root.monitor.activeWorkspace ? root.monitor.activeWorkspace.id : -1
  }

  // Until Hyprland has written the file, the workspace a monitor shows is in
  // its own block.
  readonly property int block: {
    var block = root.blocks[root.monitorName]
    if (block !== undefined) return block
    var active = root.activeWorkspaceId()
    return active > 0 ? root.blockOf(active) : 0
  }

  function workspaceById(id) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (values[i].id === id) return values[i]
    }

    return null
  }

  // The first five of the monitor's own, and any of the rest that exist. After
  // them come workspaces that are only visiting: those of a monitor that is
  // unplugged, which had no room to join this one's.
  function workspaceIds() {
    var base = root.block * root.slots
    var ids = [base + 1, base + 2, base + 3, base + 4, base + 5]
    var guests = []
    var values = Hyprland.workspaces.values

    for (var i = 0; i < values.length; i++) {
      var id = values[i].id
      if (id <= 0) continue
      if (root.blockOf(id) === root.block) {
        if (ids.indexOf(id) === -1) ids.push(id)
      } else if (values[i].monitor && values[i].monitor.name === root.monitorName) {
        guests.push(id)
      }
    }

    ids.sort(function(left, right) { return left - right })
    guests.sort(function(left, right) { return left - right })
    return ids.concat(guests)
  }

  function dispatch(expression) {
    if (root.bar) root.bar.run("hyprctl dispatch " + Util.shellQuote(expression))
  }

  function focusWorkspace(id) {
    if (root.blockOf(id) === root.block) {
      root.dispatch("o.workspaces.focus(" + root.slotOf(id) + ", \"" + root.monitorName + "\")")
    } else {
      root.dispatch("hl.dsp.focus({ workspace = \"" + id + "\" })")
    }
  }

  // A wheel notch moves one entry along the row, and a touchpad adds up its
  // smaller deltas until they make a notch's worth.
  property real wheelAccumulator: 0

  function scrollWorkspaces(delta) {
    var wheel = Util.wheelSteps(root.wheelAccumulator, delta)
    root.wheelAccumulator = wheel.remainder
    if (wheel.steps === 0) return

    // Holds at either end rather than wrapping, so a touchpad swipe that runs
    // long stops on the last workspace.
    var ids = root.workspaceIds()
    var index = ids.indexOf(root.activeWorkspaceId())
    if (index === -1) return
    var target = ids[Util.clamp(index - wheel.steps, 0, ids.length - 1)]
    if (target !== ids[index]) root.focusWorkspace(target)
  }

  // The workspace each monitor shows carries its layout: a square tiles, a
  // circle scrolls, and a triangle floats. Clicking it cycles to the next one,
  // as Super + L does.
  property string activeMode: "dwindle"
  property bool modeStale: false

  function modeGlyph(mode) {
    if (mode === "scrolling") return "󰝥"
    if (mode === "floating") return "󰔶"
    return "󱓻"
  }

  // A layout only changes through the layout commands, which ask for a refresh,
  // or a config reload, so each workspace's mode is read once and cached rather
  // than running the script on every workspace switch.
  property var modeCache: ({})
  property int modeGeneration: 0
  property int modeProcWorkspace: -1
  property int modeProcGeneration: 0

  function showActiveMode() {
    var mode = root.modeCache[root.activeWorkspaceId()]
    if (mode !== undefined) root.activeMode = mode
    else readMode()
  }

  function readMode() {
    if (modeProc.running) {
      root.modeStale = true
      return
    }
    var id = root.activeWorkspaceId()
    if (id === -1) return
    root.modeProcWorkspace = id
    root.modeProcGeneration = root.modeGeneration
    modeProc.command = ["omarchy-hyprland-workspace-layout-current", String(id)]
    modeProc.running = true
  }

  function refresh() {
    root.modeCache = ({})
    root.modeGeneration++
    readMode()
  }

  // The layout commands act on the focused workspace, so a click on another
  // monitor's bar focuses that monitor first.
  function cycleLayout() {
    if (!root.bar) return
    var command = "omarchy-hyprland-workspace-layout-toggle"
    if (root.monitor && !root.monitor.focused) {
      command = "hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ monitor = \"" + root.monitorName + "\" })") + " >/dev/null && " + command
    }
    root.bar.run(command)
  }

  Component.onCompleted: refresh()
  onMonitorChanged: root.showActiveMode()

  Connections {
    target: root.monitor
    function onActiveWorkspaceChanged() { root.showActiveMode() }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "configreloaded") root.refresh()
      // Quickshell credits every workspace switch to the focused monitor, as
      // the event doesn't say which one switched, and misses the workspace a
      // monitor falls back to when its own is moved away. Moving workspaces
      // between monitors switches the others, so ask Hyprland for the truth.
      // A workspace that changes number is only learned by asking too. Every
      // bar shares what Hyprland answers, so one asks after a plain switch.
      var switched = name === "workspacev2" && root.monitor !== null && root.monitor.focused
      if (switched || name === "moveworkspacev2" || name === "changeworkspaceid") {
        Hyprland.refreshMonitors()
        Hyprland.refreshWorkspaces()
      }
    }
  }

  Process {
    id: modeProc
    stdout: StdioCollector {
      onStreamFinished: {
        var mode = text.trim()
        // A read that started before a refresh may predate the change.
        if (!mode || root.modeProcGeneration !== root.modeGeneration) return
        root.modeCache[root.modeProcWorkspace] = mode
        if (root.modeProcWorkspace === root.activeWorkspaceId()) root.activeMode = mode
      }
    }
    onExited: {
      if (!root.modeStale) return
      root.modeStale = false
      // Deferred: the process still reports running while it signals exit.
      Qt.callLater(root.showActiveMode)
    }
  }

  // Super + L and the default layout change the mode without a focus change,
  // so they ask every bar to read it again.
  ShellIpc {
    target: "omarchy.workspaces"

    function refresh(): void { root.broadcast("refresh") }
  }

  readonly property real trailingGap: root.vertical ? 0 : Style.spaceReal(1.5)

  // ---- color: each workspace takes its own shade of the bar's warm tone
  // family (see the bar's workspaceTint), sweeping across the row.
  // Set by the rice bar (kashyap-devansh.pillbar) when it places this widget.
  property var riceTintFn: null
  property bool riceSolid: false
  // Dots mode: hollow ring = empty, dot = occupied, accent line = active.
  property bool riceDots: false
  property color riceAccent: Commons.Color.accent
  property color riceInk: "#11111b"

  function tintAt(index, count) {
    if (typeof root.riceTintFn === "function") return root.riceTintFn(index, count)
    if (root.bar && typeof root.bar.workspaceTint === "function") return root.bar.workspaceTint(index, count)
    return root.bar ? root.bar.barForeground : Commons.Color.foreground
  }

  readonly property int shownIndex: {
    var ids = root.workspaceIds()
    var active = root.monitor && root.monitor.activeWorkspace ? root.monitor.activeWorkspace.id : -1
    return ids.indexOf(active)
  }

  // Spring like the bar's IslandSpring: `response` is the period in seconds,
  // `damping` the fraction of critical damping; keeps velocity on retarget.
  component Spring: QtObject {
    id: spring
    property real target: 0
    property real value: 0
    property real velocity: 0
    property real response: 0.4
    property real damping: 0.85
    property bool ready: false
    function snap() { driver.running = false; velocity = 0; value = target }
    function step(dt) {
      dt = Math.min(Math.max(dt, 0), 0.05)
      var k = Math.pow(2 * Math.PI / response, 2)
      var c = 4 * Math.PI * damping / response
      var n = Math.max(1, Math.ceil(dt / 0.002))
      var h = dt / n
      var x = value, v = velocity
      for (var i = 0; i < n; i++) { v += (-k * (x - target) - c * v) * h; x += v * h }
      velocity = v; value = x
      if (Math.abs(x - target) < 0.1 && Math.abs(v) < 1) snap()
    }
    onTargetChanged: {
      if (!ready || Style.reduceMotion) { value = target; velocity = 0; return }
      driver.running = true
    }
    Component.onCompleted: { value = target; ready = true }
    property FrameAnimation driver: FrameAnimation { onTriggered: spring.step(frameTime) }
  }

  // ---- liquid focus indicator -------------------------------------------
  // One capsule for the whole row. Its two edges are separate springs: the
  // edge heading toward the new workspace leaves first and fast, the far
  // edge follows a beat behind, so the capsule stretches into a droplet as
  // it travels, thins a little while stretched, and contracts as it lands.
  // Its color morphs into the shade of the workspace it lands on.
  Spring { id: edgeStart; response: 0.42; damping: 0.9 }
  Spring { id: edgeEnd; response: 0.42; damping: 0.9 }
  Spring { id: crossPos; response: 0.3; damping: 1 }
  property bool indicatorPlaced: false

  function placeIndicator() {
    var item = root.shownIndex >= 0 ? wsRepeater.itemAt(root.shownIndex) : null
    if (!item || item.width <= 0) return
    var inset = Style.space(1)
    var start = (root.vertical ? item.y : item.x) + inset
    var end = (root.vertical ? item.y + item.height : item.x + item.width) - inset
    var forward = start > edgeStart.target
    edgeEnd.response = forward ? 0.24 : 0.46
    edgeEnd.damping = forward ? 0.76 : 0.94
    edgeStart.response = forward ? 0.46 : 0.24
    edgeStart.damping = forward ? 0.94 : 0.76
    edgeStart.target = start
    edgeEnd.target = end
    crossPos.target = (root.vertical ? item.x + item.width / 2 : item.y + item.height / 2)
    if (!root.indicatorPlaced) {
      edgeStart.snap(); edgeEnd.snap(); crossPos.snap()
      root.indicatorPlaced = true
    }
  }

  onShownIndexChanged: Qt.callLater(placeIndicator)
  Connections {
    target: grid
    function onWidthChanged() { Qt.callLater(root.placeIndicator) }
    function onHeightChanged() { Qt.callLater(root.placeIndicator) }
  }

  Rectangle {
    id: indicator
    readonly property var cellItem: wsRepeater.count > 0 ? wsRepeater.itemAt(Math.max(0, root.shownIndex)) : null
    readonly property real cell: cellItem ? (root.vertical ? cellItem.height : cellItem.width) - 2 * Style.space(1) : 18
    // Across the bar it stays a capsule inside the island pill, whatever
    // height the bar window has.
    readonly property real thick: root.riceDots ? Style.spaceReal(21) : Math.min((cellItem ? (root.vertical ? cellItem.width : cellItem.height) : root.barSize) - 2 * Style.space(1), Style.space(21))
    readonly property real along: Math.max(0, edgeEnd.value - edgeStart.value)
    readonly property real stretch: cell > 0 ? Util.clamp(along / cell - 1, 0, 1) : 0
    readonly property real pinch: thick * 0.16 * stretch
    // Neutral glass, like the island's own hairline.
    property color tint: root.bar ? root.bar.barForeground : Commons.Color.foreground
    Behavior on tint { ColorAnimation { duration: Style.duration(300); easing.type: Easing.OutCubic } }

    visible: root.shownIndex >= 0 && root.indicatorPlaced
    x: root.vertical ? crossPos.value - (thick - pinch) / 2 : edgeStart.value
    y: root.vertical ? edgeStart.value : crossPos.value - (thick - pinch) / 2
    width: root.vertical ? thick - pinch : along
    height: root.vertical ? along : thick - pinch
    radius: root.riceDots ? Style.spaceReal(6.5) : Math.min(width, height) / 2
    // Rice: mauve → blue glass, from the theme's window-border gradient
    // (follows theme changes; falls back to the neutral tint).
    readonly property var riceGradient: Border.resolvedGradient(Border.value("hyprland", "active-border"), tint, 1)
    // Solid capsule with dark glyph on the extreme rice bar (kashyap-devansh.pillbar).
    readonly property bool solid: root.riceSolid
    readonly property color riceA: root.riceDots ? root.riceAccent : (riceGradient.colors.length > 0 ? riceGradient.colors[0] : tint)
    readonly property color riceB: root.riceDots ? root.riceAccent : (riceGradient.colors.length > 1 ? riceGradient.colors[riceGradient.colors.length - 1] : tint)
    gradient: Gradient {
      orientation: root.vertical ? Gradient.Vertical : Gradient.Horizontal
      GradientStop { position: 0; color: Util.alpha(indicator.riceA, root.riceDots ? 0.30 : (indicator.solid ? 1 : 0.34 + 0.08 * indicator.stretch)) }
      GradientStop { position: 1; color: Util.alpha(indicator.riceB, root.riceDots ? 0.18 : (indicator.solid ? 1 : 0.34 + 0.08 * indicator.stretch)) }
    }
    border.width: 1
    border.color: Util.alpha(riceA, root.riceDots ? 0.55 : 0.6)
  }

  implicitWidth: grid.implicitWidth + trailingGap
  implicitHeight: grid.implicitHeight

  GridLayout {
    id: grid
    anchors.fill: parent
    anchors.rightMargin: root.trailingGap
    columns: root.vertical ? 1 : root.workspaceIds().length
    columnSpacing: root.vertical ? 0 : Style.space(1)
    rowSpacing: root.vertical ? Style.space(2) : 0

    Repeater {
      id: wsRepeater
      model: root.workspaceIds()
      onItemAdded: Qt.callLater(root.placeIndicator)

      WidgetButton {
        id: wsButton
        required property int modelData

        readonly property var workspace: root.workspaceById(modelData)
        readonly property bool occupied: workspace !== null && workspace.toplevels.values.length > 0
        readonly property bool shown: root.monitor !== null && root.monitor.activeWorkspace !== null && root.monitor.activeWorkspace.id === modelData
        readonly property int slot: root.slotOf(modelData)
        readonly property bool firstGuest: root.blockOf(modelData) !== root.block && index > 0 && root.blockOf(root.workspaceIds()[index - 1]) === root.block
        required property int index

        // A gap sets visiting workspaces apart from the monitor's own.
        Layout.leftMargin: firstGuest && !root.vertical ? Style.space(6) : 0
        Layout.topMargin: firstGuest && root.vertical ? Style.space(6) : 0

        bar: root.bar
        text: root.riceDots ? (shown ? (slot === root.slots ? "0" : String(slot)) : "") : (shown ? root.modeGlyph(root.activeMode) : (slot === root.slots ? "0" : String(slot)))
        opacity: shown ? 1 : (occupied ? 0.9 : (tooltipHovered ? 0.8 : 0.45))
        Behavior on opacity { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
        foreground: shown && root.riceDots ? Qt.lighter(root.riceAccent, 1.12) : shown && root.riceSolid ? root.riceInk : root.tintAt(index, wsRepeater.count)
        // The active one settles up to full size as the capsule arrives
        // under it; the rest sit a touch smaller.
        scale: shown ? 1 : 0.88
        Behavior on scale { NumberAnimation { duration: Style.duration(shown ? 420 : 220); easing.type: Easing.OutBack; easing.overshoot: shown ? 1.7 : 0 } }
        horizontalMargin: 6
        verticalPadding: 6
        fixedWidth: root.vertical ? root.barSize : (root.riceDots ? (shown ? Style.space(24) : Style.space(15)) : Style.space(20))
        Behavior on fixedWidth { enabled: root.riceDots; NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }

        Rectangle {
          visible: root.riceDots && !wsButton.shown
          anchors.centerIn: parent
          readonly property real d: wsButton.occupied ? Style.spaceReal(6) : Style.spaceReal(6.5)
          width: d; height: d; radius: d / 2
          color: wsButton.occupied ? wsButton.foreground : "transparent"
          border.width: wsButton.occupied ? 0 : 1.5
          border.color: wsButton.foreground
        }
        fixedHeight: root.barSize
        keepSpace: root.riceDots
        onPressed: function() {
          if (shown) root.cycleLayout()
          else root.focusWorkspace(modelData)
        }
        onWheelMoved: function(delta) { root.scrollWorkspaces(delta) }
      }
    }
  }
}
