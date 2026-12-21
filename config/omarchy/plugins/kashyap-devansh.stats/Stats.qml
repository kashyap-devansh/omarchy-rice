import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// CPU %, RAM % and CPU temperature, read straight from /proc and /sys every
// two seconds (no processes after start-up). Icon colors come from the bar's
// rice palette when the bar offers one (kashyap-devansh.pillbar).
BarWidget {
  id: root
  moduleName: "kashyap-devansh.stats"

  property real cpu: 0
  property real ram: 0
  property real temp: 0
  property var lastCpu: null
  property string tempPath: ""

  // Set by the rice bar (kashyap-devansh.pillbar) when it places this widget.
  property var ricePalette: ({})
  property real riceTintStrength: 0.9
  function tint(key, fallback) {
    return ricePalette && ricePalette[key] ? ricePalette[key] : fallback
  }
  // Palette color softened toward the text color.
  function soft(key) {
    var c = key.charAt(0) === "#" ? key : tint(key, "")
    if (!c) return Util.alpha(textColor, 0.55)
    var q = Qt.color(String(c))
    return Qt.tint(textColor, Qt.rgba(q.r, q.g, q.b, riceTintStrength))
  }
  readonly property color textColor: bar ? bar.barForeground : Commons.Color.foreground

  implicitWidth: row.implicitWidth + Style.space(4)
  implicitHeight: barSize
  visible: !vertical

  function readCpu(text) {
    var f = String(text).split("\n")[0].trim().split(/\s+/).slice(1).map(Number)
    if (f.length < 5) return
    var idle = f[3] + (f[4] || 0)
    var total = 0
    for (var i = 0; i < f.length; i++) total += f[i]
    if (lastCpu) {
      var dt = total - lastCpu.total, di = idle - lastCpu.idle
      if (dt > 0) cpu = Math.max(0, Math.min(100, 100 * (1 - di / dt)))
    }
    lastCpu = { total: total, idle: idle }
  }

  function readMem(text) {
    var t = String(text), total = 0, avail = 0
    var m = t.match(/MemTotal:\s+(\d+)/); if (m) total = Number(m[1])
    m = t.match(/MemAvailable:\s+(\d+)/); if (m) avail = Number(m[1])
    if (total > 0) ram = 100 * (1 - avail / total)
  }

  FileView { id: statFile; path: "/proc/stat"; blockLoading: true; printErrors: false }
  FileView { id: memFile; path: "/proc/meminfo"; blockLoading: true; printErrors: false }
  FileView { id: tempFile; path: root.tempPath; blockLoading: true; printErrors: false }

  // One-time discovery of the coretemp sensor (hwmon numbering moves between boots).
  Process {
    running: true
    command: ["sh", "-c", "for h in /sys/class/hwmon/hwmon*; do [ \"$(cat $h/name 2>/dev/null)\" = coretemp ] && echo $h/temp1_input && exit; done; for z in /sys/class/thermal/thermal_zone*; do [ \"$(cat $z/type)\" = x86_pkg_temp ] && echo $z/temp && exit; done"]
    stdout: StdioCollector { onStreamFinished: root.tempPath = String(text).trim() }
  }

  function refresh() {
    statFile.reload(); readCpu(statFile.text())
    memFile.reload(); readMem(memFile.text())
    if (tempPath !== "") {
      tempFile.reload()
      var v = Number(String(tempFile.text()).trim())
      if (v > 0) temp = v / 1000
    }
  }

  Timer {
    interval: 2000; running: true; repeat: true; triggeredOnStart: true
    onTriggered: root.refresh()
  }

  component Stat: Row {
    property string icon: ""
    property string value: ""
    property color iconColor: root.textColor
    spacing: Style.space(3)
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    Text {
      textFormat: Text.PlainText
      text: parent.icon
      color: parent.iconColor
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Style.font.body + 1
      anchors.verticalCenter: parent.verticalCenter
    }
    Text {
      textFormat: Text.PlainText
      text: parent.value
      color: root.textColor
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Style.font.body
      font.weight: Font.DemiBold
      anchors.verticalCenter: parent.verticalCenter
    }
  }

  Row {
    id: row
    anchors.centerIn: parent
    height: parent.height
    spacing: Style.space(9)
    Stat { icon: ""; value: Math.round(root.cpu) + "%"; iconColor: root.soft("blue") }
    Stat { icon: ""; value: Math.round(root.ram) + "%"; iconColor: root.soft("green") }
    Stat {
      icon: ""
      value: Math.round(root.temp) + "°"
      iconColor: root.temp >= 80 ? root.tint("red", Commons.Color.urgent) : root.soft("yellow")
      visible: root.tempPath !== ""
    }
  }
}
