import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "mohiitp.app-workspaces"

  property var buttonsMap: ({})

  function registerButton(id, btn) {
    var next = {}
    for (var k in buttonsMap) next[k] = buttonsMap[k]
    next[id] = btn
    buttonsMap = next
  }

  function unregisterButton(id, btn) {
    if (btn && buttonsMap[id] !== btn) return
    var next = {}
    for (var k in buttonsMap) {
      if (Number(k) !== Number(id)) next[k] = buttonsMap[k]
    }
    buttonsMap = next
  }

  function workspaceById(id) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (values[i].id === id) return values[i]
    }
    return null
  }

  function workspaceIds() {
    var baseSlots = root.setting("slots", 4)
    var ids = []
    for (var s = 1; s <= baseSlots; s++) ids.push(s)

    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      var id = values[i].id
      if (id > 0 && id <= 10 && ids.indexOf(id) === -1) ids.push(id)
    }

    ids.sort(function(left, right) { return left - right })
    return ids
  }

  function focusWorkspace(id) {
    if (Hyprland.dispatch) {
      Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + id + "\" })")
    } else if (root.bar) {
      root.bar.run("hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ workspace = \"" + id + "\" })"))
    }
  }

  function focusWindow(address) {
    if (!address) return
    var addr = String(address)
    if (addr.indexOf("0x") !== 0) addr = "0x" + addr
    if (Hyprland.dispatch) {
      Hyprland.dispatch('hl.dsp.focus({window = hl.get_window("address:' + addr + '")})')
    } else if (root.bar) {
      root.bar.run("hyprctl dispatch " + Util.shellQuote('hl.dsp.focus({window = hl.get_window("address:' + addr + '")})'))
    }
  }

  property real wheelAccumulator: 0

  function scrollWorkspaces(delta) {
    var wheel = Util.wheelSteps(root.wheelAccumulator, delta)
    root.wheelAccumulator = wheel.remainder
    if (wheel.steps === 0) return

    var ids = root.workspaceIds()
    var index = ids.indexOf(root.activeWsId)
    if (index === -1) return
    var target = ids[Util.clamp(index - wheel.steps, 0, ids.length - 1)]
    if (target !== ids[index]) root.focusWorkspace(target)
  }

  property int windowRevision: 0

  Connections {
    target: Hyprland
    function onRawEvent(name, data) {
      if (!name) return
      var n = String(name).toLowerCase()
      if (n.indexOf("window") !== -1 || n.indexOf("workspace") !== -1 || n.indexOf("open") !== -1 || n.indexOf("close") !== -1 || n.indexOf("move") !== -1) {
        root.windowRevision++
      }
    }
  }

  function addCandidate(candidates, name) {
    if (!name || typeof name !== "string") return
    var clean = name.trim()
    if (clean.length === 0) return

    // Prefer symbolic icons first for clean monochrome look
    var sym = clean + "-symbolic"
    if (candidates.indexOf(sym) === -1) candidates.push(sym)

    if (candidates.indexOf(clean) === -1) candidates.push(clean)

    var lower = clean.toLowerCase()
    var lowerSym = lower + "-symbolic"
    if (candidates.indexOf(lowerSym) === -1) candidates.push(lowerSym)
    if (candidates.indexOf(lower) === -1) candidates.push(lower)

    if (clean.indexOf(".") !== -1) {
      var parts = clean.split(".")
      var lastPart = parts[parts.length - 1]
      if (lastPart) {
        var lastSym = lastPart + "-symbolic"
        if (candidates.indexOf(lastSym) === -1) candidates.push(lastSym)
        if (candidates.indexOf(lastPart) === -1) candidates.push(lastPart)
        var lastLower = lastPart.toLowerCase()
        if (candidates.indexOf(lastLower) === -1) candidates.push(lastLower)
      }
    }
  }

  function resolveIcon(toplevel) {
    if (!toplevel) return ""
    var candidates = []

    var appId = (toplevel.wayland && toplevel.wayland.appId) ? String(toplevel.wayland.appId) : ""
    var initialClass = (toplevel.lastIpcObject && toplevel.lastIpcObject["initialClass"]) ? String(toplevel.lastIpcObject["initialClass"]) : ""
    var clientClass = (toplevel.lastIpcObject && toplevel.lastIpcObject["class"]) ? String(toplevel.lastIpcObject["class"]) : ""

    if (appId) addCandidate(candidates, appId)
    if (initialClass && initialClass !== appId) addCandidate(candidates, initialClass)
    if (clientClass && clientClass !== appId && clientClass !== initialClass) addCandidate(candidates, clientClass)

    // Check for webapps / PWAs (e.g. chrome-web.whatsapp.com__-Default)
    var rawNames = [appId, initialClass, clientClass]
    for (var r = 0; r < rawNames.length; r++) {
      var raw = rawNames[r]
      if (!raw) continue

      var match = /chrome-([a-zA-Z0-9.-]+)__/.exec(raw)
      if (match && match[1]) {
        var domainParts = match[1].split(".")
        for (var p = 0; p < domainParts.length; p++) {
          var part = domainParts[p].toLowerCase()
          if (part && part !== "com" && part !== "org" && part !== "net" && part !== "io" && part !== "app" && part !== "web") {
            addCandidate(candidates, part)
          }
        }
      }

      if (raw.indexOf("chrome-") === 0 || raw.indexOf("google-chrome-") === 0) {
        addCandidate(candidates, "google-chrome")
      } else if (raw.indexOf("brave-") === 0) {
        addCandidate(candidates, "brave-browser")
      } else if (raw.indexOf("edge-") === 0 || raw.indexOf("msedge-") === 0) {
        addCandidate(candidates, "microsoft-edge")
      }
    }

    // 1. DesktopEntries lookup (by startupClass, id, or name)
    try {
      if (typeof DesktopEntries !== "undefined" && DesktopEntries && DesktopEntries.applications && DesktopEntries.applications.values) {
        var entries = DesktopEntries.applications.values
        for (var e = 0; e < entries.length; e++) {
          var entry = entries[e]
          if (!entry) continue

          var sClass = String(entry.startupClass || "")
          var eId = String(entry.id || "")
          var eName = String(entry.name || "").toLowerCase()

          for (var c = 0; c < rawNames.length; c++) {
            var target = rawNames[c]
            if (!target) continue
            var targetLower = target.toLowerCase()

            if ((sClass && sClass === target) || (eId && (eId === target || eId.toLowerCase() === targetLower)) || (eName && eName === targetLower)) {
              if (entry.icon) {
                var entryIcon = String(entry.icon)
                addCandidate(candidates, entryIcon)
                if (entryIcon.indexOf("/") !== -1 || entryIcon.indexOf("file://") === 0) {
                  return entryIcon.indexOf("file://") === 0 ? entryIcon : ("file://" + entryIcon)
                }
              }
            }
          }
        }
      }
    } catch (err) {
      // DesktopEntries lookup is optional
    }

    // 2. Try candidates through AppLibrary and Quickshell iconPath
    for (var i = 0; i < candidates.length; i++) {
      var name = candidates[i]
      if (!name) continue

      if (name.indexOf("/") !== -1 || name.indexOf("file://") === 0) {
        return name.indexOf("file://") === 0 ? name : ("file://" + name)
      }

      if (root.bar && root.bar.shell && root.bar.shell.appLibrary) {
        var libSrc = root.bar.shell.appLibrary.iconSource(name)
        if (libSrc && libSrc.length > 0 && libSrc.indexOf("application-x-executable") === -1) {
          return libSrc
        }
      }

      var qsIcon = Quickshell.iconPath(name, true)
      if (qsIcon && qsIcon.length > 0 && qsIcon !== "image://icon/" && qsIcon.indexOf("application-x-executable") === -1) {
        return qsIcon
      }
    }

    // 3. Fallback: try first candidate or executable fallback
    if (candidates.length > 0 && candidates[0]) {
      var fallbackIcon = Quickshell.iconPath(candidates[0], true)
      if (fallbackIcon && fallbackIcon.length > 0 && fallbackIcon !== "image://icon/") {
        return fallbackIcon
      }
    }

    return Quickshell.iconPath("application-x-executable", true)
  }

  function titleForAddress(ws, address) {
    if (!ws || !ws.toplevels || !ws.toplevels.values) return ""
    var tls = ws.toplevels.values
    for (var i = 0; i < tls.length; i++) {
      if (tls[i] && String(tls[i].address) === String(address)) {
        return String(tls[i].title || "")
      }
    }
    return ""
  }

  function workspaceAppList(ws, wsId) {
    var list = []
    var seen = {}

    function processTl(tl) {
      if (!tl || !tl.address) return
      if (tl.mapped === false) return
      if (tl.lastIpcObject && tl.lastIpcObject.mapped === false) return

      var addr = String(tl.address)
      if (seen[addr]) return
      seen[addr] = true

      var iconPath = root.resolveIcon(tl)
      if (!iconPath) {
        iconPath = Quickshell.iconPath("application-x-executable", true)
      }

      list.push({
        address: addr,
        icon: iconPath
      })
    }

    if (ws && ws.toplevels && ws.toplevels.values) {
      var tls = ws.toplevels.values
      for (var i = 0; i < tls.length; i++) processTl(tls[i])
    }

    if (Hyprland.toplevels && Hyprland.toplevels.values) {
      var allTls = Hyprland.toplevels.values
      for (var j = 0; j < allTls.length; j++) {
        var t = allTls[j]
        if (t && t.workspace && t.workspace.id === wsId) {
          processTl(t)
        }
      }
    }

    list.sort(function(left, right) {
      return left.address < right.address ? -1 : (left.address > right.address ? 1 : 0)
    })

    return list
  }

  readonly property var monitor: {
    var window = root.QsWindow.window
    var screen = window ? window.screen : null
    return screen ? Hyprland.monitorFor(screen) : Hyprland.focusedMonitor
  }
  readonly property int activeWsId: monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : (Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1)
  readonly property var activeToplevel: Hyprland.activeToplevel
  readonly property string activeAddress: activeToplevel ? String(activeToplevel.address || "") : ""
  readonly property real trailingGap: 0
  readonly property real framePaddingX: Style.space(3)
  readonly property real framePaddingY: Style.space(2)

  implicitWidth: root.vertical
    ? (root.barSize - Style.space(4))
    : (horizontalRow.implicitWidth + (framePaddingX * 2))

  implicitHeight: root.vertical
    ? (verticalCol.implicitHeight + (framePaddingX * 2))
    : (root.barSize - Style.space(4))

  // Sliding active reticle with edge-aligned brackets and smooth interpolation
  Item {
    id: slidingReticle
    z: 0

    property bool ready: false
    property int lastWsId: root.activeWsId
    property bool wsSwitched: false

    Connections {
      target: root
      function onActiveWsIdChanged() {
        slidingReticle.wsSwitched = true
        resetSwitchTimer.restart()
      }
    }

    Timer {
      id: resetSwitchTimer
      interval: Style.duration(260)
      onTriggered: slidingReticle.wsSwitched = false
    }

    readonly property var targetBtn: root.buttonsMap[root.activeWsId]

    visible: targetBtn !== undefined && targetBtn !== null && width > 0 && height > 0
    x: targetBtn ? (root.vertical ? (root.width - targetBtn.width) / 2 : targetBtn.x + root.framePaddingX) : 0
    y: targetBtn ? (root.vertical ? targetBtn.y + root.framePaddingX : (root.height - targetBtn.height) / 2) : 0
    width: targetBtn ? (targetBtn.width > 0 ? targetBtn.width : targetBtn.fixedWidth) : 0
    height: targetBtn ? (targetBtn.height > 0 ? targetBtn.height : targetBtn.fixedHeight) : 0

    Behavior on x {
      enabled: slidingReticle.ready
      NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic }
    }
    Behavior on y {
      enabled: slidingReticle.ready
      NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic }
    }
    Behavior on width {
      enabled: slidingReticle.ready && slidingReticle.wsSwitched
      NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic }
    }
    Behavior on height {
      enabled: slidingReticle.ready && slidingReticle.wsSwitched
      NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic }
    }

    Component.onCompleted: Qt.callLater(function() { slidingReticle.ready = true })

    // Active workspace pill background (corner roundness: 0, subtle soft tint)
    Rectangle {
      id: activeBgPill
      anchors.fill: parent
      radius: 0
      color: root.bar ? root.bar.background : Commons.Color.background
      opacity: 0.18

      Behavior on opacity {
        NumberAnimation { duration: Style.duration(180) }
      }
    }

    // Corner brackets at the 4 corners of the active workspace pill: ┌ ┐ └ ┘
    Item {
      id: reticleCorners
      visible: slidingReticle.width > 0 && slidingReticle.height > 0
      anchors.fill: parent

      readonly property color strokeCol: root.bar ? root.bar.barForeground : "#ffffff"
      readonly property real strokeW: Math.max(1.5, Style.space(1.5))
      readonly property real cornerArm: Style.space(4)
      readonly property real bracketOpacity: 0.95

      // Top-Left corner ┌
      Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        width: reticleCorners.cornerArm
        height: reticleCorners.strokeW
        color: reticleCorners.strokeCol
        opacity: reticleCorners.bracketOpacity

        Behavior on color {
          enabled: !root.bar || root.bar.foregroundAnimationEnabled
          ColorAnimation { duration: Style.duration(160) }
        }
      }
      Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        width: reticleCorners.strokeW
        height: reticleCorners.cornerArm
        color: reticleCorners.strokeCol
        opacity: reticleCorners.bracketOpacity

        Behavior on color {
          enabled: !root.bar || root.bar.foregroundAnimationEnabled
          ColorAnimation { duration: Style.duration(160) }
        }
      }

      // Top-Right corner ┐
      Rectangle {
        anchors.top: parent.top
        anchors.right: parent.right
        width: reticleCorners.cornerArm
        height: reticleCorners.strokeW
        color: reticleCorners.strokeCol
        opacity: reticleCorners.bracketOpacity

        Behavior on color {
          enabled: !root.bar || root.bar.foregroundAnimationEnabled
          ColorAnimation { duration: Style.duration(160) }
        }
      }
      Rectangle {
        anchors.top: parent.top
        anchors.right: parent.right
        width: reticleCorners.strokeW
        height: reticleCorners.cornerArm
        color: reticleCorners.strokeCol
        opacity: reticleCorners.bracketOpacity

        Behavior on color {
          enabled: !root.bar || root.bar.foregroundAnimationEnabled
          ColorAnimation { duration: Style.duration(160) }
        }
      }

      // Bottom-Left corner └
      Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        width: reticleCorners.cornerArm
        height: reticleCorners.strokeW
        color: reticleCorners.strokeCol
        opacity: reticleCorners.bracketOpacity

        Behavior on color {
          enabled: !root.bar || root.bar.foregroundAnimationEnabled
          ColorAnimation { duration: Style.duration(160) }
        }
      }
      Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        width: reticleCorners.strokeW
        height: reticleCorners.cornerArm
        color: reticleCorners.strokeCol
        opacity: reticleCorners.bracketOpacity

        Behavior on color {
          enabled: !root.bar || root.bar.foregroundAnimationEnabled
          ColorAnimation { duration: Style.duration(160) }
        }
      }

      // Bottom-Right corner ┘
      Rectangle {
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: reticleCorners.cornerArm
        height: reticleCorners.strokeW
        color: reticleCorners.strokeCol
        opacity: reticleCorners.bracketOpacity

        Behavior on color {
          enabled: !root.bar || root.bar.foregroundAnimationEnabled
          ColorAnimation { duration: Style.duration(160) }
        }
      }
      Rectangle {
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: reticleCorners.strokeW
        height: reticleCorners.cornerArm
        color: reticleCorners.strokeCol
        opacity: reticleCorners.bracketOpacity

        Behavior on color {
          enabled: !root.bar || root.bar.foregroundAnimationEnabled
          ColorAnimation { duration: Style.duration(160) }
        }
      }
    }
  }

  // Component for Workspace Buttons
  Component {
    id: wsBtnComponent

    WidgetButton {
      id: wsBtn
      required property int modelData
      clip: true

      readonly property var workspace: root.workspaceById(modelData)
      readonly property int toplevelsCount: workspace && workspace.toplevels && workspace.toplevels.values ? workspace.toplevels.values.length : 0
      readonly property bool occupied: workspace !== null && toplevelsCount > 0
      readonly property bool focused: root.activeWsId === modelData

      // Bind directly to windowRevision, toplevelsCount and global toplevels so window addition/removal triggers immediate updates
      readonly property var rawAppList: {
        var _rev = root.windowRevision
        var _local = toplevelsCount
        var _global = Hyprland.toplevels && Hyprland.toplevels.values ? Hyprland.toplevels.values.length : 0
        return root.workspaceAppList(workspace, modelData)
      }
      property var appList: []

      onRawAppListChanged: {
        var current = appList
        if (!current || current.length !== rawAppList.length) {
          appList = rawAppList
          return
        }
        for (var i = 0; i < rawAppList.length; i++) {
          if (current[i].address !== rawAppList[i].address || current[i].icon !== rawAppList[i].icon) {
            appList = rawAppList
            return
          }
        }
      }

      readonly property bool hasApps: appList.length > 0

      bar: root.bar
      text: modelData === 10 ? "0" : String(modelData)
      keepSpace: true
      labelVisible: false
      opacity: 1.0
      tooltipText: "Workspace " + modelData + (hasApps ? " (" + appList.length + " app" + (appList.length > 1 ? "s" : "") + ")" : "")

      // Constant width for empty workspaces keeps layout rock-solid on workspace switch!
      fixedWidth: root.vertical
        ? (root.barSize - (root.framePaddingY * 2) - Style.space(6))
        : (hasApps ? contentRow.implicitWidth + Style.space(16) : Style.space(18))

      fixedHeight: root.vertical
        ? (hasApps ? Math.max(root.barSize - (root.framePaddingY * 2) - Style.space(6), contentCol.implicitHeight + Style.space(16)) : Style.space(18))
        : (root.barSize - (root.framePaddingY * 2) - Style.space(6))

      width: fixedWidth
      height: fixedHeight

      Behavior on width {
        enabled: slidingReticle.ready
        NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic }
      }
      Behavior on height {
        enabled: slidingReticle.ready
        NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic }
      }

      // Register button for sliding reticle tracking
      Component.onCompleted: {
        appList = rawAppList
        root.registerButton(modelData, wsBtn)
      }
      Component.onDestruction: if (root) root.unregisterButton(modelData, wsBtn)

      // Background for occupied workspaces (subtle soft tint, less dim)
      Rectangle {
        id: inactiveBgPill
        anchors.fill: parent
        radius: 0
        color: root.bar ? root.bar.background : Commons.Color.background
        opacity: !wsBtn.focused && wsBtn.hasApps ? 0.08 : 0
        visible: opacity > 0

        Behavior on opacity {
          NumberAnimation { duration: Style.duration(180) }
        }
      }

      Component {
        id: appIconDelegate

        Item {
          id: iconSlot
          required property var modelData
          width: Style.space(12)
          height: Style.space(12)
          implicitWidth: Style.space(12)
          implicitHeight: Style.space(12)
          anchors.horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
          anchors.verticalCenter: !root.vertical ? parent.verticalCenter : undefined

          readonly property bool isCurrent: root.activeAddress === modelData.address

          // Smooth enter scale animation for newly added apps
          scale: 0.5
          Component.onCompleted: scale = 1.0

          Behavior on scale {
            NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutBack }
          }

          Image {
            id: appIcon
            anchors.fill: parent
            source: modelData.icon
            sourceSize.width: Math.round(width * Screen.devicePixelRatio)
            sourceSize.height: Math.round(height * Screen.devicePixelRatio)
            fillMode: Image.PreserveAspectFit
            smooth: true
            opacity: iconSlot.isCurrent ? 1.0 : (appMouse.containsMouse ? 0.95 : (wsBtn.focused ? 0.75 : 0.55))

            Behavior on opacity {
              NumberAnimation { duration: Style.duration(140) }
            }

            layer.enabled: true
            layer.effect: MultiEffect {
              colorization: 1.0
              colorizationColor: root.bar ? root.bar.barForeground : "#ffffff"
            }
          }

          MouseArea {
            id: appMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: function(mouse) {
              root.focusWindow(modelData.address)
            }
            onEntered: {
              if (root.bar) {
                var title = root.titleForAddress(wsBtn.workspace, modelData.address)
                if (title) root.bar.showTooltip(iconSlot, title)
              }
            }
            onExited: {
              if (root.bar) root.bar.hideTooltip(iconSlot)
            }
            onWheel: function(wheel) {
              root.scrollWorkspaces(wheel.angleDelta.y)
            }
          }
        }
      }

      // Horizontal layout (for top / bottom bar)
      Row {
        id: contentRow
        visible: !root.vertical
        x: wsBtn.hasApps ? Style.space(8) : Math.round((wsBtn.fixedWidth - wsLabelRow.implicitWidth) / 2)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(5)

        Behavior on x {
          enabled: slidingReticle.ready
          NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic }
        }

        Text {
          id: wsLabelRow
          textFormat: Text.PlainText
          text: wsBtn.modelData === 10 ? "0" : String(wsBtn.modelData)
          color: root.bar ? root.bar.barForeground : Commons.Color.foreground
          font.bold: wsBtn.focused
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Math.min(Style.font.body, 12)
          renderType: Text.NativeRendering
          anchors.verticalCenter: parent.verticalCenter
          opacity: wsBtn.occupied || wsBtn.focused ? 1.0 : 0.45

          Behavior on color {
            enabled: !root.bar || root.bar.foregroundAnimationEnabled
            ColorAnimation { duration: Style.duration(160) }
          }
          Behavior on opacity {
            NumberAnimation { duration: Style.duration(180) }
          }
        }

        // Pipe separator between workspace number and open apps
        Text {
          visible: wsBtn.hasApps
          textFormat: Text.PlainText
          text: "|"
          color: root.bar ? root.bar.barForeground : Commons.Color.foreground
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Math.min(Style.font.body, 12)
          renderType: Text.NativeRendering
          opacity: wsBtn.focused ? 0.6 : 0.35
          anchors.verticalCenter: parent.verticalCenter

          Behavior on color {
            enabled: !root.bar || root.bar.foregroundAnimationEnabled
            ColorAnimation { duration: Style.duration(160) }
          }
          Behavior on opacity {
            NumberAnimation { duration: Style.duration(180) }
          }
        }

        Repeater {
          model: !root.vertical ? wsBtn.appList : []
          delegate: appIconDelegate
        }
      }

      // Vertical layout (for left / right bar)
      Column {
        id: contentCol
        visible: root.vertical
        y: wsBtn.hasApps ? Style.space(8) : Math.round((wsBtn.fixedHeight - wsLabelCol.implicitHeight) / 2)
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(4)

        Behavior on y {
          enabled: slidingReticle.ready
          NumberAnimation { duration: Style.duration(200); easing.type: Easing.OutCubic }
        }

        Text {
          id: wsLabelCol
          textFormat: Text.PlainText
          text: wsBtn.modelData === 10 ? "0" : String(wsBtn.modelData)
          color: root.bar ? root.bar.barForeground : Commons.Color.foreground
          font.bold: wsBtn.focused
          font.family: root.bar ? root.bar.fontFamily : Style.font.family
          font.pixelSize: Math.min(Style.font.body, 12)
          renderType: Text.NativeRendering
          anchors.horizontalCenter: parent.horizontalCenter
          opacity: wsBtn.occupied || wsBtn.focused ? 1.0 : 0.45

          Behavior on color {
            enabled: !root.bar || root.bar.foregroundAnimationEnabled
            ColorAnimation { duration: Style.duration(160) }
          }
          Behavior on opacity {
            NumberAnimation { duration: Style.duration(180) }
          }
        }

        // Dash separator between workspace number and open apps
        Rectangle {
          id: wsDividerCol
          visible: wsBtn.hasApps
          width: Style.space(8)
          height: 1
          implicitWidth: Style.space(8)
          implicitHeight: 1
          color: root.bar ? root.bar.barForeground : Commons.Color.foreground
          opacity: wsBtn.focused ? 0.6 : 0.35
          anchors.horizontalCenter: parent.horizontalCenter

          Behavior on color {
            enabled: !root.bar || root.bar.foregroundAnimationEnabled
            ColorAnimation { duration: Style.duration(160) }
          }
          Behavior on opacity {
            NumberAnimation { duration: Style.duration(180) }
          }
        }

        Repeater {
          model: root.vertical ? wsBtn.appList : []
          delegate: appIconDelegate
        }
      }

      onPressed: function() { root.focusWorkspace(modelData) }
      onWheelMoved: function(delta) { root.scrollWorkspaces(delta) }
    }
  }

  // Horizontal row layout for rock-solid frame-by-frame synchronization
  Row {
    id: horizontalRow
    visible: !root.vertical
    z: 1
    anchors.left: parent.left
    anchors.leftMargin: root.framePaddingX
    anchors.verticalCenter: parent.verticalCenter
    spacing: Style.space(8)

    Repeater {
      model: !root.vertical ? root.workspaceIds() : []
      delegate: wsBtnComponent
    }
  }

  // Vertical column layout for vertical bar mode
  Column {
    id: verticalCol
    visible: root.vertical
    z: 1
    anchors.top: parent.top
    anchors.topMargin: root.framePaddingX
    anchors.horizontalCenter: parent.horizontalCenter
    spacing: Style.space(6)

    Repeater {
      model: root.vertical ? root.workspaceIds() : []
      delegate: wsBtnComponent
    }
  }
}
