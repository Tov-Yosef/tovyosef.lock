import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  property string backgroundPath: ""
  property string videoPosterPath: ""
  property int backgroundVersion: 0
  property string backgroundVersionPrefix: "v"
  property size wallpaperDecodeSize: Qt.size(0, 0)
  property bool fingerprintConfigured: false
  property bool fingerprintUnavailable: false
  property bool authenticatingPassword: false
  property string failureMessage: ""
  property int failedAttempts: 0
  property bool inputEnabled: true
  property bool loadBackground: true
  property string passwordText: ""
  property bool syncingPasswordText: false
  property bool viewReady: false

  // Enhanced lockscreen state (Noctalia-inspired additions)
  property bool revealPassword: false
  property string clockTimeText: ""
  property string clockDateText: ""
  property string weatherIcon: ""
  property string weatherTempText: ""
  property string weatherDescText: ""
  property string weatherLocationText: ""
  property bool weatherLoaded: false

  readonly property var mprisPlayers: Mpris.players ? Mpris.players.values : []
  readonly property var activePlayer: {
    var list = mprisPlayers
    if (!list || list.length === 0) return null
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (p && p.isPlaying) return p
    }
    for (var j = 0; j < list.length; j++) {
      var q = list[j]
      if (q && (String(q.trackTitle || "").length > 0 || q.canControl)) return q
    }
    return null
  }
  readonly property bool showMediaCard: activePlayer !== null && (String(activePlayer.trackTitle || "").length > 0 || !!activePlayer.isPlaying)

  readonly property string placeholderText: Commons.I18n.t("lock.enterPassword")
  readonly property int fieldWidth: 400
  readonly property int fieldHeight: 67
  readonly property int outlineThickness: 3
  readonly property int fieldFontSize: Math.round(Style.font.heading * 1.125)
  readonly property int passwordDotFontSize: Math.round(Style.font.heading * 1.33)
  readonly property int passwordDotLetterSpacing: Math.round(Style.font.heading * 0.19)
  readonly property real revealReserve: Math.round(revealButton.width + 8)
  readonly property real fingerprintReserve: fingerprintConfigured ? Math.round(fingerprintIcon.implicitWidth + 12) : 0
  readonly property real rightSideReserve: revealReserve + fingerprintReserve
  readonly property real passwordDotScale: dotMetrics.advanceWidth > 0 && !revealPassword
    ? Math.min(1, (passwordInput.width - 4) / dotMetrics.advanceWidth)
    : 1
  readonly property bool showPasswordCursor: inputEnabled && !authenticatingPassword && failureMessage.length === 0
  readonly property bool errorState: failureMessage.length > 0
  readonly property var inputBorderSpec: errorState
    ? Border.surfaceSpec("lock", "border-error", Commons.Color.lock.borderError, root.outlineThickness, "border-alpha")
    : Border.surfaceSpec("lock", "border-active", Commons.Color.lock.borderActive, root.outlineThickness, "border-alpha")
  readonly property var cardBorderSpec: Border.surfaceSpec("lock", "border-active", Commons.Color.lock.borderActive, 1, "border-alpha")

  readonly property bool video: Util.isVideoPath(root.backgroundPath)

  signal submitPassword(string password)
  signal passwordTextEdited(string password)
  signal clearFailureRequested()
  signal wakeRequested()

  function forcePasswordFocus() {
    passwordInput.forceActiveFocus()
  }

  function clearPassword() {
    revealPassword = false
    passwordTextEdited("")
  }

  function dropsAutoRepeat(key) {
    return key !== Qt.Key_Backspace && key !== Qt.Key_Delete
  }

  function syncPasswordText() {
    if (passwordInput.text === passwordText) return
    syncingPasswordText = true
    passwordInput.text = passwordText
    syncingPasswordText = false
  }

  function restorePasswordFocus() {
    if (inputEnabled && passwordInput.enabled && !passwordInput.activeFocus) forcePasswordFocus()
  }

  function updateClock() {
    var now = new Date()
    var loc = Qt.locale(Commons.I18n.formatLocale)
    clockTimeText = now.toLocaleTimeString(loc, "HH:mm")
    clockDateText = now.toLocaleDateString(loc, "dddd, MMM d")
  }

  function weatherGlyphForCode(code) {
    var c = parseInt(code, 10)
    if (isNaN(c)) return "󰖕"
    if (c === 113) return "󰖙"
    if (c === 116) return "󰖕"
    if (c === 119 || c === 122) return "󰖐"
    if (c === 143 || c === 248 || c === 260) return "󰖑"
    if (c === 200 || c === 386 || c === 389 || c === 392 || c === 395) return "󰖓"
    if ((c >= 227 && c <= 230) || (c >= 323 && c <= 338) || (c >= 368 && c <= 377)) return "󰖘"
    return "󰖗"
  }

  property var weatherXhr: null

  function fetchWeather() {
    if (weatherXhr) {
      try { weatherXhr.abort() } catch (e) {}
      weatherXhr = null
    }
    var xhr = new XMLHttpRequest()
    weatherXhr = xhr
    weatherTimeoutTimer.restart()
    xhr.onreadystatechange = function() {
      if (xhr.readyState !== XMLHttpRequest.DONE) return
      weatherTimeoutTimer.stop()
      if (weatherXhr === xhr) weatherXhr = null
      if (xhr.status !== 200) return
      var raw = String(xhr.responseText || "")
      if (raw.length === 0 || raw.length > 200000) return
      try {
        var data = JSON.parse(raw)
        var cur = data && Array.isArray(data.current_condition) ? data.current_condition[0] : null
        if (!cur) return
        var tempF = String(cur.temp_F || "").replace(/[^0-9.\-]/g, "").slice(0, 6)
        var desc = cur.weatherDesc && cur.weatherDesc[0] ? String(cur.weatherDesc[0].value || "").slice(0, 32) : ""
        var code = String(cur.weatherCode || "").slice(0, 6)
        var area = data.nearest_area && data.nearest_area[0] && data.nearest_area[0].areaName && data.nearest_area[0].areaName[0]
          ? String(data.nearest_area[0].areaName[0].value || "").slice(0, 32) : ""
        if (!tempF) return
        root.weatherTempText = tempF + "°F"
        root.weatherDescText = desc
        root.weatherLocationText = area
        root.weatherIcon = root.weatherGlyphForCode(code)
        root.weatherLoaded = true
      } catch (e) {
        // Leave weather hidden on malformed response.
      }
    }
    xhr.open("GET", "https://wttr.in/?format=j1", true)
    xhr.send()
  }

  onPasswordTextChanged: {
    syncPasswordText()
    if (passwordText.length === 0) revealPassword = false
  }

  onFailedAttemptsChanged: {
    if (!viewReady) return
    if (failedAttempts > 0 && !Style.reduceMotion) {
      shakeAnimation.restart()
    } else {
      shakeAnimation.stop()
      shakeTransform.x = 0
    }
  }

  onInputEnabledChanged: {
    if (inputEnabled) Qt.callLater(forcePasswordFocus)
  }

  Window.onActiveFocusItemChanged: Qt.callLater(restorePasswordFocus)

  Component.onCompleted: {
    viewReady = true
    updateClock()
    fetchWeather()
    syncPasswordText()
    if (inputEnabled) Qt.callLater(forcePasswordFocus)
  }

  Timer {
    interval: 15000
    repeat: true
    running: root.visible
    onTriggered: root.updateClock()
  }

  Timer {
    interval: 900000
    repeat: true
    running: root.visible
    onTriggered: root.fetchWeather()
  }

  Timer {
    id: weatherTimeoutTimer
    interval: 6000
    repeat: false
    onTriggered: {
      if (root.weatherXhr) {
        try { root.weatherXhr.abort() } catch (e) {}
        root.weatherXhr = null
      }
    }
  }

  TextMetrics {
    id: dotMetrics
    font.family: Style.font.family
    font.pixelSize: root.passwordDotFontSize
    font.letterSpacing: root.passwordDotLetterSpacing
    text: "●".repeat(passwordInput.text.length)
  }

  Rectangle {
    anchors.fill: parent
    color: Commons.Color.background

    BackgroundMedia {
      id: wallpaper
      objectName: "lockWallpaper"
      anchors.fill: parent
      path: root.loadBackground ? (root.video ? root.videoPosterPath : root.backgroundPath) : ""
      version: root.backgroundVersion
      versionPrefix: root.backgroundVersionPrefix
      cached: true
      constrainDecode: true
      decodeSize: root.wallpaperDecodeSize.width > 0 && root.wallpaperDecodeSize.height > 0
        ? root.wallpaperDecodeSize
        : Qt.size(width, height)
    }

    MultiEffect {
      anchors.fill: wallpaper
      source: wallpaper
      autoPaddingEnabled: false
      blurEnabled: root.loadBackground && wallpaper.ready
      blur: 1.0
      blurMax: 128
      blurMultiplier: 1.25
      contrast: -0.08
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      onClicked: { root.wakeRequested(); root.forcePasswordFocus() }
      onPositionChanged: root.wakeRequested()
    }

    // Clock, date, and weather header centered above the password box
    Column {
      id: headerColumn
      anchors.bottom: inputField.top
      anchors.bottomMargin: Style.space(28)
      anchors.horizontalCenter: inputField.horizontalCenter
      spacing: Style.space(6)

      Text {
        textFormat: Text.PlainText
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.clockTimeText
        color: Commons.Color.lock.text
        font.family: Style.font.family
        font.pixelSize: Math.round(Style.font.heading * 3.1)
        font.bold: true
      }

      Text {
        textFormat: Text.PlainText
        anchors.horizontalCenter: parent.horizontalCenter
        text: root.clockDateText
        color: Commons.Color.lock.placeholder
        font.family: Style.font.family
        font.pixelSize: Style.font.subtitle
      }

      BorderSurface {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.weatherLoaded
        color: Commons.Color.lock.background
        opacity: 0.9
        borderSpec: root.cardBorderSpec
        radius: height / 2
        implicitWidth: weatherRow.implicitWidth + Style.space(24)
        implicitHeight: weatherRow.implicitHeight + Style.space(10)

        Row {
          id: weatherRow
          anchors.centerIn: parent
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: root.weatherIcon
            color: Commons.Color.lock.text
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            anchors.verticalCenter: parent.verticalCenter
          }

          Text {
            textFormat: Text.PlainText
            text: root.weatherTempText
            color: Commons.Color.lock.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
          }

          Text {
            textFormat: Text.PlainText
            visible: root.weatherDescText.length > 0
            text: root.weatherDescText + (root.weatherLocationText.length > 0 ? " · " + root.weatherLocationText : "")
            color: Commons.Color.lock.placeholder
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            anchors.verticalCenter: parent.verticalCenter
          }
        }
      }
    }

    BorderSurface {
      id: inputField
      width: root.fieldWidth
      height: root.fieldHeight
      anchors.centerIn: parent
      color: Commons.Color.lock.background
      borderSpec: root.inputBorderSpec
      radius: Style.cornerRadius
      clip: true

      transform: Translate {
        id: shakeTransform

        SequentialAnimation on x {
          id: shakeAnimation
          running: false
          NumberAnimation { to: -14; duration: Style.duration(45); easing.type: Easing.OutQuad }
          NumberAnimation { to: 12; duration: Style.duration(65); easing.type: Easing.InOutSine }
          NumberAnimation { to: -8; duration: Style.duration(55); easing.type: Easing.InOutSine }
          NumberAnimation { to: 4; duration: Style.duration(45); easing.type: Easing.InOutSine }
          NumberAnimation { to: 0; duration: Style.duration(40); easing.type: Easing.OutQuad }
        }
      }

      TextInput {
        id: passwordInput
        anchors.fill: parent
        anchors.topMargin: inputField.borderTop
        anchors.rightMargin: inputField.borderRight + 14 + root.rightSideReserve
        anchors.bottomMargin: inputField.borderBottom
        anchors.leftMargin: inputField.borderLeft + 14 + root.rightSideReserve
        verticalAlignment: TextInput.AlignVCenter
        horizontalAlignment: TextInput.AlignHCenter
        activeFocusOnPress: true
        clip: true
        enabled: root.inputEnabled && !root.authenticatingPassword
        readOnly: root.authenticatingPassword
        echoMode: root.revealPassword ? TextInput.Normal : TextInput.Password
        passwordCharacter: "\u25CF"
        passwordMaskDelay: 0
        color: Commons.Color.lock.text
        selectionColor: Commons.Color.lock.selection
        selectedTextColor: Commons.Color.lock.text
        font.family: Style.font.family
        font.pixelSize: text.length > 0 && !root.revealPassword
          ? Math.max(1, Math.floor(root.passwordDotFontSize * root.passwordDotScale))
          : root.fieldFontSize
        font.letterSpacing: text.length > 0 && !root.revealPassword
          ? root.passwordDotLetterSpacing * root.passwordDotScale
          : 0
        cursorVisible: activeFocus && root.showPasswordCursor && text.length > 0
        cursorDelegate: Rectangle {
          width: 2
          color: Commons.Color.lock.text
          visible: passwordInput.cursorVisible
        }

        onTextChanged: {
          if (!root.syncingPasswordText) root.passwordTextEdited(text)
          if (text.length > 0) root.wakeRequested()
          if (text.length > 0 && root.failureMessage.length > 0) root.clearFailureRequested()
        }

        onAccepted: {
          var submitted = root.passwordText
          root.revealPassword = false
          root.passwordTextEdited("")
          if (submitted.length > 0) root.submitPassword(submitted)
        }

        Keys.onPressed: function(event) {
          root.wakeRequested()
          if (event.isAutoRepeat && root.dropsAutoRepeat(event.key)) {
            event.accepted = true
            return
          }
          if (event.key === Qt.Key_Escape || (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_U)) {
            root.revealPassword = false
            root.passwordTextEdited("")
            event.accepted = true
          } else if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_R) {
            root.revealPassword = !root.revealPassword
            event.accepted = true
          }
        }
      }

      Text {
        textFormat: Text.PlainText
        anchors.fill: passwordInput
        text: root.authenticatingPassword ? Commons.I18n.t("lock.checking") : (root.failureMessage.length > 0 ? root.failureMessage : root.placeholderText)
        visible: passwordInput.text.length === 0
        color: root.authenticatingPassword ? Commons.Color.lock.text : (root.failureMessage.length > 0 ? Commons.Color.lock.textError : Commons.Color.lock.placeholder)
        font.family: Style.font.family
        font.pixelSize: root.fieldFontSize
        font.italic: !root.authenticatingPassword && root.failureMessage.length > 0
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
      }

      // Password reveal toggle button (also Ctrl+R)
      Rectangle {
        id: revealButton
        width: 34
        height: 34
        radius: height / 2
        anchors.right: fingerprintIcon.visible ? fingerprintIcon.left : parent.right
        anchors.rightMargin: fingerprintIcon.visible ? 6 : inputField.borderRight + 14
        anchors.verticalCenter: parent.verticalCenter
        color: revealArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : "transparent"

        Text {
          textFormat: Text.PlainText
          anchors.centerIn: parent
          text: root.revealPassword ? "󰈉" : "󰈈"
          color: root.revealPassword ? Commons.Color.lock.text : Commons.Color.lock.placeholder
          font.family: Style.font.family
          font.pixelSize: Math.round(root.fieldFontSize * 1.0)
        }

        MouseArea {
          id: revealArea
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            root.wakeRequested()
            root.revealPassword = !root.revealPassword
            root.forcePasswordFocus()
          }
        }
      }

      Text {
        id: fingerprintIcon
        objectName: "fingerprintIndicator"
        textFormat: Text.PlainText
        anchors.right: parent.right
        anchors.rightMargin: inputField.borderRight + 14
        anchors.verticalCenter: parent.verticalCenter
        visible: root.fingerprintConfigured
        text: root.fingerprintUnavailable ? "󰺱" : "󰈷"
        color: root.fingerprintUnavailable ? Commons.Color.lock.textError : Commons.Color.lock.placeholder
        font.family: Style.font.family
        font.pixelSize: Math.round(root.fieldFontSize * 1.1)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
      }
    }

    Text {
      id: fingerprintNotice
      objectName: "fingerprintUnavailableNotice"
      textFormat: Text.PlainText
      anchors.top: inputField.bottom
      anchors.topMargin: 18
      anchors.horizontalCenter: inputField.horizontalCenter
      visible: root.fingerprintConfigured && root.fingerprintUnavailable
      text: Commons.I18n.t("lock.fingerprintUnavailable")
      color: Commons.Color.lock.textError
      font.family: Style.font.family
      font.pixelSize: Style.font.heading
      font.italic: true
      horizontalAlignment: Text.AlignHCenter
    }

    // Subtle MPRIS media control card below the password box (only when media is present)
    BorderSurface {
      id: mediaCard
      anchors.top: fingerprintNotice.visible ? fingerprintNotice.bottom : inputField.bottom
      anchors.topMargin: Style.space(22)
      anchors.horizontalCenter: inputField.horizontalCenter
      visible: root.showMediaCard
      color: Commons.Color.lock.background
      opacity: 0.92
      borderSpec: root.cardBorderSpec
      radius: Style.cornerRadius
      width: Math.min(root.fieldWidth + 20, Math.max(280, mediaRow.implicitWidth + Style.space(28)))
      height: Math.max(54, mediaRow.implicitHeight + Style.space(16))

      Row {
        id: mediaRow
        anchors.centerIn: parent
        spacing: Style.space(12)

        Column {
          anchors.verticalCenter: parent.verticalCenter
          width: Math.min(210, Math.max(120, root.fieldWidth - 150))
          spacing: 1

          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: root.activePlayer ? String(root.activePlayer.trackTitle || "") : ""
            color: Commons.Color.lock.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
            elide: Text.ElideRight
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            visible: text.length > 0
            text: root.activePlayer ? String(root.activePlayer.trackArtist || "") : ""
            color: Commons.Color.lock.placeholder
            font.family: Style.font.family
            font.pixelSize: Math.max(11, Style.font.body - 2)
            elide: Text.ElideRight
          }
        }

        Row {
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(4)

          MediaBtn {
            glyph: "󰒮"
            onTriggered: if (root.activePlayer && root.activePlayer.canGoPrevious) root.activePlayer.previous()
          }
          MediaBtn {
            glyph: root.activePlayer && root.activePlayer.isPlaying ? "󰏤" : "󰐊"
            onTriggered: {
              var p = root.activePlayer
              if (!p) return
              if (p.canTogglePlaying) p.togglePlaying()
              else if (p.isPlaying && p.canPause) p.pause()
              else if (!p.isPlaying && p.canPlay) p.play()
            }
          }
          MediaBtn {
            glyph: "󰒭"
            onTriggered: if (root.activePlayer && root.activePlayer.canGoNext) root.activePlayer.next()
          }
        }
      }
    }
  }

  component MediaBtn: Rectangle {
    id: btn
    required property string glyph
    signal triggered()

    width: 32
    height: 32
    radius: height / 2
    color: btnArea.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : "transparent"

    Text {
      textFormat: Text.PlainText
      anchors.centerIn: parent
      text: btn.glyph
      color: Commons.Color.lock.text
      font.family: Style.font.family
      font.pixelSize: Style.font.subtitle
    }

    MouseArea {
      id: btnArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        root.wakeRequested()
        btn.triggered()
        root.forcePasswordFocus()
      }
    }
  }
}
