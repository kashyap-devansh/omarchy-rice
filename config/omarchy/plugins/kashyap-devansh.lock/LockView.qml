import QtQuick
import QtQuick.Effects
import QtQuick.Window
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  // ================================================================
  // PUBLIC API — unchanged from the original component, so anything
  // that instantiates LockView (the lock daemon, a Loader, etc.)
  // keeps working without changes.
  // ================================================================
  property string backgroundPath: ""
  property int backgroundVersion: 0
  property bool fingerprintConfigured: false
  property bool authenticatingPassword: false
  property string failureMessage: ""
  property int failedAttempts: 0
  property bool inputEnabled: true
  // Password accepted: the card clears away before the session unlocks.
  property bool unlocking: false
  property bool loadBackground: true
  property string passwordText: ""
  property bool syncingPasswordText: false
  property Item wallpaperItem: null

  // New, optional identity properties (mirrors hyprlock's $USER / avatar
  // image; hostName actually holds the OS pretty name shown under the
  // username). Left blank by default so this component stays a pure
  // view — whatever loads LockView can bind these to real system values,
  // the same way it already supplies backgroundPath.
  property string avatarPath: ""
  property string userName: ""
  property string hostName: ""

  readonly property bool keyboardActive: Window.active

  // -1 = typing in the password field; 0-3 = a sidebar button is selected.
  property int sidebarIndex: -1
  // Dots stay on screen after Enter clears the real text, for the checking
  // wave and the failure shake.
  property int heldDotCount: 0
  readonly property int dotCount: Math.max(passwordInput.text.length, heldDotCount)

  readonly property string placeholderText: "password"
  // Neutral like the rest of the glass UI; only the error state uses theme colour.
  readonly property color fieldTextColor: Qt.rgba(0.96, 0.96, 0.96, 0.97)
  readonly property color fieldPlaceholderColor: Qt.rgba(0.85, 0.85, 0.85, 0.8)
  readonly property int fieldHeight: 64
  readonly property int outlineThickness: 3
  readonly property int fieldFontSize: Math.round(Style.font.heading * 1.125)
  readonly property int passwordDotFontSize: Math.round(Style.font.heading * 1.33)
  readonly property int passwordDotLetterSpacing: Math.round(Style.font.heading * 0.19)
  readonly property real fingerprintReserve: fingerprintConfigured ? Math.round(fingerprintIcon.implicitWidth + 12) : 0
  readonly property real passwordDotScale: dotMetrics.advanceWidth > 0
    ? Math.min(1, (passwordInput.width - 4) / dotMetrics.advanceWidth)
    : 1
  readonly property bool showPasswordCursor: inputEnabled && !authenticatingPassword && failureMessage.length === 0
  readonly property bool errorState: failureMessage.length > 0
  readonly property var inputBorderSpec: errorState
    ? Border.surfaceSpec("lock", "border-error", Commons.Color.lock.borderError, root.outlineThickness, "border-alpha")
    : Border.none()

  // Layout constants lifted straight from hyprlock.conf so the two stay
  // in sync visually: sidebar 72x340 @ x=24, card 480x560 starting at
  // x=125 (a 29px gap after the sidebar).
  readonly property int sidebarWidth: 72
  readonly property int sidebarHeight: 340
  readonly property int sidebarMargin: 24
  readonly property int cardWidth: 480
  readonly property int cardHeight: 480
  readonly property int cardGap: 29
  readonly property int cardPadding: 40

  // ---- rice tokens
  // Accent pulled from the lock wallpaper itself (like matugen/wallust rices).
  property color wallAccent: Commons.Color.accent
  readonly property color riceAccent: wallAccent
  readonly property color riceHour: wallAccent
  readonly property color riceMinute: Qt.rgba(0.95, 0.94, 0.95, 0.97)
  readonly property string riceClockFont: "Alfa Slab One"
  readonly property string riceMono: "JetBrainsMono Nerd Font"
  readonly property int clockSize: Math.round(root.height * 0.19)

  Process {
    id: accentProbe
    command: ["magick", root.backgroundPath, "-resize", "120x120", "-colors", "12", "-format", "%c", "histogram:info:-"]
    stdout: StdioCollector { onStreamFinished: root.pickAccent(text) }
  }
  function probeAccent() {
    if (!root.backgroundPath) return
    accentProbe.running = false
    accentProbe.running = true
  }
  onBackgroundPathChanged: probeAccent()
  Timer { interval: 60; running: true; onTriggered: root.probeAccent() }
  // The most colourful sizeable swatch, lifted to a readable lightness.
  function pickAccent(out) {
    var best = null, bestScore = 0
    var lines = String(out).split("\n")
    for (var i = 0; i < lines.length; i++) {
      var m = lines[i].match(/(\d+):\s*\(([\d.]+),([\d.]+),([\d.]+)/)
      if (!m) continue
      var c = Qt.rgba(Number(m[2]) / 255, Number(m[3]) / 255, Number(m[4]) / 255, 1)
      if (c.hslLightness < 0.1 || c.hslLightness > 0.88 || c.hslSaturation < 0.25) continue
      var score = c.hslSaturation * Math.sqrt(Number(m[1]))
      if (score > bestScore) { bestScore = score; best = c }
    }
    if (best) root.wallAccent = Qt.hsla(best.hslHue, best.hslSaturation, Math.max(0.42, best.hslLightness), 1)
  }

  // Mini music bars: a small cava runs only while something is playing.
  readonly property int musicBarCount: 48
  readonly property bool musicPlaying: root.player !== null && root.player.isPlaying && root.loadBackground
  property var musicLevels: []
  Process {
    id: miniCava
    running: root.musicPlaying
    command: ["cava", "-p", Quickshell.env("HOME") + "/.config/omarchy/plugins/kashyap-devansh.lock/cava-mini.conf"]
    stdout: SplitParser {
      onRead: function(line) {
        var parts = String(line).split(";")
        var out = new Array(root.musicBarCount)
        for (var i = 0; i < root.musicBarCount; i++) {
          var v = Number(parts[i]) / 1000
          out[i] = v > 0 ? v : 0
        }
        root.musicLevels = out
      }
    }
    onRunningChanged: if (!running) root.musicLevels = []
  }

  // One entry per shown dot, so only the new one is built (and animated).
  ListModel { id: dotModel }
  signal dotAdded(int index)
  onDotCountChanged: syncDots()
  function syncDots() {
    while (dotModel.count < root.dotCount) { dotModel.append({}); root.dotAdded(dotModel.count - 1) }
    while (dotModel.count > root.dotCount) dotModel.remove(dotModel.count - 1)
  }

  // Big slab digits with a hard drop shadow.
  component ClockDigits: Item {
    id: cd
    property string text: ""
    property color color: "white"
    implicitWidth: digits.implicitWidth
    implicitHeight: digits.implicitHeight
    Text {
      x: 0; y: Math.round(root.clockSize * 0.035)
      text: cd.text
      color: Qt.rgba(0, 0, 0, 0.5)
      font: digits.font
    }
    Text {
      id: digits
      text: cd.text
      color: cd.color
      font.family: root.riceClockFont
      font.pixelSize: root.clockSize
    }
  }
  readonly property color riceText: Qt.rgba(0.95, 0.95, 0.98, 0.98)
  readonly property color riceSub: Qt.rgba(0.70, 0.72, 0.82, 0.92)
  readonly property color riceDim: Qt.rgba(0.62, 0.64, 0.74, 0.7)
  readonly property string riceSans: "Adwaita Sans"
  readonly property string riceIcons: "JetBrainsMono Nerd Font"

  function greeting() {
    var h = clock.now.getHours()
    if (h < 5) return "Good night"
    if (h < 12) return "Good morning"
    if (h < 17) return "Good afternoon"
    if (h < 22) return "Good evening"
    return "Good night"
  }

  // Battery and uptime, read straight from the kernel.
  property int batteryLevel: -1
  property bool batteryCharging: false
  property string uptimeText: ""
  FileView { id: batCap; path: "/sys/class/power_supply/BAT1/capacity"; printErrors: false; blockLoading: true }
  FileView { id: batStat; path: "/sys/class/power_supply/BAT1/status"; printErrors: false; blockLoading: true }
  FileView { id: upFile; path: "/proc/uptime"; printErrors: false; blockLoading: true }
  function refreshInfo() {
    batCap.reload(); batStat.reload(); upFile.reload()
    var c = parseInt(String(batCap.text()).trim())
    root.batteryLevel = isNaN(c) ? -1 : c
    var st = String(batStat.text())
    root.batteryCharging = /charging|full/i.test(st) && !/discharging/i.test(st)
    var secs = Math.floor(parseFloat(String(upFile.text()).split(" ")[0]) || 0)
    var d = Math.floor(secs / 86400), h = Math.floor(secs % 86400 / 3600), m = Math.floor(secs % 3600 / 60)
    root.uptimeText = (d > 0 ? d + "d " : "") + (h > 0 ? h + "h " : "") + m + "m"
  }
  function batteryGlyph() {
    if (root.batteryCharging) return "\uf0e7"
    var l = root.batteryLevel
    return l >= 85 ? "\uf240" : l >= 60 ? "\uf241" : l >= 35 ? "\uf242" : l >= 12 ? "\uf243" : "\uf244"
  }
  Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refreshInfo() }

  // Now playing: the playing MPRIS player, else the first one.
  readonly property var player: {
    var list = Mpris.players.values
    for (var i = 0; i < list.length; i++) if (list[i].isPlaying) return list[i]
    return list.length > 0 ? list[0] : null
  }

  signal submitPassword(string password)
  signal passwordTextEdited(string password)
  signal clearFailureRequested()
  signal wakeRequested()

  // Sidebar actions — the four hyprlock glyphs are decorative in the
  // original config; wiring them up is a small, free upgrade.
  signal powerRequested()
  signal restartRequested()
  signal suspendRequested()
  signal logoutRequested()

  function fileUrl(path) {
    if (!path) return ""
    var encoded = String(path).split("/").map(encodeURIComponent).join("/")
    return "file://" + encoded + "?v=" + backgroundVersion
  }

  function forcePasswordFocus() {
    sidebarIndex = -1
    passwordInput.forceActiveFocus()
  }

  function selectSidebar(index) {
    sidebarIndex = index
    sidebarKeys.forceActiveFocus()
  }

  function activateSidebar() {
    if (sidebarIndex === 0) restartRequested()
    else if (sidebarIndex === 1) suspendRequested()
    else if (sidebarIndex === 2) logoutRequested()
    else if (sidebarIndex === 3) powerRequested()
  }

  // Whatever the keyboard was doing, it must land somewhere useful. Focus can
  // be lost without any event worth hooking (surface re-created on wake, Qt
  // moving focus), so this is re-asserted rather than handled case by case.
  function ensureKeyboardFocus() {
    if (!inputEnabled) return
    if (sidebarIndex >= 0 && !sidebarKeys.activeFocus) sidebarKeys.forceActiveFocus()
    else if (sidebarIndex < 0 && !passwordInput.activeFocus) passwordInput.forceActiveFocus()
  }

  function clearPassword() {
    passwordTextEdited("")
  }

  function syncPasswordText() {
    if (passwordInput.text === passwordText) return
    syncingPasswordText = true
    passwordInput.text = passwordText
    syncingPasswordText = false
  }

  onPasswordTextChanged: syncPasswordText()
  onInputEnabledChanged: {
    if (inputEnabled) Qt.callLater(forcePasswordFocus)
  }
  onKeyboardActiveChanged: if (keyboardActive) Qt.callLater(ensureKeyboardFocus)
  // The service ends "checking" just before it sets the failure or starts the
  // unlock, so wait a tick to learn which one this was.
  onAuthenticatingPasswordChanged: {
    if (!authenticatingPassword) Qt.callLater(function() {
      if (!root.unlocking && root.failureMessage.length === 0) root.heldDotCount = 0
    })
  }
  onFailureMessageChanged: if (failureMessage.length > 0 && heldDotCount > 0) shakeAnimation.restart()
  onUnlockingChanged: {
    if (!unlocking) {
      heldDotCount = 0
      sidebarIndex = -1
    }
  }
  Component.onCompleted: {
    syncPasswordText()
    if (inputEnabled) Qt.callLater(forcePasswordFocus)
  }

  Timer {
    interval: 300
    repeat: true
    running: root.inputEnabled
    onTriggered: root.ensureKeyboardFocus()
  }

  TextMetrics {
    id: dotMetrics
    font.family: Style.font.family
    font.pixelSize: root.passwordDotFontSize
    font.letterSpacing: root.passwordDotLetterSpacing
    text: "●".repeat(passwordInput.text.length)
  }

  // Live clock — hyprlock shells out to `date`; here a 1s timer does the
  // same job without a process spawn.
  QtObject {
    id: clock
    property var now: new Date()
  }
  Timer {
    interval: 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: clock.now = new Date()
  }

  // ================================================================
  // A real frosted-glass panel: it samples the wallpaper beneath its
  // own bounds and blurs *that*, then masks it to rounded corners —
  // matching hyprlock's per-shape blur_passes/blur_size behaviour
  // instead of faking translucency with a flat tint alone.
  // ================================================================
  component GlassPanel: Item {
    id: glass
    property alias radius: mask.radius
    property real tintOpacity: 0.12
    property real borderOpacity: 0.24
    property real blurAmount: 1.0
    property real blurMaxPx: 96
    property color tintColor: Qt.rgba(1, 1, 1, tintOpacity)
    default property alias content: contentHost.data
    readonly property rect area: {
      glass.x; glass.y; glass.width; glass.height; root.width; root.height
      var p = root.wallpaperItem ? glass.mapToItem(root.wallpaperItem, 0, 0) : Qt.point(glass.x, glass.y)
      return Qt.rect(p.x, p.y, glass.width, glass.height)
    }

    ShaderEffectSource {
      id: backdrop
      sourceItem: root.wallpaperItem
      sourceRect: glass.area
      live: root.loadBackground
      hideSource: false
      visible: false
    }

    MultiEffect {
      anchors.fill: parent
      source: backdrop
      autoPaddingEnabled: false
      blurEnabled: root.loadBackground
      blur: glass.blurAmount
      blurMax: glass.blurMaxPx
      brightness: 0.03
      maskEnabled: true
      maskSource: mask
    }

    Rectangle {
      id: mask
      anchors.fill: parent
      radius: 24
      color: "white"
      visible: false
    }

    Rectangle {
      anchors.fill: parent
      radius: mask.radius
      color: glass.tintColor
      border.width: 1
      border.color: Qt.rgba(1, 1, 1, glass.borderOpacity)
    }

    Item {
      id: contentHost
      anchors.fill: parent
    }
  }

  // Circular-masked image, used for the avatar.
  component RoundImage: Item {
    id: rimg
    property alias source: img.source
    property color ringColor: Qt.rgba(1, 1, 1, 0.25)

    Image {
      id: img
      anchors.fill: parent
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      cache: false
      visible: false
      layer.enabled: true
      sourceSize.width: width
      sourceSize.height: height
    }
    Rectangle {
      id: circleMask
      anchors.fill: parent
      radius: width / 2
      color: "white"
      visible: false
      layer.enabled: true
    }
    MultiEffect {
      anchors.fill: parent
      source: img
      maskEnabled: true
      maskSource: circleMask
    }
    Rectangle {
      anchors.fill: parent
      radius: width / 2
      color: "transparent"
      border.width: 2
      border.color: rimg.ringColor
    }
  }

  // Sidebar icon button: glyph + hover-pill + press feedback + a signal.
  component SidebarIcon: Item {
    id: iconBtn
    property string glyph: ""
    property bool hovered: false
    property bool selected: false
    signal activated()

    implicitWidth: 44
    implicitHeight: 44

    Rectangle {
      anchors.fill: parent
      radius: 12
      color: iconBtn.selected ? Qt.rgba(root.riceAccent.r, root.riceAccent.g, root.riceAccent.b, 0.28) : Qt.rgba(0, 0, 0, iconBtn.hovered ? 0.5 : 0.32)
      border.width: iconBtn.selected ? 2 : 0
      border.color: root.riceAccent
      scale: iconBtn.selected ? 1.08 : 1
      Behavior on color { ColorAnimation { duration: 120 } }
      Behavior on border.color { ColorAnimation { duration: 120 } }
      Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack; easing.overshoot: 2 } }
    }

    Text {
      anchors.centerIn: parent
      text: iconBtn.glyph
      color: Qt.rgba(0.92, 0.92, 0.92, iconBtn.hovered || iconBtn.selected ? 1.0 : 0.82)
      font.pixelSize: 19
      font.family: Style.font.family
      scale: mouseArea.pressed ? 0.88 : 1.0
      Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }
      Behavior on color { ColorAnimation { duration: 120 } }
    }

    MouseArea {
      id: mouseArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: iconBtn.hovered = true
      onExited: iconBtn.hovered = false
      onClicked: iconBtn.activated()
    }
  }

  // ================================================================
  // SCENE
  // ================================================================
  Rectangle {
    anchors.fill: parent
    color: Commons.Color.background

    Image {
      id: wallpaper
      anchors.fill: parent
      source: root.loadBackground ? root.fileUrl(root.backgroundPath) : ""
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      cache: false
      sourceSize.width: width
      sourceSize.height: height
    }

    // Exposed so GlassPanel instances can sample it for their backdrop blur.
    Component.onCompleted: root.wallpaperItem = wallpaper

    // Rice background: the wallpaper softly blurred and dimmed.
    MultiEffect {
      anchors.fill: wallpaper
      source: wallpaper
      visible: root.loadBackground
      blurEnabled: true
      blur: 0.3
      blurMax: 40
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      onClicked: { root.wakeRequested(); root.forcePasswordFocus() }
      onPositionChanged: root.wakeRequested()
    }

    // ------------------------------------------------------------
    // SIDEBAR
    // ------------------------------------------------------------
    Item {
      id: sidebarPanel
      z: 2
      width: powerRow.implicitWidth
      height: powerRow.implicitHeight
      anchors.left: parent.left
      anchors.leftMargin: 32
      anchors.bottom: parent.bottom
      anchors.bottomMargin: 32
      opacity: root.unlocking ? 0 : 1

      Behavior on opacity { SequentialAnimation { PauseAnimation { duration: 220 } NumberAnimation { duration: 320; easing.type: Easing.InCubic } } }

      // Keyboard home while a sidebar button is selected. Typing anything
      // else goes straight back to the password, keeping that character.
      Item {
        id: sidebarKeys
        Keys.onPressed: function(event) {
          root.wakeRequested()
          event.accepted = true
          if (event.key === Qt.Key_Tab) {
            if (root.sidebarIndex >= 3) root.forcePasswordFocus()
            else root.selectSidebar(root.sidebarIndex + 1)
          } else if (event.key === Qt.Key_Backtab) {
            if (root.sidebarIndex <= 0) root.forcePasswordFocus()
            else root.selectSidebar(root.sidebarIndex - 1)
          } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Right) {
            root.selectSidebar((root.sidebarIndex + 1) % 4)
          } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Left) {
            root.selectSidebar((root.sidebarIndex + 3) % 4)
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            root.activateSidebar()
          } else if (event.key === Qt.Key_Escape || event.key === Qt.Key_Backspace) {
            root.forcePasswordFocus()
          } else if (event.text.length > 0 && event.text.charCodeAt(0) >= 32
                     && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            root.forcePasswordFocus()
            root.passwordTextEdited(root.passwordText + event.text)
          }
        }
      }

      Row {
        id: powerRow
        anchors.centerIn: parent
        spacing: 10

        SidebarIcon { glyph: "󰜉"; selected: root.sidebarIndex === 0; onActivated: root.restartRequested() }
        SidebarIcon { glyph: "󰒲"; selected: root.sidebarIndex === 1; onActivated: root.suspendRequested() }
        SidebarIcon { glyph: "󰍃"; selected: root.sidebarIndex === 2; onActivated: root.logoutRequested() }
        SidebarIcon { glyph: "󰐥"; selected: root.sidebarIndex === 3; onActivated: root.powerRequested() }
      }
    }

    // ------------------------------------------------------------
    // MAIN: no card, everything sits on the wallpaper
    // ------------------------------------------------------------
    Item {
      id: mainCard
      anchors.fill: parent
      opacity: root.unlocking ? 0 : 1
      transform: Translate {
        y: root.unlocking ? -36 : 0
        Behavior on y { SequentialAnimation { PauseAnimation { duration: 170 } NumberAnimation { duration: 230; easing.type: Easing.InCubic } } }
      }
      Behavior on opacity { SequentialAnimation { PauseAnimation { duration: 170 } NumberAnimation { duration: 220; easing.type: Easing.InQuad } } }


      Item {
        id: cardContent
        anchors.fill: parent

        // Clock: hour over minute.
        Column {
          id: headerColumn
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.top: parent.top
          anchors.topMargin: Math.round(parent.height * 0.06)
          spacing: -Math.round(root.clockSize * 0.34)
          ClockDigits {
            id: hourDigits
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.now, "HH")
            color: root.riceHour
          }
          ClockDigits { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDateTime(clock.now, "mm"); color: root.riceMinute }
        }
        Text {
          id: dateText
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.top: headerColumn.bottom
          anchors.topMargin: -Math.round(root.clockSize * 0.08)
          text: Qt.formatDateTime(clock.now, "dd MMM  dddd").toUpperCase()
          color: root.riceMinute
          font.family: root.riceMono
          font.weight: Font.ExtraBold
          font.pixelSize: 17
          font.letterSpacing: 5
          layer.enabled: true
          layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.7; shadowBlur: 0.5; shadowVerticalOffset: 2; shadowHorizontalOffset: 0 }
        }

        // Greeting with avatar, just above the field.
        Row {
          id: identityRow
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: inputGlass.top
          anchors.bottomMargin: 22
          spacing: 12
          RoundImage {
            width: 40
            height: 40
            anchors.verticalCenter: parent.verticalCenter
            ringColor: Qt.rgba(root.riceAccent.r, root.riceAccent.g, root.riceAccent.b, 0.9)
            source: root.avatarPath ? root.fileUrl(root.avatarPath) : ""
          }
          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.greeting() + ", " + (root.userName.length > 0 ? root.userName : "…")
            color: root.riceMinute
            font.family: root.riceMono
            font.weight: Font.ExtraBold
            font.pixelSize: 16
          }
        }

        GlassPanel {
          id: inputGlass
          height: 56
          width: root.unlocking ? height : 320
          Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
          y: Math.round(parent.height * 0.665)
          anchors.horizontalCenter: parent.horizontalCenter
          radius: 28
          tintColor: Qt.rgba(0, 0, 0, root.sidebarIndex < 0 && passwordInput.activeFocus ? 0.42 : 0.34)
          borderOpacity: root.errorState ? 0.0 : 0.1
          transform: Translate { id: shakeOffset }

          Rectangle {
            anchors.fill: parent
            radius: 28
            color: "transparent"
            border.width: 1.5
            border.color: root.riceAccent
            opacity: !root.errorState && root.sidebarIndex < 0 && passwordInput.activeFocus ? 0.75 : 0
            Behavior on opacity { NumberAnimation { duration: 220 } }
          }

          // Success fill: the pill becomes a solid accent circle.
          Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: root.riceAccent
            opacity: root.unlocking ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutQuad } }
          }

          SequentialAnimation {
            id: shakeAnimation
            NumberAnimation { target: shakeOffset; property: "x"; to: -14; duration: 50; easing.type: Easing.OutQuad }
            NumberAnimation { target: shakeOffset; property: "x"; to: 12; duration: 80; easing.type: Easing.InOutQuad }
            NumberAnimation { target: shakeOffset; property: "x"; to: -8; duration: 70; easing.type: Easing.InOutQuad }
            NumberAnimation { target: shakeOffset; property: "x"; to: 5; duration: 60; easing.type: Easing.InOutQuad }
            NumberAnimation { target: shakeOffset; property: "x"; to: 0; duration: 50; easing.type: Easing.OutQuad }
            ScriptAction { script: root.heldDotCount = 0 }
          }

        BorderSurface {
          id: inputField
          anchors.fill: parent
          color: "transparent"
          borderSpec: root.inputBorderSpec
          radius: 28
          clip: true

          TextInput {
            id: passwordInput
            anchors.fill: parent
            anchors.topMargin: inputField.borderTop
            anchors.rightMargin: inputField.borderRight + 18 + root.fingerprintReserve
            anchors.bottomMargin: inputField.borderBottom
            anchors.leftMargin: inputField.borderLeft + 18 + root.fingerprintReserve
            verticalAlignment: TextInput.AlignVCenter
            horizontalAlignment: TextInput.AlignHCenter
            activeFocusOnPress: true
            activeFocusOnTab: false
            clip: true
            // readOnly, not disabled, while checking: disabling drops focus,
            // which left a failed attempt with nowhere for the next key to go.
            enabled: root.inputEnabled
            readOnly: root.authenticatingPassword || root.unlocking
            echoMode: TextInput.Password
            passwordCharacter: "\u25CF"
            passwordMaskDelay: 0
            // The real text stays masked and invisible; the dots row below
            // draws it.
            color: "transparent"
            selectionColor: "transparent"
            selectedTextColor: "transparent"
            font.family: Style.font.family
            font.pixelSize: text.length > 0 ? Math.max(1, Math.floor(root.passwordDotFontSize * root.passwordDotScale)) : root.fieldFontSize
            font.letterSpacing: text.length > 0 ? root.passwordDotLetterSpacing * root.passwordDotScale : 0
            cursorVisible: false
            cursorDelegate: Item {}

            onTextChanged: {
              if (!root.syncingPasswordText) root.passwordTextEdited(text)
              if (text.length > 0) {
                root.wakeRequested()
              }
              if (text.length > 0 && root.failureMessage.length > 0) root.clearFailureRequested()
              if (text.length > 0 && root.heldDotCount > 0 && !root.authenticatingPassword) root.heldDotCount = 0
            }

            onAccepted: {
              if (root.authenticatingPassword || root.unlocking) return
              var submitted = root.passwordText
              root.heldDotCount = submitted.length
              root.passwordTextEdited("")
              if (submitted.length > 0) root.submitPassword(submitted)
            }

            Keys.onPressed: function(event) {
              root.wakeRequested()
              if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                root.selectSidebar(event.key === Qt.Key_Tab ? 0 : 3)
                event.accepted = true
              } else if (event.key === Qt.Key_Escape || (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_U)) {
                root.passwordTextEdited("")
                event.accepted = true
              }
            }
          }

          // One dot per character: each pops in on a key press, the row
          // re-centres smoothly, a wave runs while the password is checked,
          // and failure turns them red for the shake.
          Item {
            anchors.fill: passwordInput
            clip: true
            opacity: root.unlocking ? 0 : 1
            scale: root.unlocking ? 0.6 : 1
            Behavior on opacity { NumberAnimation { duration: 140 } }
            Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.InCubic } }

            Row {
              id: dotRow
              readonly property real dotSize: Math.min(15, parent.width / Math.max(1, root.dotCount * 1.9))
              anchors.verticalCenter: parent.verticalCenter
              x: Math.round((parent.width - width) / 2)
              spacing: dotSize * 0.9
              Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

              move: Transition { NumberAnimation { properties: "x"; duration: 130; easing.type: Easing.OutCubic } }

              Repeater {
                model: dotModel

                Item {
                  id: dot
                  required property int index
                  width: dotRow.dotSize
                  height: width
                  readonly property bool failed: root.errorState && root.heldDotCount > 0
                  transform: Translate { id: dotLift }

                  // A bold rounded diamond: spins in from flat, pops past
                  // full size, and flashes accent before settling.
                  Rectangle {
                    id: gem
                    anchors.centerIn: parent
                    width: parent.width * 0.78
                    height: width
                    radius: width * 0.22
                    rotation: 45
                    color: dot.failed ? Commons.Color.lock.textError : root.fieldTextColor
                    Behavior on color { ColorAnimation { duration: 160 } }
                  }
                  Rectangle {
                    id: flash
                    anchors.centerIn: parent
                    width: gem.width; height: width; radius: gem.radius; rotation: gem.rotation
                    color: root.riceAccent
                    opacity: 0
                  }

                  ParallelAnimation {
                    running: true
                    NumberAnimation { target: gem; property: "scale"; from: 0; to: 1; duration: 340; easing.type: Easing.OutBack; easing.overshoot: 3.2 }
                    NumberAnimation { target: gem; property: "rotation"; from: -135; to: 45; duration: 380; easing.type: Easing.OutCubic }
                    NumberAnimation { target: dotLift; property: "y"; from: 9; to: 0; duration: 300; easing.type: Easing.OutCubic }
                    SequentialAnimation {
                      NumberAnimation { target: flash; property: "opacity"; from: 0.95; to: 0.95; duration: 90 }
                      NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 320; easing.type: Easing.OutQuad }
                    }
                    NumberAnimation { target: flash; property: "scale"; from: 0.4; to: 1.6; duration: 410; easing.type: Easing.OutCubic }
                  }

                  // A new neighbour nudges the ones before it: a small bump
                  // that weakens and arrives later the further away they are.
                  Connections {
                    target: root
                    function onDotAdded(i) {
                      var d = i - dot.index
                      if (d <= 0 || d > 5) return
                      ripple.amp = 0.3 / d
                      ripple.lag = (d - 1) * 40
                      ripple.restart()
                    }
                  }
                  SequentialAnimation {
                    id: ripple
                    property real amp: 0.2
                    property int lag: 0
                    PauseAnimation { duration: ripple.lag }
                    ParallelAnimation {
                      NumberAnimation { target: gem; property: "scale"; to: 1 + ripple.amp; duration: 90; easing.type: Easing.OutQuad }
                      NumberAnimation { target: dotLift; property: "y"; to: -10 * ripple.amp; duration: 90; easing.type: Easing.OutQuad }
                    }
                    ParallelAnimation {
                      NumberAnimation { target: gem; property: "scale"; to: 1; duration: 300; easing.type: Easing.OutBack; easing.overshoot: 2 }
                      NumberAnimation { target: dotLift; property: "y"; to: 0; duration: 300; easing.type: Easing.OutBack; easing.overshoot: 2 }
                    }
                  }

                  // Checking: a wave runs along the row, each gem lighting up.
                  SequentialAnimation {
                    running: root.authenticatingPassword
                    loops: Animation.Infinite
                    alwaysRunToEnd: true
                    PauseAnimation { duration: dot.index * 60 }
                    ParallelAnimation {
                      NumberAnimation { target: dotLift; property: "y"; to: -8; duration: 180; easing.type: Easing.OutCubic }
                      NumberAnimation { target: flash; property: "opacity"; to: 0.9; duration: 180 }
                      NumberAnimation { target: flash; property: "scale"; to: 1; duration: 1 }
                    }
                    ParallelAnimation {
                      NumberAnimation { target: dotLift; property: "y"; to: 0; duration: 240; easing.type: Easing.OutBounce }
                      NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 260 }
                    }
                    PauseAnimation { duration: Math.max(0, (root.dotCount - dot.index) * 60) }
                  }
                }
              }
            }
          }

          // Glowing caret where the next character lands.
          Rectangle {
            id: caret
            readonly property bool show: root.showPasswordCursor && root.dotCount > 0 && !root.unlocking && passwordInput.activeFocus
            width: 3
            height: 22
            radius: 1.5
            color: root.riceAccent
            anchors.verticalCenter: passwordInput.verticalCenter
            x: passwordInput.x + (passwordInput.width + dotRow.width) / 2 + dotRow.spacing
            visible: show
            Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
            SequentialAnimation on opacity {
              running: caret.visible
              loops: Animation.Infinite
              NumberAnimation { to: 0.15; duration: 520; easing.type: Easing.InOutSine }
              NumberAnimation { to: 1; duration: 520; easing.type: Easing.InOutSine }
            }
          }

          // Success: a ring bursts out from the field.
          Rectangle {
            id: burst
            anchors.centerIn: passwordInput
            width: 30; height: 30; radius: 15
            color: "transparent"
            border.width: 2
            border.color: root.riceAccent
            opacity: 0
            ParallelAnimation {
              running: root.unlocking
              NumberAnimation { target: burst; property: "scale"; from: 0.6; to: 3.4; duration: 560; easing.type: Easing.OutCubic }
              NumberAnimation { target: burst; property: "opacity"; from: 0.9; to: 0; duration: 560; easing.type: Easing.OutQuad }
            }
          }

          // Success tick, drawn where the dots just were.
          Text {
            anchors.centerIn: passwordInput
            text: "󰄬"
            color: "white"
            font.family: Style.font.family
            font.pixelSize: 26
            opacity: root.unlocking ? 1 : 0
            scale: root.unlocking ? 1 : 0.2
            Behavior on opacity { SequentialAnimation { PauseAnimation { duration: 90 } NumberAnimation { duration: 110 } } }
            Behavior on scale { SequentialAnimation { PauseAnimation { duration: 90 } NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 2.6 } } }
          }

          Text {
            anchors.fill: passwordInput
            text: root.failureMessage.length > 0 ? root.failureMessage : root.placeholderText
            visible: root.dotCount === 0 && !root.authenticatingPassword && !root.unlocking
            color: root.failureMessage.length > 0 ? Commons.Color.lock.textError : root.fieldPlaceholderColor
            font.family: root.riceMono
            font.pixelSize: 15
            font.italic: root.failureMessage.length > 0
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
          }

          Text {
            id: fingerprintIcon
            objectName: "fingerprintIndicator"
            anchors.right: parent.right
            anchors.rightMargin: inputField.borderRight + 18
            anchors.verticalCenter: parent.verticalCenter
            visible: root.fingerprintConfigured
            text: "󰈷"
            color: root.fieldPlaceholderColor
            font.family: Style.font.family
            font.pixelSize: Math.round(root.fieldFontSize * 1.1)
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
          }
        }
        }

        Text {
          id: footerText
          anchors.top: inputGlass.bottom
          anchors.topMargin: 16
          anchors.horizontalCenter: parent.horizontalCenter
          text: "enter to unlock \u00b7 tab for power"
          color: Qt.rgba(1, 1, 1, 0.42)
          font.family: root.riceMono
          font.pixelSize: 11
        }

        // Battery and uptime, bottom-right.
        Row {
          id: chips
          anchors.right: parent.right
          anchors.rightMargin: 32
          anchors.bottom: parent.bottom
          anchors.bottomMargin: 32
          spacing: 10
          Repeater {
            model: [
              { glyph: root.batteryGlyph(), label: root.batteryLevel >= 0 ? root.batteryLevel + "%" : "", tint: root.batteryLevel >= 0 && root.batteryLevel < 15 && !root.batteryCharging ? Commons.Color.lock.textError : root.riceAccent },
              { glyph: "\uf017", label: root.uptimeText, tint: root.riceAccent }
            ]
            Rectangle {
              id: chip
              required property var modelData
              visible: modelData.label.length > 0
              height: 44
              width: chipRow.implicitWidth + 30
              radius: 12
              color: Qt.rgba(0, 0, 0, 0.32)
              Row {
                id: chipRow
                anchors.centerIn: parent
                spacing: 9
                Text { text: chip.modelData.glyph; color: chip.modelData.tint; font.family: root.riceMono; font.pixelSize: 15; anchors.verticalCenter: parent.verticalCenter }
                Text { text: chip.modelData.label; color: root.riceMinute; font.family: root.riceMono; font.weight: Font.ExtraBold; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
              }
            }
          }
        }

        // Music bars: a slim strip above the player, only while music plays.
        Item {
          id: musicBars
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: nowPlaying.top
          anchors.bottomMargin: 26
          width: barRow.implicitWidth
          height: 36
          visible: nowPlaying.visible
          // Dark backing (like the corner chips) so the colour reads on any wallpaper.
          Rectangle {
            anchors.fill: parent
            anchors.margins: -12
            radius: 14
            color: Qt.rgba(0, 0, 0, 0.36)
          }
          opacity: root.musicPlaying && root.musicLevels.length > 0 ? 1 : 0
          Behavior on opacity { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
          Row {
            id: barRow
            anchors.bottom: parent.bottom
            spacing: 4
            Repeater {
              model: root.musicBarCount
              Rectangle {
                required property int index
                readonly property real level: root.musicLevels.length > index ? root.musicLevels[index] : 0
                anchors.bottom: parent.bottom
                width: 3
                height: Math.max(3, level * musicBars.height)
                radius: 1.5
                color: Qt.lighter(root.riceAccent, 1.15)
              }
            }
          }
        }

        // Now playing, bottom-centre.
        Rectangle {
          id: nowPlaying
          visible: root.player !== null && String(root.player.trackTitle || "").length > 0
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          anchors.bottomMargin: 32
          width: 440
          height: 92
          radius: 20
          color: Qt.rgba(0, 0, 0, 0.36)

          Rectangle {
            id: artFrame
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 68; height: 68; radius: 10
            color: Qt.rgba(1, 1, 1, 0.06)
            Text { anchors.centerIn: parent; text: "\uf001"; color: root.riceAccent; font.family: root.riceMono; font.pixelSize: 24; visible: art.status !== Image.Ready }
            Image {
              id: art
              anchors.fill: parent
              visible: false
              source: root.player ? String(root.player.trackArtUrl || "") : ""
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              sourceSize.width: 136
            }
            Item { id: artMask; anchors.fill: parent; visible: false; layer.enabled: true; Rectangle { anchors.fill: parent; radius: 10; color: "white" } }
            MultiEffect { anchors.fill: parent; source: art; visible: art.status === Image.Ready; maskEnabled: true; maskSource: artMask }
          }
          Column {
            anchors.left: artFrame.right
            anchors.leftMargin: 14
            anchors.right: controls.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Text { width: parent.width; elide: Text.ElideRight; text: root.player ? String(root.player.trackTitle || "") : ""; color: root.riceMinute; font.family: root.riceMono; font.weight: Font.ExtraBold; font.pixelSize: 13 }
            Text { width: parent.width; elide: Text.ElideRight; text: root.player ? String(root.player.trackArtist || root.player.identity || "") : ""; color: Qt.rgba(1, 1, 1, 0.6); font.family: root.riceMono; font.pixelSize: 11 }
          }
          Row {
            id: controls
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Repeater {
              model: [
                { glyph: "\uf048", act: "prev" },
                { glyph: root.player && root.player.isPlaying ? "\uf04c" : "\uf04b", act: "toggle" },
                { glyph: "\uf051", act: "next" }
              ]
              Rectangle {
                id: ctlBtn
                required property var modelData
                width: 34; height: 34; radius: 10
                color: Qt.rgba(1, 1, 1, ctl.containsMouse ? 0.12 : 0)
                Text {
                  anchors.centerIn: parent
                  text: ctlBtn.modelData.glyph
                  color: ctlBtn.modelData.act === "toggle" ? root.riceAccent : Qt.rgba(1, 1, 1, 0.7)
                  font.family: root.riceMono
                  font.pixelSize: ctlBtn.modelData.act === "toggle" ? 17 : 13
                }
                MouseArea {
                  id: ctl
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    var pl = root.player
                    if (!pl) return
                    var act = ctlBtn.modelData.act
                    if (act === "prev" && pl.canGoPrevious) pl.previous()
                    else if (act === "next" && pl.canGoNext) pl.next()
                    else if (act === "toggle" && pl.canTogglePlaying) pl.togglePlaying()
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
