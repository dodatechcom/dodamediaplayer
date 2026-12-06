import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia
import QtQuick.Effects

ApplicationWindow {
    id: window
    visible: true
    visibility: Window.Maximized
    width: 1280
    height: 720
    minimumWidth: 800
    minimumHeight: 520
    title: {
        var baseTitle = (app && app.currentTitle && app.currentTitle.length > 0) ? app.currentTitle : "";
        var liveSong = (app && app.streamSongTitle && app.streamSongTitle.length > 0) ? app.streamSongTitle : "";
        var fullTitle = liveSong.length > 0 ? (baseTitle.length > 0 ? (liveSong + " • " + baseTitle) : liveSong) : baseTitle;
        var ver = "Doda Media Player v" + (app ? app.appVersion : "2.0.2");
        if (fullTitle.length === 0) return ver;
        var prefix = (app && app.playbackState === 1) ? "▶ " : "";
        return prefix + fullTitle + " - " + ver;
    }
    color: "#080d19"

    property bool isRightPanelOpen: true
    property string activeNav: "home" // "home", "music", "video", "radio", "tv", "playlists", "favorites", "recent"
    property int currentRadioCategory: 0 // 0: Top, 1: Pop, 2: Rock, 3: Jazz, 4: Classical, 5: News
    property var radioCategories: ["Top", "Pop", "Rock", "Jazz", "Classical", "News"]

    readonly property bool isTextInputActive: window.activeFocusItem && (window.activeFocusItem.hasOwnProperty("cursorPosition") || window.activeFocusItem.hasOwnProperty("selectedText"))

    Timer {
        id: subtitleTimer
        interval: 100
        repeat: true
        running: app ? (app.playbackState === 1 && app.subtitleVisible) : false
        onTriggered: {
            if (app && app.subtitleVisible) {
                var txt = app.getSubtitleText(app.position)
                if (subtitleLabel.text !== txt) {
                    subtitleLabel.text = txt
                }
            } else if (subtitleLabel.text.length > 0) {
                subtitleLabel.text = ""
            }
        }
    }

    Timer {
        id: positionSaver
        interval: 10000
        repeat: true
        running: app ? (app.playbackState === 1) : false
        onTriggered: {
            if (app && app.position > 30000) {
                var cur = app.playlist ? app.playlist.currentPath() : ""
                var dur = app.duration
                if (cur && dur > 0 && app.position < dur - 5000) {
                    var positions = app.loadConfig("resume_positions", {})
                    positions[cur] = app.position
                    app.saveConfig("resume_positions", positions)
                }
            }
        }
    }

    property bool eqVisible: false
    property bool mediaInfoVisible: false
    property bool pipMode: false
    property int savedPipX: 0
    property int savedPipY: 0
    property int savedPipW: 960
    property int savedPipH: 540
    property bool alwaysOnTop: false
    property bool isFullscreen: window.visibility === Window.FullScreen
    property double playbackSpeed: 1.0
    readonly property var speedPresets: [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
    property var visData: [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]
    readonly property var visModeNames: ["Bars", "Wave", "Circle", "Mirror", "Glow", "Fire", "Rings", "Bubbles", "VU Meter", "Pinwheel", "Meteor", "Waves", "Water", "Stairs", "Orbit", "X-Ray"]
    property int visualizerMode: 0
    property bool visualizerVisible: true
    property real videoBrightness: 0.0
    property real videoContrast: 0.0
    property real videoSaturation: 0.0
    property var eqGains: [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0]
    readonly property var eqPresetNames: ["Flat", "Rock", "Pop", "Jazz", "Classical", "Bass Boost", "Vocal", "Electronic", "Acoustic", "Metal", "Party", "Club"]

    function syncEqGains() {
        if (!app || !app.eqGains) return
        var gains = app.eqGains
        var newArr = []
        for (var i = 0; i < 10; i++) {
            newArr.push(i < gains.length ? gains[i] : 1.0)
        }
        eqGains = newArr
    }

    function toggleFullscreen() {
        if (window.visibility === Window.FullScreen) {
            window.showNormal()
        } else {
            window.showFullScreen()
        }
    }

    function toggleAlwaysOnTop() {
        alwaysOnTop = !alwaysOnTop
        if (app) app.setAlwaysOnTop(alwaysOnTop)
        visModeToast.show(alwaysOnTop ? "Always on Top: On" : "Always on Top: Off")
    }

    function togglePip() {
        pipMode = !pipMode
        if (pipMode) {
            if (window.visibility === Window.FullScreen) toggleFullscreen()
            savedPipX = window.x
            savedPipY = window.y
            savedPipW = window.width
            savedPipH = window.height
            window.width = 380
            window.height = 220
            if (app) app.setAlwaysOnTop(true)
            alwaysOnTop = true
        } else {
            window.width = savedPipW
            window.height = savedPipH
            window.x = savedPipX
            window.y = savedPipY
            if (app) {
                app.setAlwaysOnTop(false)
                app.saveConfig("window_x", savedPipX)
                app.saveConfig("window_y", savedPipY)
                app.saveConfig("window_width", savedPipW)
                app.saveConfig("window_height", savedPipH)
            }
            alwaysOnTop = false
        }
    }

    function cycleSpeed() {
        var idx = speedPresets.indexOf(playbackSpeed)
        if (idx === -1) idx = 3
        var nextIdx = (idx + 1) % speedPresets.length
        playbackSpeed = speedPresets[nextIdx]
        if (app) app.playbackRate = playbackSpeed
        visModeToast.show("Speed: " + playbackSpeed.toFixed(2).replace(/\.?0+$/, "") + "x")
    }

    function openUpdates() {
        updateDialog.open()
    }

    function formatTime(ms) {
        if (!ms || ms <= 0) return "00:00"
        var totalSec = Math.floor(ms / 1000)
        var h = Math.floor(totalSec / 3600)
        var m = Math.floor((totalSec % 3600) / 60)
        var s = totalSec % 60
        var pad = function(n) { return n < 10 ? "0" + n : n }
        return h > 0 ? h + ":" + pad(m) + ":" + pad(s) : pad(m) + ":" + pad(s)
    }

    function t(key, fallback) {
        if (app && app.translations && app.translations[key]) {
            return app.translations[key]
        }
        return fallback
    }

    // =========================================================================
    // ROOT LAYOUT: HEADER (TOP) + BODY (LEFT, CENTER, RIGHT) + FOOTER (BOTTOM)
    // =========================================================================

    // -------------------------------------------------------------------------
    // 1. TOP HEADER BAR
    // -------------------------------------------------------------------------
    Rectangle {
        id: topHeader
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: pipMode ? 0 : 56
        visible: !pipMode
        color: "#0a101f"
        border.color: "#162238"
        border.width: 1
        z: 40

        // App Brand (Left)
        Row {
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            Image {
                source: "assets/logo.png"
                width: 32
                height: 32
                fillMode: Image.PreserveAspectFit
                anchors.verticalCenter: parent.verticalCenter
            }

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Text {
                    text: "Doda"
                    color: "#ffffff"
                    font.pixelSize: 17
                    font.bold: true
                }
                Text {
                    text: "Media Player"
                    color: "#38bdf8"
                    font.pixelSize: 17
                    font.bold: true
                }
                Rectangle {
                    height: 18
                    radius: 9
                    width: topVerTxt.width + 10
                    color: "#1e3a5f"
                    border.color: "#38bdf8"
                    border.width: 1
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        id: topVerTxt
                        anchors.centerIn: parent
                        text: "v" + (app ? app.appVersion : "2.0.2")
                        color: "#7dd3fc"
                        font.pixelSize: 10
                        font.bold: true
                    }
                }
            }

            // Sleek Dropdown Menu Button for desktop actions
            Rectangle {
                width: 74
                height: 28
                radius: 6
                color: menuBtnMa.containsMouse ? "#1e2e4a" : "#131f33"
                border.color: "#243754"
                anchors.verticalCenter: parent.verticalCenter

                Row {
                    anchors.centerIn: parent
                    spacing: 4
                    Text { text: "☰"; color: "#38bdf8"; font.pixelSize: 13 }
                    Text { text: t("menu", "Menu"); color: "#cbd5e1"; font.pixelSize: 12; font.bold: true }
                }

                MouseArea {
                    id: menuBtnMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: globalMenu.popup()
                }
            }
        }

        // Global Search Pill (Center)
        Rectangle {
            id: searchBarPill
            anchors.centerIn: parent
            width: Math.min(480, parent.width * 0.36)
            height: 36
            radius: 18
            color: "#101828"
            border.color: searchInput.activeFocus ? "#38bdf8" : "#1e2f4a"
            border.width: 1

            Row {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                Image {
                    source: "icons/search.svg"
                    width: 16
                    height: 16
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: 0.7
                }

                TextInput {
                    id: searchInput
                    width: parent.width - 32
                    height: parent.height
                    verticalAlignment: TextInput.AlignVCenter
                    color: "#ffffff"
                    font.pixelSize: 12
                    clip: true
                    selectByMouse: true

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: t("search_hint", "Search 50,000+ stations, music and videos...")
                        color: "#ffffff"
                        opacity: 0.85
                        font.pixelSize: 12
                        visible: !searchInput.text && !searchInput.activeFocus
                    }

                    onAccepted: {
                        var q = text.trim()
                        if (!q) return
                        if (q.indexOf("http://") === 0 || q.indexOf("https://") === 0 || q.indexOf("www.") === 0 || q.indexOf("youtu") !== -1) {
                            if (app) app.openDirectUrl(q)
                        } else if (app && app.streams) {
                            app.streams.searchRadio(q)
                            window.activeNav = "radio"
                            window.isRightPanelOpen = true
                        }
                    }
                }
            }
        }

        // Quick Switcher Pills & Window Actions (Right)
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            // Radio Quick Pill
            Rectangle {
                height: 30
                width: 82
                radius: 15
                color: (activeNav === "radio" || activeNav === "home") ? "#2563eb" : "#131d2e"
                border.color: (activeNav === "radio") ? "#60a5fa" : "#1e2f4a"

                Row {
                    anchors.centerIn: parent
                    spacing: 4
                    Text { text: "📻"; font.pixelSize: 12 }
                    Text { text: t("radio_tab", "Radio"); color: "#ffffff"; font.pixelSize: 11; font.bold: true }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { activeNav = "radio"; isRightPanelOpen = true }
                }
            }

            // Live TV Quick Pill
            Rectangle {
                height: 30
                width: 86
                radius: 15
                color: activeNav === "tv" ? "#2563eb" : "#131d2e"
                border.color: activeNav === "tv" ? "#60a5fa" : "#1e2f4a"

                Row {
                    anchors.centerIn: parent
                    spacing: 4
                    Text { text: "📺"; font.pixelSize: 12 }
                    Text { text: t("tv_tab", "Live TV"); color: "#ffffff"; font.pixelSize: 11; font.bold: true }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { activeNav = "tv"; isRightPanelOpen = true }
                }
            }

            // Saved Quick Pill
            Rectangle {
                height: 30
                width: 76
                radius: 15
                color: activeNav === "favorites" ? "#2563eb" : "#131d2e"
                border.color: activeNav === "favorites" ? "#60a5fa" : "#1e2f4a"

                Row {
                    anchors.centerIn: parent
                    spacing: 4
                    Text { text: "⭐"; font.pixelSize: 12 }
                    Text { text: t("favorites_tab", "Saved"); color: "#ffffff"; font.pixelSize: 11; font.bold: true }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { activeNav = "favorites"; isRightPanelOpen = true }
                }
            }

            // Online Video / YouTube Quick Pill
            Rectangle {
                height: 30
                width: 106
                radius: 15
                color: urlPillMa.containsMouse ? "#2563eb" : "#131d2e"
                border.color: urlPillMa.containsMouse ? "#60a5fa" : "#1e2f4a"

                Row {
                    anchors.centerIn: parent
                    spacing: 5
                    Text { text: "▶"; color: "#ef4444"; font.pixelSize: 11; font.bold: true }
                    Text { text: "YouTube / URL"; color: "#ffffff"; font.pixelSize: 11; font.bold: true }
                }

                MouseArea {
                    id: urlPillMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: openUrlDialog.open()
                }
            }

            // Settings Gear
            Rectangle {
                width: 32
                height: 30
                radius: 6
                color: settingsGearMa.containsMouse ? "#1e2f4a" : "transparent"
                border.color: settingsGearMa.containsMouse ? "#3b82f6" : "transparent"

                Image {
                    source: "icons/settings.svg"
                    width: 16; height: 16
                    anchors.centerIn: parent
                }

                MouseArea {
                    id: settingsGearMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: settingsDialog.open()
                }
            }

            // Right Panel Toggle Button
            Rectangle {
                width: 32
                height: 30
                radius: 6
                color: panelToggleMa.containsMouse ? "#1e2f4a" : "transparent"
                border.color: panelToggleMa.containsMouse ? "#3b82f6" : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: isRightPanelOpen ? "◨" : "◧"
                    color: isRightPanelOpen ? "#38bdf8" : "#94a3b8"
                    font.pixelSize: 14
                    font.bold: true
                }

                MouseArea {
                    id: panelToggleMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: isRightPanelOpen = !isRightPanelOpen
                }
            }
        }
    }

    // -------------------------------------------------------------------------
    // 2. MAIN BODY AREA: LEFT DRAWER + CENTER VIEWPORT + RIGHT PANEL
    // -------------------------------------------------------------------------
    Item {
        id: mainBody
        anchors.top: topHeader.bottom
        anchors.bottom: bottomBar.top
        anchors.left: parent.left
        anchors.right: parent.right

        // ---------------------------------------------------------------------
        // LEFT NAVIGATION DRAWER (FIXED)
        // ---------------------------------------------------------------------
        Rectangle {
            id: leftNavDrawer
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: pipMode ? 0 : 210
            visible: !pipMode
            color: "#0a1e41"
            border.color: "#16284a"
            border.width: 1
            clip: true
            z: 20

            // Luminous Blue Wave at Bottom of Sidebar (from exact mockup)
            Image {
                source: "assets/sidebar_wave_exact.png"
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: parent.width
                height: 80
                fillMode: Image.PreserveAspectCrop
                z: 1
            }

            Column {
                anchors.top: parent.top
                anchors.topMargin: 12
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 4
                z: 2

                // Primary Navigation Items (Using official royalty-free Fluent 3D icons)
                NavItem {
                    icon: "assets/fluent3d/nav_home.png"
                    label: t("home", "Home")
                    active: activeNav === "home"
                    onClicked: activeNav = "home"
                }
                NavItem {
                    icon: "assets/fluent3d/nav_music.png"
                    label: t("music_library", "Music Library")
                    active: activeNav === "music"
                    onClicked: { activeNav = "music"; if (app) app.openFile() }
                }
                NavItem {
                    icon: "assets/fluent3d/nav_video.png"
                    label: t("video_library", "Video Library")
                    active: activeNav === "video"
                    onClicked: { activeNav = "video"; if (app) app.openFile() }
                }
                NavItem {
                    icon: "assets/fluent3d/nav_youtube.png"
                    label: "YouTube / Online"
                    active: false
                    onClicked: openUrlDialog.open()
                }
                NavItem {
                    icon: "assets/fluent3d/nav_radio.png"
                    label: t("radio_tab", "Internet Radio")
                    active: activeNav === "radio"
                    onClicked: { activeNav = "radio"; isRightPanelOpen = true }
                }
                NavItem {
                    icon: "assets/fluent3d/nav_tv.png"
                    label: t("tv_tab", "Live TV")
                    active: activeNav === "tv"
                    onClicked: { activeNav = "tv"; isRightPanelOpen = true }
                }
                NavItem {
                    icon: "assets/fluent3d/nav_playlists.png"
                    label: t("playlist_tab", "Playlists")
                    active: activeNav === "playlists"
                    onClicked: { activeNav = "playlists"; isRightPanelOpen = true }
                }
                NavItem {
                    icon: "assets/fluent3d/nav_favorites.png"
                    label: t("favorites_tab", "Favorites")
                    active: activeNav === "favorites"
                    onClicked: { activeNav = "favorites"; isRightPanelOpen = true }
                }
                NavItem {
                    icon: "assets/fluent3d/nav_recent.png"
                    label: t("recently_played", "Recently Played")
                    active: activeNav === "recent"
                    onClicked: { activeNav = "recent"; isRightPanelOpen = true }
                }

                // Divider Line
                Rectangle {
                    width: parent.width - 24
                    height: 1
                    color: "#182e54"
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.topMargin: 8
                    anchors.bottomMargin: 8
                }

                // Secondary Navigation Items (Bottom section)
                NavItem {
                    icon: "assets/fluent3d/nav_equalizer.png"
                    label: t("equalizer", "Equalizer")
                    active: eqVisible
                    onClicked: eqVisible = !eqVisible
                }
                NavItem {
                    icon: "assets/fluent3d/nav_settings.png"
                    label: t("settings", "Settings")
                    active: false
                    onClicked: settingsDialog.open()
                }
                NavItem {
                    icon: "icons/download.svg"
                    label: t("updates", "Updates")
                    active: false
                    badgeText: (app && app.updateStatus === "available") ? "NEW" : ""
                    badgeColor: "#10b981"
                    onClicked: updateDialog.open()
                }
                NavItem {
                    icon: "icons/help.svg"
                    label: t("help", "Help & Docs")
                    active: false
                    onClicked: Qt.openUrlExternally("https://dodatech.com/docs/dodamediaplayer/")
                }
                NavItem {
                    icon: "assets/fluent3d/nav_about.png"
                    label: t("about", "About Doda Media Player")
                    active: false
                    onClicked: aboutDialog.open()
                }
            }
        }

        // ---------------------------------------------------------------------
        // CENTER MAIN VIEWPORT (DYNAMICALLY RESIZES)
        // ---------------------------------------------------------------------
        Rectangle {
            id: centerViewport
            anchors.left: leftNavDrawer.right
            anchors.right: rightStationPanel.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            color: "#070b14"
            clip: true

            // =================================================================
            // A. AUDIO / HOME VIEWPORT (HERO HEADPHONES + NOW PLAYING CARD)
            // =================================================================
            Flickable {
                id: audioHomeView
                anchors.fill: parent
                anchors.margins: 16
                property real availHeight: height
                contentHeight: Math.max(height, centerCol.height)
                visible: (app ? app.isAudioSource : true)
                ScrollBar.vertical: ScrollBar {
                    id: sidebarVScroll
                    policy: ScrollBar.AsNeeded
                    width: 16
                    contentItem: Rectangle {
                        implicitWidth: 12
                        radius: 6
                        color: sidebarVScroll.pressed ? "#38bdf8" : (sidebarVScroll.hovered ? "#60a5fa" : "#4f72a8")
                    }
                    background: Rectangle {
                        implicitWidth: 16
                        radius: 8
                        color: "#16223a"
                    }
                }

                Column {
                    id: centerCol
                    width: parent.width
                    spacing: 16

                    // 1. HERO BANNER CARD (Generous height, 100% complete headphone image, zero distortion)
                    Rectangle {
                        id: heroCard
                        width: parent.width
                        height: Math.round(Math.min(audioHomeView.availHeight - nowPlayingCard.height - centerCol.spacing - 4, width * (576.0 / 1024.0)))
                        radius: 14
                        color: "#050a17"
                        border.color: "#1e355c"
                        border.width: 1
                        clip: true

                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: "#010e43" }
                            GradientStop { position: 0.5; color: "#021652" }
                            GradientStop { position: 1.0; color: "#00237c" }
                        }

                        // Complete 16:9 Image: entirely visible, zero cropping, zero distortion
                        Image {
                            id: heroBannerImg
                            source: "assets/hero_banner.jpg"
                            anchors.fill: parent
                            fillMode: Image.PreserveAspectFit
                            opacity: (visualizerVisible && app && app.playbackState === 1) ? 0.35 : 1.0
                            Behavior on opacity { NumberAnimation { duration: 300 } }
                        }

                        // Complete 16-Mode Audio Visualizer Canvas
                        Canvas {
                            id: visCanvas
                            anchors.fill: parent
                            z: 10
                            visible: visualizerVisible && (app ? app.playbackState === 1 : false)
                            antialiasing: true

                            function poll() {
                                if (!app || app.playbackState !== 1) return
                                var data = (app.visualizerActive) ? app.getSpectrum(app.position) : null
                                var hasSignal = false
                                if (data && data.length > 0) {
                                    for (var k = 0; k < data.length; k++) {
                                        if (data[k] > 0.01) { hasSignal = true; break }
                                    }
                                }
                                if (hasSignal) {
                                    visData = data
                                } else if (app.visualizerActive) {
                                    // Local audio is quiet or silent
                                    visData = [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]
                                } else if (app.currentUrl && (app.currentUrl.indexOf("http://") === 0 || app.currentUrl.indexOf("https://") === 0)) {
                                    // Procedural dynamic audio spectrum for live radio streams
                                    var t = Date.now() * 0.003
                                    var sim = []
                                    for (var i = 0; i < 32; i++) {
                                        var harmonic1 = Math.sin(t * 1.6 + i * 0.4)
                                        var harmonic2 = Math.cos(t * 0.8 - i * 0.25)
                                        var harmonic3 = Math.sin(t * 3.5 + i * 0.7)
                                        var base = 0.2 + 0.35 * Math.abs(harmonic1 * harmonic2) + 0.15 * Math.abs(harmonic3)
                                        var eqFactor = (app.eqGains && app.eqGains.length > 0) ? (app.eqGains[Math.floor(i * 10 / 32)] || 1.0) : 1.0
                                        var v = Math.max(0.03, Math.min(1.0, base * eqFactor))
                                        sim.push(v)
                                    }
                                    visData = sim
                                } else {
                                    visData = [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0]
                                }
                                requestPaint()
                            }

                            function rainbowGrad(ctx, x, y, w, h) {
                                if (w <= 0) w = 1
                                var g = ctx.createLinearGradient(x, y, x + w, y)
                                g.addColorStop(0.0, "#ff006e"); g.addColorStop(0.17, "#8338ec")
                                g.addColorStop(0.33, "#3a86ff"); g.addColorStop(0.5, "#06d6a0")
                                g.addColorStop(0.67, "#ffbe0b"); g.addColorStop(0.83, "#fb5607")
                                g.addColorStop(1.0, "#ff006e")
                                return g
                            }

                            function drawBars(ctx, w, h) {
                                var n = visData.length, gap = 2
                                var barW = Math.max(2, (w * 0.8 - gap * (n - 1)) / n)
                                var totalW = barW * n + gap * (n - 1)
                                var startX = (w - totalW) / 2
                                var grad = rainbowGrad(ctx, startX, 0, totalW, 0)
                                for (var i = 0; i < n; i++) {
                                    var barH = Math.max(2, Math.max(0.02, visData[i]) * h * 0.6)
                                    ctx.fillStyle = grad
                                    ctx.fillRect(startX + i * (barW + gap), h - barH, barW, barH)
                                }
                            }

                            function drawWave(ctx, w, h) {
                                var n = visData.length, step = w / (n - 1), maxH = h * 0.35
                                var grad = rainbowGrad(ctx, 0, 0, w, 0)
                                ctx.beginPath()
                                ctx.moveTo(0, h/2 + (0.5 - visData[0]) * maxH)
                                for (var i = 1; i < n; i++) {
                                    ctx.lineTo(i * step, h/2 + (0.5 - visData[i]) * maxH)
                                }
                                ctx.strokeStyle = grad
                                ctx.lineWidth = 3
                                ctx.stroke()
                                ctx.lineTo(w, h); ctx.lineTo(0, h); ctx.closePath()
                                var fillGrad = ctx.createLinearGradient(0, h/2 - maxH, 0, h)
                                fillGrad.addColorStop(0, "rgba(255,0,110,0.3)")
                                fillGrad.addColorStop(0.5, "rgba(6,214,160,0.15)")
                                fillGrad.addColorStop(1, "rgba(17,17,24,0)")
                                ctx.fillStyle = fillGrad; ctx.fill()
                            }

                            function drawCircle(ctx, w, h) {
                                var cx = w / 2, cy = h / 2, n = visData.length
                                var maxDim = Math.min(w, h)
                                var baseR = maxDim * 0.20   // Hollow inner ring for clear circular DJ geometry
                                var maxBarLen = maxDim * 0.24

                                ctx.save()
                                ctx.translate(cx, cy)

                                // Sleek inner ring baseline
                                ctx.beginPath()
                                ctx.arc(0, 0, baseR, 0, Math.PI * 2)
                                ctx.strokeStyle = "rgba(56, 189, 248, 0.45)"
                                ctx.lineWidth = 2
                                ctx.stroke()

                                // Inner pulsating core
                                var avgSignal = 0
                                for (var k = 0; k < n; k++) avgSignal += visData[k] || 0
                                avgSignal = (n > 0) ? (avgSignal / n) : 0
                                var coreR = Math.max(4, baseR * 0.65 * (0.35 + avgSignal * 0.65))
                                var coreGrad = ctx.createRadialGradient(0, 0, 1, 0, 0, coreR)
                                coreGrad.addColorStop(0, "rgba(56, 189, 248, 0.3)")
                                coreGrad.addColorStop(0.7, "rgba(139, 92, 246, 0.15)")
                                coreGrad.addColorStop(1, "rgba(15, 23, 42, 0)")
                                ctx.fillStyle = coreGrad
                                ctx.beginPath()
                                ctx.arc(0, 0, coreR, 0, Math.PI * 2)
                                ctx.fill()

                                // Radial Equalizer Teeth with Floating Peak Dots
                                for (var i = 0; i < n; i++) {
                                    var angle = i / n * Math.PI * 2 - Math.PI / 2
                                    var val = Math.max(0.04, visData[i])
                                    var barLen = val * maxBarLen
                                    var cosA = Math.cos(angle), sinA = Math.sin(angle)

                                    var x1 = cosA * baseR, y1 = sinA * baseR
                                    var x2 = cosA * (baseR + barLen), y2 = sinA * (baseR + barLen)

                                    // Vibrant radial teeth
                                    var hue = Math.round(i / n * 300 + 180) % 360
                                    ctx.strokeStyle = "hsl(" + hue + ", 100%, 65%)"
                                    ctx.lineWidth = Math.max(2.5, (Math.PI * 2 * baseR / n) * 0.45)
                                    ctx.beginPath()
                                    ctx.moveTo(x1, y1)
                                    ctx.lineTo(x2, y2)
                                    ctx.stroke()

                                    // Floating peak dot
                                    var px = cosA * (baseR + barLen + 5), py = sinA * (baseR + barLen + 5)
                                    ctx.fillStyle = "#ffffff"
                                    ctx.beginPath()
                                    ctx.arc(px, py, 1.8, 0, Math.PI * 2)
                                    ctx.fill()
                                }
                                ctx.restore()
                            }

                            function drawMirror(ctx, w, h) {
                                var n = visData.length, half = Math.floor(n / 2), gap = 2
                                var barW = Math.max(2, (w * 0.8 - gap * half) / half)
                                var cx = w / 2
                                var grad = rainbowGrad(ctx, 0, 0, w, 0)
                                for (var i = 0; i < half; i++) {
                                    var val = Math.max(0.02, visData[i * 2])
                                    var barH = Math.max(2, val * h * 0.6)
                                    ctx.fillStyle = grad
                                    ctx.fillRect(cx - (i + 1) * (barW + gap), h - barH, barW, barH)
                                    ctx.fillRect(cx + i * (barW + gap), h - barH, barW, barH)
                                }
                            }

                            function drawGlow(ctx, w, h) {
                                var n = visData.length, gap = 4
                                var barW = Math.max(4, (w * 0.85 - gap * (n - 1)) / n)
                                var totalW = barW * n + gap * (n - 1)
                                var startX = (w - totalW) / 2
                                var maxH = h * 0.65

                                // 1. Radiant Baseline Floor Glow
                                var floorGrad = ctx.createLinearGradient(0, h - 22, 0, h)
                                floorGrad.addColorStop(0, "rgba(56, 189, 248, 0.45)")
                                floorGrad.addColorStop(1, "rgba(37, 99, 235, 0.0)")
                                ctx.fillStyle = floorGrad
                                ctx.fillRect(0, h - 25, w, 25)

                                // 2. High-Intensity Glowing Neon Bars
                                for (var i = 0; i < n; i++) {
                                    var val = Math.max(0.03, visData[i])
                                    var barH = val * maxH
                                    var x = startX + i * (barW + gap)
                                    var y = h - barH
                                    var hue = Math.round(190 + (i / n) * 130) % 360 // Radiant Cyan to Neon Purple

                                    // Outer diffused bloom halo (wide & soft)
                                    ctx.globalAlpha = 0.18
                                    ctx.fillStyle = "hsl(" + hue + ", 100%, 65%)"
                                    ctx.fillRect(x - 6, y - 8, barW + 12, barH + 8)

                                    // Mid-intensity neon glow
                                    ctx.globalAlpha = 0.45
                                    ctx.fillRect(x - 3, y - 4, barW + 6, barH + 4)

                                    // Inner ultra-bright core (white-hot tip)
                                    ctx.globalAlpha = 1.0
                                    var barGrad = ctx.createLinearGradient(x, y, x, h)
                                    barGrad.addColorStop(0.0, "#ffffff")
                                    barGrad.addColorStop(0.2, "hsl(" + hue + ", 100%, 70%)")
                                    barGrad.addColorStop(0.8, "hsl(" + hue + ", 100%, 50%)")
                                    barGrad.addColorStop(1.0, "rgba(15, 23, 42, 0.8)")
                                    ctx.fillStyle = barGrad
                                    ctx.fillRect(x, y, barW, barH)

                                    // Floating luminous peak orb
                                    ctx.globalAlpha = 0.95
                                    ctx.fillStyle = "#ffffff"
                                    ctx.beginPath()
                                    ctx.arc(x + barW / 2, y - 4, Math.max(2, barW * 0.4), 0, Math.PI * 2)
                                    ctx.fill()
                                }
                                ctx.globalAlpha = 1.0
                            }

                            function drawFire(ctx, w, h) {
                                var n = visData.length, gap = 1
                                var barW = Math.max(3, (w * 0.85 - gap * (n - 1)) / n)
                                var totalW = barW * n + gap * (n - 1)
                                var startX = (w - totalW) / 2
                                for (var i = 0; i < n; i++) {
                                    var val = Math.max(0.02, visData[i])
                                    var barH = Math.max(4, val * h * 0.7)
                                    var x = startX + i * (barW + gap)
                                    var grad = ctx.createLinearGradient(x, h, x, h - barH)
                                    grad.addColorStop(0, "#4a0000")
                                    grad.addColorStop(0.3, "#cc0000")
                                    grad.addColorStop(0.55, "#ff6600")
                                    grad.addColorStop(0.8, "#ffaa00")
                                    grad.addColorStop(1, "#ffee44")
                                    ctx.fillStyle = grad
                                    ctx.beginPath()
                                    ctx.moveTo(x, h)
                                    ctx.lineTo(x + barW, h)
                                    ctx.lineTo(x + barW/2, h - barH)
                                    ctx.closePath()
                                    ctx.fill()
                                }
                            }

                            function drawRings(ctx, w, h) {
                                var cx = w/2, cy = h/2, n = visData.length
                                var numRings = 8, groups = Math.floor(n / numRings)
                                var maxR = Math.min(w, h) * 0.45
                                var colors = ["#ff006e", "#8338ec", "#3a86ff", "#06d6a0", "#ffbe0b", "#fb5607", "#ff006e", "#8338ec"]
                                ctx.lineWidth = 4
                                for (var r = 0; r < numRings; r++) {
                                    var sum = 0
                                    for (var j = 0; j < groups; j++) sum += visData[r * groups + j] || 0
                                    var avg = sum / groups
                                    var radius = maxR * (r + 1) / numRings * (0.25 + avg * 0.75)
                                    ctx.strokeStyle = colors[r % colors.length]
                                    ctx.beginPath()
                                    ctx.arc(cx, cy, Math.max(4, radius), 0, Math.PI * 2)
                                    ctx.stroke()
                                }
                            }

                            function drawBubbles(ctx, w, h) {
                                var n = visData.length, cols = 8, rows = 4
                                var spacingX = w / (cols + 1), spacingY = h / (rows + 1)
                                var maxR = Math.min(spacingX, spacingY) * 0.4
                                for (var i = 0; i < n; i++) {
                                    var val = Math.max(0.02, visData[i])
                                    var row = Math.floor(i / cols), col = i % cols
                                    var x = (col + 1) * spacingX, y = (row + 1) * spacingY
                                    var r = Math.max(2, val * maxR)
                                    var hue = i / n * 360
                                    ctx.fillStyle = "hsl(" + hue + ", 100%, 60%)"
                                    ctx.globalAlpha = 0.8
                                    ctx.beginPath()
                                    ctx.arc(x, y, r, 0, Math.PI * 2)
                                    ctx.fill()
                                    ctx.globalAlpha = 0.3
                                    ctx.fillStyle = "hsl(" + hue + ", 100%, 80%)"
                                    ctx.beginPath()
                                    ctx.arc(x, y, r * 0.6, 0, Math.PI * 2)
                                    ctx.fill()
                                }
                                ctx.globalAlpha = 1.0
                            }

                            function drawVUMeter(ctx, w, h) {
                                var n = visData.length, gap = 2
                                var barW = Math.max(2, (w * 0.8 - gap * (n - 1)) / n)
                                var totalW = barW * n + gap * (n - 1)
                                var startX = (w - totalW) / 2
                                var segs = 8
                                for (var i = 0; i < n; i++) {
                                    var val = Math.max(0.02, visData[i])
                                    var barH = val * h * 0.7
                                    var x = startX + i * (barW + gap)
                                    var segH = Math.max(3, (h * 0.7) / segs)
                                    var lit = Math.ceil(val * segs)
                                    for (var s = 0; s < lit; s++) {
                                        var sy = h - (s + 1) * segH
                                        var ratio = s / segs
                                        if (ratio < 0.5) ctx.fillStyle = "#22c55e"
                                        else if (ratio < 0.75) ctx.fillStyle = "#eab308"
                                        else ctx.fillStyle = "#ef4444"
                                        ctx.fillRect(x, sy, barW, segH - 1)
                                    }
                                }
                            }

                            function drawPinwheel(ctx, w, h) {
                                var cx = w/2, cy = h/2, n = visData.length
                                ctx.save(); ctx.translate(cx, cy)
                                var spokes = 12
                                var groups = Math.floor(n / spokes)
                                for (var s = 0; s < spokes; s++) {
                                    var sum = 0
                                    for (var j = 0; j < groups; j++) sum += visData[s * groups + j] || 0
                                    var avg = sum / groups
                                    var angle = s / spokes * Math.PI * 2 - Math.PI/2
                                    var len = 6 + avg * Math.min(w, h) * 0.4
                                    var hue = (s / spokes * 360 + new Date().getTime() * 0.05) % 360
                                    ctx.strokeStyle = "hsl(" + hue + ", 100%, 60%)"
                                    ctx.lineWidth = 4
                                    ctx.beginPath()
                                    ctx.moveTo(0, 0)
                                    ctx.lineTo(Math.cos(angle) * len, Math.sin(angle) * len)
                                    ctx.stroke()
                                }
                                ctx.restore()
                            }

                            function drawMeteor(ctx, w, h) {
                                var n = visData.length, gap = 1
                                var barW = Math.max(3, (w * 0.85 - gap * (n - 1)) / n)
                                var totalW = barW * n + gap * (n - 1)
                                var startX = (w - totalW) / 2
                                var t = new Date().getTime() * 0.003
                                for (var i = 0; i < n; i++) {
                                    var val = Math.max(0.02, visData[i])
                                    var barH = Math.max(3, val * h * 0.65)
                                    var x = startX + i * (barW + gap)
                                    var y = h - barH
                                    var offset = Math.sin(t + i * 0.5) * 3
                                    var grad = ctx.createLinearGradient(x, y + offset, x + barW, y + offset)
                                    grad.addColorStop(0, "rgba(255, 255, 255, 0)")
                                    grad.addColorStop(0.3, "hsla(" + Math.round(i / n * 360) + ", 100%, 70%, 1.0)")
                                    grad.addColorStop(1, "rgba(255, 255, 255, 0)")
                                    ctx.fillStyle = grad
                                    ctx.fillRect(x, y + offset, barW, barH)
                                    ctx.fillStyle = "hsl(" + (i / n * 360) + ", 100%, 50%)"
                                    ctx.globalAlpha = 0.3
                                    ctx.fillRect(x - 1, y + offset - 1, barW + 2, barH + 2)
                                    ctx.globalAlpha = 1.0
                                }
                            }

                            function drawWaves(ctx, w, h) {
                                var n = visData.length, step = w / (n - 1)
                                var maxH = h * 0.3
                                for (var layer = 0; layer < 3; layer++) {
                                    ctx.beginPath()
                                    var offset = layer * 10
                                    ctx.moveTo(0, h/2 + (0.5 - visData[0]) * maxH * (1 - layer * 0.25) + offset)
                                    for (var i = 1; i < n; i++) {
                                        var v = visData[Math.max(0, Math.min(n - 1, i - layer * 2))] || 0
                                        ctx.lineTo(i * step, h/2 + (0.5 - v) * maxH * (1 - layer * 0.25) + offset)
                                    }
                                    ctx.strokeStyle = "hsla(" + (layer * 120) + ", 100%, 60%, 0.5)"
                                    ctx.lineWidth = 3 - layer
                                    ctx.stroke()
                                }
                            }

                            function drawWater(ctx, w, h) {
                                var n = visData.length, gap = 0
                                var barW = Math.max(4, (w - gap * n) / n)
                                var t = new Date().getTime() * 0.002
                                for (var i = 0; i < n; i++) {
                                    var val = Math.max(0.02, visData[i])
                                    var barH = val * h * 0.6
                                    var x = i * (barW + gap)
                                    var wave = Math.sin(t + i * 0.3) * 5
                                    var grad = ctx.createLinearGradient(x, h - barH + wave, x, h)
                                    grad.addColorStop(0, "hsla(200, 100%, 70%, 1.0)")
                                    grad.addColorStop(1, "hsla(220, 80%, 30%, 1.0)")
                                    ctx.globalAlpha = 0.85
                                    ctx.fillStyle = grad
                                    ctx.beginPath()
                                    ctx.moveTo(x, h)
                                    ctx.lineTo(x, h - barH + wave)
                                    ctx.quadraticCurveTo(x + barW/2, h - barH - 4 + wave, x + barW, h - barH + wave)
                                    ctx.lineTo(x + barW, h)
                                    ctx.closePath()
                                    ctx.fill()
                                }
                                ctx.globalAlpha = 1.0
                            }

                            function drawStairs(ctx, w, h) {
                                var n = visData.length, gap = 1
                                var barW = Math.max(2, (w * 0.8 - gap * (n - 1)) / n)
                                var totalW = barW * n + gap * (n - 1)
                                var startX = (w - totalW) / 2
                                var grad = rainbowGrad(ctx, startX, 0, totalW, 0)
                                for (var i = 0; i < n; i++) {
                                    var val = Math.max(0.02, visData[i])
                                    var segments = Math.ceil(val * 8)
                                    var segH = Math.max(4, (h * 0.5) / 8)
                                    for (var s = 0; s < segments; s++) {
                                        var sy = h - (s + 1) * segH
                                        var sw = barW * (1 - s * 0.1)
                                        var sx = startX + i * (barW + gap) + (barW - sw) / 2
                                        ctx.fillStyle = grad
                                        ctx.globalAlpha = 0.5 + s / segments * 0.5
                                        ctx.fillRect(sx, sy, sw, segH - 1)
                                    }
                                }
                                ctx.globalAlpha = 1.0
                            }

                            function drawOrbit(ctx, w, h) {
                                var cx = w/2, cy = h/2, n = visData.length
                                var t = new Date().getTime() * 0.001
                                for (var i = 0; i < n; i++) {
                                    var val = Math.max(0.02, visData[i])
                                    var angle = i / n * Math.PI * 2 + t * (0.5 + val * 0.5)
                                    var radius = 10 + val * Math.min(w, h) * 0.35
                                    var x = cx + Math.cos(angle) * radius
                                    var y = cy + Math.sin(angle) * radius
                                    var hue = (angle * 180 / Math.PI + t * 20) % 360
                                    ctx.fillStyle = "hsl(" + hue + ", 100%, 60%)"
                                    ctx.globalAlpha = 0.8
                                    ctx.beginPath()
                                    ctx.arc(x, y, 2 + val * 6, 0, Math.PI * 2)
                                    ctx.fill()
                                }
                                ctx.globalAlpha = 1.0
                            }

                            function drawXRay(ctx, w, h) {
                                var n = visData.length, step = w / (n - 1), maxH = h * 0.45
                                ctx.clearRect(0, 0, w, h)
                                for (var i = 0; i < n - 1; i++) {
                                    var v1 = Math.max(0.02, visData[i])
                                    var v2 = Math.max(0.02, visData[i + 1])
                                    var x1 = i * step, x2 = (i + 1) * step
                                    var y1 = h/2 + (0.5 - v1) * maxH
                                    var y2 = h/2 + (0.5 - v2) * maxH
                                    ctx.strokeStyle = "rgba(0, 255, 100, 0.4)"
                                    ctx.lineWidth = 0.5
                                    ctx.beginPath()
                                    ctx.moveTo(x1, y1)
                                    ctx.lineTo(x2, y2)
                                    ctx.stroke()
                                    ctx.strokeStyle = "rgba(0, 200, 255, 0.2)"
                                    ctx.beginPath()
                                    ctx.moveTo(x1, h - y1)
                                    ctx.lineTo(x2, h - y2)
                                    ctx.stroke()
                                }
                                ctx.strokeStyle = "rgba(0, 255, 100, 0.6)"
                                ctx.lineWidth = 2
                                ctx.beginPath()
                                ctx.moveTo(0, h/2 + (0.5 - visData[0]) * maxH)
                                for (var i = 1; i < n; i++) {
                                    ctx.lineTo(i * step, h/2 + (0.5 - visData[i]) * maxH)
                                }
                                ctx.stroke()
                                ctx.fillStyle = "rgba(0, 255, 100, 0.05)"
                                ctx.lineTo(w, h); ctx.lineTo(0, h); ctx.closePath()
                                ctx.fill()
                            }

                            onPaint: {
                                var ctx = getContext("2d")
                                var w = width, h = height
                                if (w <= 0 || h <= 0) return
                                if (!visData || visData.length < 2) return
                                ctx.clearRect(0, 0, w, h)
                                switch (visualizerMode) {
                                    case 0: drawBars(ctx, w, h); break
                                    case 1: drawWave(ctx, w, h); break
                                    case 2: drawCircle(ctx, w, h); break
                                    case 3: drawMirror(ctx, w, h); break
                                    case 4: drawGlow(ctx, w, h); break
                                    case 5: drawFire(ctx, w, h); break
                                    case 6: drawRings(ctx, w, h); break
                                    case 7: drawBubbles(ctx, w, h); break
                                    case 8: drawVUMeter(ctx, w, h); break
                                    case 9: drawPinwheel(ctx, w, h); break
                                    case 10: drawMeteor(ctx, w, h); break
                                    case 11: drawWaves(ctx, w, h); break
                                    case 12: drawWater(ctx, w, h); break
                                    case 13: drawStairs(ctx, w, h); break
                                    case 14: drawOrbit(ctx, w, h); break
                                    case 15: drawXRay(ctx, w, h); break
                                }
                            }
                        }

                        // Interactive Visualizer Mode Pill (Cycles modes / toggles)
                        Rectangle {
                            id: visModePill
                            anchors.top: parent.top
                            anchors.right: parent.right
                            anchors.margins: 12
                            height: 30
                            width: visPillRow.width + 18
                            radius: 15
                            color: Qt.rgba(0.03, 0.07, 0.16, 0.85)
                            border.color: visualizerVisible ? "#38bdf8" : "#1e355c"
                            border.width: 1
                            z: 25

                            Row {
                                id: visPillRow
                                anchors.centerIn: parent
                                spacing: 8

                                Text {
                                    text: "◀"
                                    color: prevMa.containsMouse ? "#ffffff" : "#60a5fa"
                                    font.pixelSize: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    MouseArea {
                                        id: prevMa
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            visualizerVisible = true
                                            visualizerMode = (visualizerMode + 15) % 16
                                            visModeToast.show()
                                        }
                                    }
                                }

                                Item {
                                    width: innerPillRow.width
                                    height: innerPillRow.height
                                    anchors.verticalCenter: parent.verticalCenter

                                    Row {
                                        id: innerPillRow
                                        spacing: 5
                                        anchors.verticalCenter: parent.verticalCenter
                                        Text {
                                            text: "⚡"
                                            font.pixelSize: 11
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: visualizerVisible ? (visModeNames[visualizerMode] || "Visualizer") : "Visualizer Off"
                                            color: visualizerVisible ? "#ffffff" : "#94a3b8"
                                            font.pixelSize: 11
                                            font.bold: true
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (!visualizerVisible) {
                                                visualizerVisible = true
                                            } else {
                                                visualizerMode = (visualizerMode + 1) % 16
                                            }
                                            visModeToast.show()
                                        }
                                    }
                                }

                                Text {
                                    text: "▶"
                                    color: nextMa.containsMouse ? "#ffffff" : "#60a5fa"
                                    font.pixelSize: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    MouseArea {
                                        id: nextMa
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            visualizerVisible = true
                                            visualizerMode = (visualizerMode + 1) % 16
                                            visModeToast.show()
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // 2. AUDIO SPECS & UP NEXT QUEUE HUB (Hybrid Panel)
                    Rectangle {
                        id: nowPlayingCard
                        width: parent.width
                        height: 140
                        radius: 12
                        color: "#0c1424"
                        border.color: "#1e2e4b"
                        border.width: 1
                        clip: true

                        Row {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 16

                            // =========================================================================
                            // LEFT HALF: TECHNICAL AUDIO ENGINE & CODEC SPECS
                            // =========================================================================
                            Item {
                                width: Math.round((parent.width - 33) * 0.52)
                                height: parent.height

                                Column {
                                    anchors.fill: parent
                                    spacing: 8

                                    // Section Header
                                    Row {
                                        spacing: 8
                                        Text {
                                            text: (app && app.isAudioSource && !(app.currentUrl && app.currentUrl.indexOf("http") === 0)) ? "🎛️  AUDIO ENGINE & CODEC SPECS" : "🌐  STREAM & BROADCAST SPECS"
                                            color: "#38bdf8"
                                            font.pixelSize: 11
                                            font.bold: true
                                            font.letterSpacing: 0.5
                                        }
                                        Rectangle {
                                            height: 16; radius: 3; color: "#0369a1"
                                            width: audioTierText.width + 10
                                            anchors.verticalCenter: parent.verticalCenter
                                            Text {
                                                id: audioTierText
                                                text: (app && app.mediaInfo && (app.mediaInfo.audio_codec === "FLAC" || (app.mediaInfo.sample_rate && app.mediaInfo.sample_rate.indexOf("96") >= 0))) ? "HI-RES AUDIO" : "STUDIO STEREO"
                                                color: "#e0f2fe"
                                                font.pixelSize: 9
                                                font.bold: true
                                                anchors.centerIn: parent
                                            }
                                        }
                                    }

                                    // Specs Badges Row
                                    Row {
                                        spacing: 8
                                        // Format & Codec Badge
                                        Rectangle {
                                            height: 24; radius: 5; color: "#16233b"; border.color: "#283e66"
                                            width: codecBadgeText.width + 16
                                            Row {
                                                anchors.centerIn: parent; spacing: 5
                                                Text { text: "🎵"; font.pixelSize: 10 }
                                                Text {
                                                    id: codecBadgeText
                                                    text: (app && app.mediaInfo && app.mediaInfo.audio_codec) ? (app.mediaInfo.audio_codec + " • " + (app.mediaInfo.audio_bitrate || app.currentBitrate)) : (app ? app.currentBitrate : "MP3 • 320 kbps")
                                                    color: "#ffffff"; font.pixelSize: 11; font.bold: true
                                                }
                                            }
                                        }

                                        // Sample Rate & Channels Badge
                                        Rectangle {
                                            height: 24; radius: 5; color: "#16233b"; border.color: "#283e66"
                                            width: sampleRateText.width + 16
                                            Row {
                                                anchors.centerIn: parent; spacing: 5
                                                Text { text: "🎚️"; font.pixelSize: 10 }
                                                Text {
                                                    id: sampleRateText
                                                    text: (app && app.mediaInfo && app.mediaInfo.sample_rate) ? (app.mediaInfo.sample_rate + " • " + (app.mediaInfo.channels || "Stereo 2.0")) : "44.1 kHz • Stereo 2.0"
                                                    color: "#93c5fd"; font.pixelSize: 11
                                                }
                                            }
                                        }

                                        // File Size Badge
                                        Rectangle {
                                            height: 24; radius: 5; color: "#16233b"; border.color: "#283e66"
                                            visible: !!(app && app.mediaInfo && app.mediaInfo.file_size)
                                            width: fileSizeText.width + 14
                                            Row {
                                                anchors.centerIn: parent; spacing: 4
                                                Text { text: "💾"; font.pixelSize: 10 }
                                                Text {
                                                    id: fileSizeText
                                                    text: (app && app.mediaInfo && app.mediaInfo.file_size) ? app.mediaInfo.file_size : ""
                                                    color: "#34d399"; font.pixelSize: 11; font.bold: true
                                                }
                                            }
                                        }
                                    }

                                    // Metadata Info Line with Open Folder Action
                                    Row {
                                        width: parent.width
                                        spacing: 12

                                        Text {
                                            width: parent.width - 120
                                            elide: Text.ElideRight
                                            text: {
                                                var album = (app && app.mediaInfo && app.mediaInfo.album) ? ("💿 Album: " + app.mediaInfo.album) : ""
                                                var year = (app && app.mediaInfo && app.mediaInfo.year) ? (" (" + app.mediaInfo.year + ")") : ""
                                                if (album) return album + year
                                                if (app && app.currentGenre) return "🏷️ Genre: " + app.currentGenre + (app.currentCountry ? " • " + app.currentCountry : "")
                                                return "📁 Local Library Audio File"
                                            }
                                            color: "#94a3b8"
                                            font.pixelSize: 11
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        // Open Folder Button
                                        Rectangle {
                                            height: 26
                                            width: openFolderText.width + 18
                                            radius: 4
                                            color: openFolderMa.containsMouse ? "#1e3a5f" : "#13233a"
                                            border.color: openFolderMa.containsMouse ? "#38bdf8" : "#223854"
                                            anchors.verticalCenter: parent.verticalCenter
                                            Row {
                                                anchors.centerIn: parent
                                                spacing: 4
                                                Text { text: "📂"; font.pixelSize: 10 }
                                                Text {
                                                    id: openFolderText
                                                    text: "Open Folder"
                                                    color: openFolderMa.containsMouse ? "#ffffff" : "#38bdf8"
                                                    font.pixelSize: 10
                                                    font.bold: true
                                                }
                                            }
                                            MouseArea {
                                                id: openFolderMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: if (app) app.openCurrentFolder()
                                            }
                                        }
                                    }
                                }
                            }

                            // =========================================================================
                            // VERTICAL DIVIDER
                            // =========================================================================
                            Rectangle {
                                width: 1
                                height: parent.height - 8
                                anchors.verticalCenter: parent.verticalCenter
                                color: "#1e2e4b"
                            }

                            // =========================================================================
                            // RIGHT HALF: UP NEXT IN QUEUE PREVIEW
                            // =========================================================================
                            Item {
                                width: Math.round((parent.width - 33) * 0.48)
                                height: parent.height

                                Column {
                                    anchors.fill: parent
                                    spacing: 8

                                    // Queue Header with Counter
                                    Row {
                                        width: parent.width
                                        spacing: 8
                                        Text {
                                            text: "⏭️  UP NEXT IN QUEUE"
                                            color: "#a5b4fc"
                                            font.pixelSize: 11
                                            font.bold: true
                                            font.letterSpacing: 0.5
                                        }
                                        Rectangle {
                                            height: 16; radius: 8; color: "#312e81"
                                            width: queueCountText.width + 12
                                            anchors.verticalCenter: parent.verticalCenter
                                            Text {
                                                id: queueCountText
                                                text: (app && app.queueRemainingCount > 0) ? (app.queueRemainingCount + " remaining") : "Queue Ready"
                                                color: "#c7d2fe"
                                                font.pixelSize: 9
                                                font.bold: true
                                                anchors.centerIn: parent
                                            }
                                        }
                                    }

                                    // Up Next Track Card
                                    Rectangle {
                                        width: parent.width
                                        height: 48
                                        radius: 6
                                        color: "#131c30"
                                        border.color: "#1f2d47"

                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: 10
                                            anchors.rightMargin: 10
                                            spacing: 10
                                            anchors.verticalCenter: parent.verticalCenter

                                            Text {
                                                text: "🎵"
                                                font.pixelSize: 14
                                                anchors.verticalCenter: parent.verticalCenter
                                            }

                                            Column {
                                                width: parent.width - 110
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 2

                                                Text {
                                                    width: parent.width
                                                    elide: Text.ElideRight
                                                    text: (app && app.upNextTitle && app.upNextTitle.length > 0) ? app.upNextTitle : "End of Playlist Queue"
                                                    color: (app && app.upNextTitle && app.upNextTitle.length > 0) ? "#ffffff" : "#64748b"
                                                    font.pixelSize: 12
                                                    font.bold: true
                                                }

                                                Text {
                                                    width: parent.width
                                                    elide: Text.ElideRight
                                                    text: (app && app.queueTotalCount > 0) ? ("Queue: Track " + app.queueCurrentIndex + " of " + app.queueTotalCount) : "Add files to playlist or enable repeat"
                                                    color: "#94a3b8"
                                                    font.pixelSize: 10
                                                }
                                            }

                                            // Quick Play Next Button
                                            Rectangle {
                                                width: 76
                                                height: 28
                                                radius: 5
                                                visible: !!(app && app.upNextTitle && app.upNextTitle.length > 0)
                                                color: playNextBtnMa.containsMouse ? "#2563eb" : "#1d4ed8"
                                                anchors.verticalCenter: parent.verticalCenter

                                                Row {
                                                    anchors.centerIn: parent
                                                    spacing: 4
                                                    Text { text: "⏭️"; font.pixelSize: 10 }
                                                    Text { text: "Play"; color: "#ffffff"; font.pixelSize: 11; font.bold: true }
                                                }

                                                MouseArea {
                                                    id: playNextBtnMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: if (app) app.playNext()
                                                }
                                            }

                                            // Add Song button if queue is empty
                                            Rectangle {
                                                width: 76
                                                height: 28
                                                radius: 5
                                                visible: !(app && app.upNextTitle && app.upNextTitle.length > 0)
                                                color: addQueueBtnMa.containsMouse ? "#1e293b" : "#0f172a"
                                                border.color: "#334155"
                                                anchors.verticalCenter: parent.verticalCenter

                                                Row {
                                                    anchors.centerIn: parent
                                                    spacing: 4
                                                    Text { text: "➕"; font.pixelSize: 10 }
                                                    Text { text: "Add"; color: "#94a3b8"; font.pixelSize: 11; font.bold: true }
                                                }

                                                MouseArea {
                                                    id: addQueueBtnMa
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: if (app) app.playlistAddFile()
                                                }
                                            }
                                        }
                                    }

                                    // Quick Queue Status Row
                                    Row {
                                        width: parent.width
                                        spacing: 10
                                        Text {
                                            text: (app && app.playlist && app.playlist.shuffle) ? "🔀 Shuffle On" : "➡️ Sequential"
                                            color: "#64748b"
                                            font.pixelSize: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: "•"
                                            color: "#334155"
                                            font.pixelSize: 10
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Text {
                                            text: "📋 Open Full Playlist"
                                            color: playlistLinkMa.containsMouse ? "#38bdf8" : "#60a5fa"
                                            font.pixelSize: 10
                                            font.underline: true
                                            anchors.verticalCenter: parent.verticalCenter
                                            MouseArea {
                                                id: playlistLinkMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: activeNav = "playlists"
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // =================================================================
            // B. DEDICATED VIDEO PLAYBACK VIEWPORT
            // =================================================================
            Item {
                id: videoViewContainer
                anchors.fill: parent
                visible: (app ? !app.isAudioSource : false)

                VideoOutput {
                    id: videoOutput
                    objectName: "videoOutput"
                    anchors.fill: parent

                    layer.enabled: true
                    layer.effect: MultiEffect {
                        brightness: window.videoBrightness
                        contrast: window.videoContrast
                        saturation: window.videoSaturation
                    }
                }

                // Subtitle Overlay
                Text {
                    id: subtitleLabel
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 30
                    width: parent.width * 0.85
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    color: "#ffffff"
                    font.pixelSize: 22
                    font.bold: true
                    visible: app && app.subtitleVisible
                    z: 10
                    style: Text.Outline
                    styleColor: "#000000"
                }

                // Video Floating Header (Title + Exit Fullscreen)
                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 50
                    color: Qt.rgba(0, 0, 0, 0.75)
                    visible: !pipMode && videoHoverMa.containsMouse

                    Text {
                        anchors.left: parent.left; anchors.leftMargin: 20
                        anchors.verticalCenter: parent.verticalCenter
                        text: (app && app.currentTitle) ? app.currentTitle : ""
                        color: "#ffffff"
                        font.pixelSize: 15
                        font.bold: true
                    }
                }

                // PiP Close / Exit Button
                Rectangle {
                    id: pipCloseBtn
                    anchors.top: parent.top
                    anchors.topMargin: 8
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    width: 26
                    height: 26
                    radius: 5
                    color: pipCloseMa.containsMouse ? "#ef4444" : Qt.rgba(0, 0, 0, 0.65)
                    border.color: "#38bdf8"
                    border.width: 1
                    visible: pipMode
                    z: 100

                    Text {
                        anchors.centerIn: parent
                        color: "#ffffff"
                        font.pixelSize: 13
                        font.bold: true
                        text: "✕"
                    }
                    MouseArea {
                        id: pipCloseMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: togglePip()
                    }
                }

                // PiP click to Play/Pause
                MouseArea {
                    id: pipClickArea
                    anchors.fill: parent
                    visible: pipMode
                    z: 90
                    onClicked: { if (app) app.playPause() }
                }

                MouseArea {
                    id: videoHoverMa
                    anchors.fill: parent
                    hoverEnabled: true
                    visible: !pipMode
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onDoubleClicked: window.toggleFullscreen()
                    onClicked: function(mouse) {
                        if (mouse.button === Qt.RightButton) {
                            videoContextMenu.popup()
                        } else {
                            if (app) app.playPause()
                        }
                    }
                }
            }
        }

        // ---------------------------------------------------------------------
        // RIGHT PANEL: STATIONS / CHANNELS / QUEUE (COLLAPSIBLE)
        // ---------------------------------------------------------------------
        Rectangle {
            id: rightStationPanel
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: (!pipMode && isRightPanelOpen) ? 320 : 0
            visible: !pipMode && isRightPanelOpen
            color: "#0a0f1d"
            border.color: "#152033"
            border.width: isRightPanelOpen ? 1 : 0
            clip: true
            z: 20

            Behavior on width {
                NumberAnimation { duration: 220; easing.type: Easing.InOutQuad }
            }

            Column {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                // Header
                Row {
                    width: parent.width
                    Text {
                        text: (activeNav === "tv") ? "📺 Live TV Channels" :
                              (activeNav === "favorites") ? "⭐ Saved Favorites" :
                              (activeNav === "recent") ? "🕒 Recently Played" :
                              (activeNav === "playlists") ? "📋 Playlists" : "📻 Internet Radio"
                        color: "#ffffff"
                        font.pixelSize: 15
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    // Clear button for Recently Played
                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: clearTxt.width + 14
                        height: 22
                        radius: 4
                        color: "#1e293b"
                        border.color: "#334155"
                        visible: activeNav === "recent" && stationListView.count > 0

                        Text {
                            id: clearTxt
                            anchors.centerIn: parent
                            text: t("clear", "Clear")
                            color: "#94a3b8"
                            font.pixelSize: 10
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { if (app) app.clearRecentItems() }
                        }
                    }
                }

                // Filter Pill Tags (Top, Pop, Rock, Jazz, Classical, News) - visible on radio & home
                Flickable {
                    width: parent.width
                    height: (activeNav === "radio" || activeNav === "home") ? 28 : 0
                    visible: activeNav === "radio" || activeNav === "home"
                    contentWidth: pillRow.width
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Row {
                        id: pillRow
                        spacing: 6

                        Repeater {
                            model: radioCategories
                            Rectangle {
                                height: 26
                                width: pillTxt.width + 16
                                radius: 13
                                color: currentRadioCategory === index ? "#2563eb" : "#131e31"
                                border.color: currentRadioCategory === index ? "#60a5fa" : "#1e2e47"

                                Text {
                                    id: pillTxt
                                    anchors.centerIn: parent
                                    text: modelData
                                    color: currentRadioCategory === index ? "#ffffff" : "#94a3b8"
                                    font.pixelSize: 11
                                    font.bold: true
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        currentRadioCategory = index
                                        if (app && app.streams) {
                                            if (modelData === "Top") {
                                                app.streams.loadTopRadio()
                                            } else {
                                                app.streams.loadRadioByTag(modelData.toLowerCase())
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Station / History / Favorites Cards Scroll List
                ListView {
                    id: stationListView
                    width: parent.width
                    height: parent.height - y - 8
                    clip: true
                    spacing: 8
                    model: (activeNav === "tv") ? (app && app.streams ? app.streams.iptvChannels : []) :
                           (activeNav === "favorites" ? (app && app.streams ? app.streams.favorites : []) :
                           (activeNav === "recent") ? (app ? app.recentItems : []) :
                           (activeNav === "playlists") ? (app && app.playlist ? app.playlist.items : []) :
                           (app && app.streams ? app.streams.radioStations : []))

                    ScrollBar.vertical: ScrollBar {
                        id: rightPanelVScroll
                        policy: ScrollBar.AsNeeded
                        width: 10
                        contentItem: Rectangle {
                            implicitWidth: 6
                            radius: 3
                            color: rightPanelVScroll.pressed ? "#38bdf8" : (rightPanelVScroll.hovered ? "#60a5fa" : "#3b5580")
                        }
                        background: Rectangle {
                            implicitWidth: 10
                            color: "transparent"
                        }
                    }

                    delegate: Rectangle {
                        width: stationListView.width - 8
                        height: 64
                        radius: 8
                        color: stationCardMa.containsMouse ? "#152138" : "#0f172a"

                        property string itemUrl: (function() {
                            if (!modelData) return ""
                            if (typeof modelData === "string") return modelData
                            return modelData.url || ""
                        })()

                        property string itemName: (function() {
                            if (!modelData) return ""
                            if (typeof modelData === "string") {
                                var norm = modelData.replace(/\\/g, "/")
                                var sIdx = norm.lastIndexOf("/")
                                return sIdx >= 0 ? norm.substring(sIdx + 1) : norm
                            }
                            return modelData.name || modelData.url || "Media File"
                        })()

                        property string itemLogo: (function() {
                            if (!modelData || typeof modelData === "string") return "assets/album_good_vibes.png"
                            return (modelData.logo && modelData.logo.length > 0) ? modelData.logo : "assets/album_good_vibes.png"
                        })()

                        property string itemSub: (function() {
                            if (!modelData) return ""
                            if (typeof modelData === "string") return modelData
                            var parts = []
                            if (modelData.genre) parts.push(modelData.genre)
                            if (modelData.category && !modelData.genre) parts.push(modelData.category)
                            if (modelData.country) parts.push(modelData.country)
                            if (modelData.bitrate) parts.push(modelData.bitrate)
                            return parts.length > 0 ? parts.join(" • ") : "Stream"
                        })()

                        border.color: (app && (app.currentUrl === itemUrl || (app.playlist && app.playlist.currentPath() === itemUrl))) ? "#3b82f6" : "#1b2942"
                        border.width: 1

                        MouseArea {
                            id: stationCardMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            z: 0
                            onClicked: {
                                if (app && itemUrl) {
                                    if (itemUrl.indexOf("http") === 0) {
                                        var isVideo = (activeNav === "tv" || (typeof modelData === "object" && (modelData.type === "tv" || modelData.type === "video" || (modelData.category && modelData.category.indexOf("HD") >= 0))))
                                        app.playStream(itemUrl, itemName, isVideo)
                                    } else {
                                        if (activeNav === "playlists") {
                                            app.playlist.setCurrentIndex(index)
                                        }
                                        app.openPath(itemUrl)
                                    }
                                }
                            }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 10
                            z: 1

                            // Station Logo Icon
                            Rectangle {
                                width: 48
                                height: 48
                                radius: 6
                                clip: true
                                color: "#1e293b"

                                Image {
                                    anchors.fill: parent
                                    source: itemLogo
                                    fillMode: Image.PreserveAspectCrop
                                }
                            }

                            // Station Name and Subtext
                            Column {
                                width: parent.width - 150
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 4

                                Text {
                                    text: itemName
                                    color: "#ffffff"
                                    font.pixelSize: 13
                                    font.bold: true
                                    elide: Text.ElideRight
                                    width: parent.width
                                }

                                Text {
                                    text: itemSub
                                    color: "#94a3b8"
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                    width: parent.width
                                }
                            }

                            // Quick Play, Add, and Favorite Buttons
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6
                                z: 2

                                // Circular Play Button with Blue Glow
                                Rectangle {
                                    width: 32; height: 32; radius: 16
                                    color: "#2563eb"
                                    border.color: "#60a5fa"
                                    border.width: 1

                                    Text {
                                        anchors.centerIn: parent
                                        text: (app && (app.currentUrl === itemUrl || (app.playlist && app.playlist.currentPath() === itemUrl)) && app.playbackState === 1) ? "⏸" : "▶"
                                        color: "#ffffff"
                                        font.pixelSize: 12
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (app && itemUrl) {
                                                if (app.currentUrl === itemUrl || (app.playlist && app.playlist.currentPath() === itemUrl)) {
                                                    app.playPause()
                                                } else if (itemUrl.indexOf("http") === 0) {
                                                    var isVideo = (activeNav === "tv" || (typeof modelData === "object" && (modelData.type === "tv" || (modelData.category && modelData.category.indexOf("HD") >= 0))))
                                                    app.playStream(itemUrl, itemName, isVideo)
                                                } else {
                                                    if (activeNav === "playlists") app.playlist.setCurrentIndex(index)
                                                    app.openPath(itemUrl)
                                                }
                                            }
                                        }
                                    }
                                }

                                // Add to Queue
                                Rectangle {
                                    width: 24; height: 24; radius: 12
                                    color: "#1e293b"
                                    Text { anchors.centerIn: parent; text: "➕"; color: "#94a3b8"; font.pixelSize: 10 }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: { if (app && itemUrl) app.playlist.add(itemUrl) }
                                    }
                                }

                                // Favorite Star
                                Rectangle {
                                    width: 24; height: 24; radius: 12
                                    color: "#1e293b"
                                    visible: activeNav !== "playlists"
                                    Text {
                                        anchors.centerIn: parent
                                        text: (app && app.streams && app.streams.isFavorite(itemUrl)) ? "⭐" : "☆"
                                        color: "#eab308"
                                        font.pixelSize: 12
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (app && app.streams && itemUrl) {
                                                app.streams.toggleFavorite(itemName, itemUrl, (typeof modelData === "object" ? modelData.type : "radio"), (typeof modelData === "object" ? modelData.genre : ""))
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
    }

    // -------------------------------------------------------------------------
    // 3. BOTTOM PERSISTENT PLAYBACK BAR
    // -------------------------------------------------------------------------
    Rectangle {
        id: bottomBar
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: pipMode ? 0 : 80
        visible: !pipMode
        color: "#080e1b"
        border.color: "#152033"
        border.width: 1
        z: 40

        // Top Edge Interactive Seek Progress Bar (Click or drag anywhere across the bar)
        Rectangle {
            id: bottomProgressTrack
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: seekHoverMa.containsMouse ? 6 : 3
            color: "#1e293b"
            z: 50
            Behavior on height { NumberAnimation { duration: 120 } }

            Rectangle {
                id: bottomProgressFill
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: (app && app.duration > 0) ? Math.min(parent.width, Math.max(0, parent.width * (app.position / app.duration))) : 0
                color: "#38bdf8"
            }

            MouseArea {
                id: seekHoverMa
                anchors.fill: parent
                anchors.topMargin: -4
                anchors.bottomMargin: -6
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: function(mouse) {
                    if (pressed && app && app.duration > 0) {
                        var ratio = Math.max(0, Math.min(1.0, mouse.x / width))
                        app.position = Math.round(ratio * app.duration)
                    }
                }
                onClicked: function(mouse) {
                    if (app && app.duration > 0) {
                        var ratio = Math.max(0, Math.min(1.0, mouse.x / width))
                        app.position = Math.round(ratio * app.duration)
                    }
                }
            }
        }

        Item {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16

            // Left Section: Album Art Thumbnail + Track Metadata + Heart
            Row {
                anchors.left: parent.left
                width: 260
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                Rectangle {
                    width: 52
                    height: 52
                    radius: 8
                    clip: true
                    color: "#162035"

                    Image {
                        anchors.fill: parent
                        source: (app && app.currentLogo && app.currentLogo.length > 0) ? app.currentLogo : "assets/album_good_vibes.png"
                        fillMode: Image.PreserveAspectCrop
                    }
                }

                Column {
                    width: parent.width - 100
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3

                    Text {
                        text: (app && app.currentTitle && app.currentTitle.length > 0) ? app.currentTitle : t("no_media", "No Media Playing")
                        color: "#ffffff"
                        font.pixelSize: 13
                        font.bold: true
                        elide: Text.ElideRight
                        width: parent.width
                    }

                    Row {
                        spacing: 6
                        width: parent.width
                        Text {
                            text: (app && app.currentArtist && app.currentArtist.length > 0) ? app.currentArtist : t("ready_to_play", "Ready to Play")
                            color: "#94a3b8"
                            font.pixelSize: 11
                            elide: Text.ElideRight
                            width: Math.min(implicitWidth, parent.width - 70)
                        }
                        Text {
                            text: (app && app.duration > 0) ? ("• " + formatTime(app.position) + " / " + formatTime(app.duration)) : ""
                            color: "#38bdf8"
                            font.pixelSize: 10
                            visible: !!(app && app.duration > 0)
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: (app && app.isCurrentFavorite) ? "❤️" : "🤍"
                    font.pixelSize: 16
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (app) app.toggleCurrentFavorite() }
                    }
                }
            }

            // Center Section: Primary Playback Controls (with Blue Glowing Play Button)
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                spacing: 16

                // Shuffle
                Image {
                    source: "icons/shuffle.svg"
                    width: 20; height: 20
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: (app && app.playlist && app.playlist.shuffle) ? 1.0 : 0.6
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (app && app.playlist) {
                                app.playlist.shuffle = !app.playlist.shuffle
                                visModeToast.show(app.playlist.shuffle ? "Shuffle: On" : "Shuffle: Off")
                            }
                        }
                    }
                }

                // Previous
                Image {
                    source: "icons/previous.svg"
                    width: 22; height: 22
                    anchors.verticalCenter: parent.verticalCenter
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (app) app.playPrevious() }
                    }
                }

                // Seek Backward 10s (Rewind)
                Image {
                    source: "icons/rewind.svg"
                    width: 18; height: 18
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: 0.75
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (app) app.position = Math.max(0, app.position - 10000) }
                    }
                }

                // PRIMARY IDENTITY: BIG GLOWING CIRCULAR BLUE PLAY/PAUSE BUTTON
                Rectangle {
                    id: mainPlayButton
                    width: 54
                    height: 54
                    radius: 27
                    color: "#1d4ed8"
                    border.color: "#38bdf8"
                    border.width: 2
                    anchors.verticalCenter: parent.verticalCenter

                    // Subtle cyan glow ring
                    Rectangle {
                        anchors.centerIn: parent
                        width: 60
                        height: 60
                        radius: 30
                        color: "transparent"
                        border.color: "#38bdf8"
                        border.width: 1
                        opacity: 0.4
                    }

                    Image {
                        source: (app && app.playbackState === 1) ? "icons/pause.svg" : "icons/play.svg"
                        width: 22
                        height: 22
                        anchors.centerIn: parent
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (app) app.playPause() }
                    }
                }

                // Seek Forward 10s (Forward)
                Image {
                    source: "icons/forward.svg"
                    width: 18; height: 18
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: 0.75
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (app) app.position = Math.min(app.duration, app.position + 10000) }
                    }
                }

                // Next
                Image {
                    source: "icons/next.svg"
                    width: 22; height: 22
                    anchors.verticalCenter: parent.verticalCenter
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (app) app.playNext() }
                    }
                }

                // Repeat
                Image {
                    source: "icons/repeat.svg"
                    width: 20; height: 20
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: (app && app.playlist && app.playlist.repeatMode > 0) ? 1.0 : 0.6
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (app && app.playlist) {
                                app.playlist.repeatMode = (app.playlist.repeatMode + 1) % 3
                                var rNames = ["Repeat: Off", "Repeat: One", "Repeat: All"]
                                visModeToast.show(rNames[app.playlist.repeatMode])
                            }
                        }
                    }
                }
            }

            // Right Section: Volume + Visualizer + EQ + Subtitles + Speed + Media Info + Fullscreen + PiP
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                // Volume Icon + Slider
                Image {
                    source: (app && app.muted) ? "icons/mute.svg" : "icons/volume.svg"
                    width: 18; height: 18
                    anchors.verticalCenter: parent.verticalCenter
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { if (app) app.muted = !app.muted }
                    }
                }

                Slider {
                    id: volSlider
                    width: 90
                    anchors.verticalCenter: parent.verticalCenter
                    from: 0.0
                    to: 1.0
                    value: app ? app.volume : 0.5
                    onMoved: { if (app) app.volume = value }
                    Binding on value {
                        value: app ? app.volume : 0.5
                        when: !volSlider.pressed
                    }
                }

                // Audio Visualizer Toggle / Mode Switcher
                Rectangle {
                    width: 30
                    height: 28
                    radius: 5
                    color: visBarBtnMa.containsMouse ? "#1e2f4a" : "transparent"
                    border.color: (visualizerVisible && app && app.playbackState === 1) ? "#38bdf8" : (visBarBtnMa.containsMouse ? "#2563eb" : "transparent")
                    anchors.verticalCenter: parent.verticalCenter

                    Image {
                        source: "icons/visualizer.svg"
                        width: 18; height: 18
                        anchors.centerIn: parent
                        opacity: visualizerVisible ? 1.0 : 0.5
                    }

                    MouseArea {
                        id: visBarBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!visualizerVisible) {
                                visualizerVisible = true
                            } else {
                                visualizerMode = (visualizerMode + 1) % 16
                            }
                            visModeToast.show()
                        }
                    }
                }

                // Equalizer Toggle
                Image {
                    source: "icons/equalizer.svg"
                    width: 20; height: 20
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: eqVisible ? 1.0 : 0.6
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: eqVisible = !eqVisible
                    }
                }

                // Subtitles Toggle
                Image {
                    source: "icons/subtitles.svg"
                    width: 20; height: 20
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: (app && app.subtitleVisible) ? 1.0 : 0.6
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (app) {
                                app.setSubtitleVisible(!app.subtitleVisible)
                                visModeToast.show(app.subtitleVisible ? "Subtitles: On" : "Subtitles: Off")
                            }
                        }
                    }
                }

                // Playback Speed
                Rectangle {
                    width: 44
                    height: 24
                    radius: 4
                    color: "#131f33"
                    border.color: "#243754"
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.centerIn: parent
                        text: playbackSpeed.toFixed(2).replace(/\.?0+$/, "") + "x"
                        color: "#38bdf8"
                        font.pixelSize: 11
                        font.bold: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: cycleSpeed()
                    }
                }

                // Media Info Toggle
                Rectangle {
                    width: 28
                    height: 24
                    radius: 4
                    color: mediaInfoVisible ? "#2563eb" : (infoBarBtnMa.containsMouse ? "#1e2f4a" : "#131f33")
                    border.color: mediaInfoVisible ? "#60a5fa" : (infoBarBtnMa.containsMouse ? "#3b82f6" : "#243754")
                    anchors.verticalCenter: parent.verticalCenter

                    Image {
                        source: "icons/info.svg"
                        width: 14; height: 14
                        anchors.centerIn: parent
                        opacity: mediaInfoVisible ? 1.0 : 0.7
                    }

                    MouseArea {
                        id: infoBarBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mediaInfoVisible = !mediaInfoVisible
                    }
                }

                // Fullscreen Toggle
                Image {
                    source: "icons/fullscreen.svg"
                    width: 18; height: 18
                    anchors.verticalCenter: parent.verticalCenter
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: window.toggleFullscreen()
                    }
                }

                // Picture-in-Picture Toggle
                Rectangle {
                    width: 32
                    height: 24
                    radius: 4
                    color: pipMode ? "#2563eb" : (pipBarBtnMa.containsMouse ? "#1e2f4a" : "#131f33")
                    border.color: pipMode ? "#60a5fa" : (pipBarBtnMa.containsMouse ? "#3b82f6" : "#243754")
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.centerIn: parent
                        text: "PiP"
                        color: pipMode ? "#ffffff" : "#94a3b8"
                        font.pixelSize: 10
                        font.bold: true
                    }

                    MouseArea {
                        id: pipBarBtnMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: togglePip()
                    }
                }
            }
        }
    }

    // =========================================================================
    // NAVIGATION ITEM COMPONENT FOR LEFT DRAWER
    // =========================================================================
    component NavItem: Rectangle {
        id: navItemRoot
        property string icon: ""
        property string label: ""
        property bool active: false
        property string badgeText: ""
        property color badgeColor: "#10b981"
        signal clicked()

        width: parent.width - 12
        height: 40
        radius: 20
        anchors.horizontalCenter: parent.horizontalCenter

        // Glowing horizontal blue gradient for active item (as in ChatGPT mockup); frosted glass on hover
        color: active ? "#0066ee" : (itemMa.containsMouse ? Qt.rgba(0, 132, 255, 0.16) : "transparent")
        border.color: active ? "#60cdff" : (itemMa.containsMouse ? Qt.rgba(56, 189, 248, 0.4) : "transparent")
        border.width: 1

        gradient: active ? activePillGrad : null

        Gradient {
            id: activePillGrad
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "#0084ff" }
            GradientStop { position: 1.0; color: "#004fd6" }
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: 12
            spacing: 12

            Image {
                source: (icon.indexOf("/") >= 0 || icon.indexOf(".") < 0) ? icon : ("icons/" + icon)
                width: 24
                height: 24
                fillMode: Image.PreserveAspectFit
                mipmap: true
                sourceSize: Qt.size(48, 48)
                anchors.verticalCenter: parent.verticalCenter
                opacity: navItemRoot.active ? 1.0 : (itemMa.containsMouse ? 1.0 : 0.95)
            }

            Text {
                text: navItemRoot.label
                color: navItemRoot.active ? "#ffffff" : (itemMa.containsMouse ? "#ffffff" : "#f1f5f9")
                font.pixelSize: 13
                font.weight: navItemRoot.active ? Font.DemiBold : Font.Medium
                font.letterSpacing: 0.2
                renderType: Text.NativeRendering
                anchors.verticalCenter: parent.verticalCenter
            }

            Rectangle {
                visible: navItemRoot.badgeText.length > 0
                height: 16
                radius: 8
                color: navItemRoot.badgeColor
                anchors.verticalCenter: parent.verticalCenter
                width: badgeTextLbl.width + 10

                Text {
                    id: badgeTextLbl
                    anchors.centerIn: parent
                    text: navItemRoot.badgeText
                    color: "#ffffff"
                    font.pixelSize: 9
                    font.bold: true
                }
            }
        }

        MouseArea {
            id: itemMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: navItemRoot.clicked()
        }
    }

    // =========================================================================
    // ROUND ACTION BUTTON COMPONENT
    // =========================================================================
    component RoundActionBtn: Rectangle {
        property string text: ""
        property string tooltip: ""
        signal clicked()

        width: 34
        height: 34
        radius: 17
        color: btnMa.containsMouse ? "#1e2e4b" : "#131f35"
        border.color: btnMa.containsMouse ? "#38bdf8" : "#223556"
        border.width: 1

        Text {
            anchors.centerIn: parent
            text: parent.text
            font.pixelSize: 13
        }

        MouseArea {
            id: btnMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }
    }

    // =========================================================================
    // FULL DESKTOP MENU (ACCESSIBLE VIA ☰ MENU BUTTON)
    // =========================================================================
    Menu {
        id: globalMenu

        Menu {
            title: t("file", "File")
            MenuItem { text: t("open_file", "Open File...") + "         O"; onTriggered: if (app) app.openFile() }
            MenuItem { text: t("open_url", "Open URL...") + "         Ctrl+U"; onTriggered: openUrlDialog.open() }
            MenuItem { text: t("free_streams", "Free Streams (Radio & TV)...") + "  L"; onTriggered: { isRightPanelOpen = true; activeNav = "radio" } }
            MenuItem { text: t("new_playlist", "New Playlist..."); onTriggered: { if (app) app.createNewPlaylist(); isRightPanelOpen = true; activeNav = "playlists" } }
            MenuItem { text: t("add_playlist", "Add to Playlist..."); onTriggered: if (app) app.playlistAddFile() }
            MenuSeparator {}
            MenuItem { text: t("save_playlist", "Save Playlist"); onTriggered: if (app) app.savePlaylist() }
            MenuItem { text: t("load_playlist", "Load Playlist"); onTriggered: if (app) app.loadPlaylist() }
            MenuSeparator {}
            MenuItem { text: t("open_subtitles", "Open Subtitle File..."); onTriggered: if (app) app.openSubtitleFile() }
            MenuSeparator {}
            Menu {
                title: t("download", "Download")
                enabled: app && app.currentUrl && app.currentUrl.length > 0
                MenuItem { text: t("download_mp4", "Download MP4 (Video)"); onTriggered: if (app) app.downloadCurrentMedia("mp4") }
                MenuItem { text: t("download_mp3", "Download MP3 (Audio)"); onTriggered: if (app) app.downloadCurrentMedia("mp3") }
            }
            MenuSeparator {}
            MenuItem { text: t("quit", "Quit") + "                Ctrl+Q"; onTriggered: Qt.quit() }
        }

        Menu {
            title: t("playback", "Playback")
            MenuItem { text: t("play_pause", "Play/Pause") + "          Space"; onTriggered: if (app) app.playPause() }
            MenuItem { text: t("mute_unmute", "Mute/Unmute") + "            M"; onTriggered: if (app) app.muted = !app.muted }
            MenuItem { text: t("previous", "Previous Track") + "             P"; onTriggered: if (app) app.playPrevious() }
            MenuItem { text: t("next", "Next Track") + "                 N"; onTriggered: if (app) app.playNext() }
            MenuSeparator {}
            Menu {
                id: speedSubMenu
                title: t("speed", "Speed") + "                 Z"
                Repeater {
                    model: speedPresets
                    MenuItem {
                        text: modelData.toFixed(2).replace(/\.?0+$/, "") + "x"
                        checkable: true
                        checked: playbackSpeed === modelData
                        onTriggered: {
                            playbackSpeed = modelData
                            if (app) app.playbackRate = playbackSpeed
                            visModeToast.show("Speed: " + playbackSpeed.toFixed(2).replace(/\.?0+$/, "") + "x")
                        }
                    }
                }
            }
            MenuSeparator {}
            MenuItem {
                text: (app && app.recorder && app.recorder.isRecording) ?
                    (t("stop_recording", "Stop Recording") + " (" + app.recorder.durationFormatted + ")   Ctrl+R") :
                    (t("record_stream", "Record Stream / Audio") + "        Ctrl+R")
                onTriggered: if (app) app.toggleRecording()
            }
            MenuItem { text: t("open_recordings", "Open Recordings Folder..."); onTriggered: if (app && app.recorder) app.recorder.openRecordingFolder() }
        }

        Menu {
            title: t("audio", "Audio")
            MenuItem { text: t("volume_up", "Volume Up (+10%)") + "     Up"; onTriggered: if (app) app.volume = Math.min(1.0, app.volume + 0.1) }
            MenuItem { text: t("volume_down", "Volume Down (-10%)") + "   Down"; onTriggered: if (app) app.volume = Math.max(0.0, app.volume - 0.1) }
            MenuItem { text: t("reset_volume", "Reset Volume (100%)"); onTriggered: if (app) app.volume = 1.0 }
            MenuSeparator {}
            MenuItem {
                id: miEq
                text: t("equalizer", "Equalizer") + "            E"
                checkable: true
                checked: eqVisible
                onTriggered: eqVisible = !eqVisible
                Binding on checked { value: eqVisible }
            }
            MenuItem {
                id: miVis
                text: t("visualizer_on", "Visualizer On/Off") + "       H"
                checkable: true
                checked: visualizerVisible
                onTriggered: { visualizerVisible = !visualizerVisible; visModeToast.show() }
                Binding on checked { value: visualizerVisible }
            }
            Menu {
                id: visualizerSubMenu
                title: t("visualizer_mode", "Visualizer Mode") + "        V"
                Instantiator {
                    model: visModeNames
                    onObjectAdded: function(index, object) { visualizerSubMenu.insertItem(index, object) }
                    onObjectRemoved: function(index, object) { visualizerSubMenu.removeItem(object) }
                    delegate: MenuItem {
                        text: modelData
                        checkable: true
                        checked: visualizerMode === index
                        onTriggered: { visualizerVisible = true; visualizerMode = index; visModeToast.show() }
                    }
                }
            }
        }

        Menu {
            title: t("view", "View")
            MenuItem { text: t("fullscreen", "Fullscreen") + "             F"; onTriggered: window.toggleFullscreen() }
            MenuItem {
                text: t("always_on_top", "Always on Top")
                checkable: true
                checked: alwaysOnTop
                onTriggered: toggleAlwaysOnTop()
                Binding on checked { value: alwaysOnTop }
            }
            MenuItem {
                text: t("pip", "Picture-in-Picture") + "        Ctrl+P"
                checkable: true
                checked: pipMode
                onTriggered: togglePip()
                Binding on checked { value: pipMode }
            }
            MenuItem {
                id: miMediaInfo
                text: t("media_info", "Media Info") + "            I"
                checkable: true
                checked: mediaInfoVisible
                onTriggered: mediaInfoVisible = !mediaInfoVisible
                Binding on checked { value: mediaInfoVisible }
            }
            MenuItem {
                text: t("subtitles", "Subtitles") + "               Y"
                checkable: true
                checked: app ? app.subtitleVisible : false
                onTriggered: {
                    if (app) {
                        app.setSubtitleVisible(!app.subtitleVisible)
                        visModeToast.show(app.subtitleVisible ? "Subtitles: On" : "Subtitles: Off")
                    }
                }
            }
        }

        Menu {
            title: t("tools", "Tools")
            MenuItem { text: t("settings", "Settings") + "...        Ctrl+T"; onTriggered: settingsDialog.open() }
        }

        Menu {
            title: t("help", "Help")
            MenuItem { text: t("check_for_updates", "Check for Updates..."); onTriggered: updateDialog.open() }
            MenuItem { text: t("documentation", "Documentation"); onTriggered: Qt.openUrlExternally("https://dodatech.com/docs/dodamediaplayer/") }
            MenuItem { text: t("donate", "Donate"); onTriggered: Qt.openUrlExternally("https://dodatech.com/donate/") }
            MenuSeparator {}
            MenuItem { text: t("about", "About"); onTriggered: aboutDialog.open() }
        }
    }

    // =========================================================================
    // RIGHT-CLICK VIDEO CONTEXT MENU
    // =========================================================================
    Menu {
        id: videoContextMenu
        MenuItem { text: t("play_pause", "Play / Pause") + "        Space"; onTriggered: if (app) app.playPause() }
        MenuItem { text: t("mute_unmute", "Mute / Unmute") + "          M"; onTriggered: if (app) app.muted = !app.muted }
        MenuSeparator {}
        MenuItem { text: t("previous", "Previous Track") + "             P"; onTriggered: if (app) app.playPrevious() }
        MenuItem { text: t("next", "Next Track") + "                 N"; onTriggered: if (app) app.playNext() }
        MenuSeparator {}
        MenuItem { text: t("open_file", "Open File...") + "              O"; onTriggered: if (app) app.openFile() }
        MenuItem { text: t("fullscreen", "Fullscreen") + "                  F"; onTriggered: window.toggleFullscreen() }
        MenuItem { text: t("pip", "Picture-in-Picture") + "             Ctrl+P"; onTriggered: togglePip() }
        MenuItem { text: t("visualizer_mode", "Visualizer Mode") + "        V"; onTriggered: { visualizerVisible = true; visualizerMode = (visualizerMode + 1) % 16; visModeToast.show() } }
        MenuItem {
            text: t("subtitles", "Subtitles Toggle") + "            Y"
            onTriggered: {
                if (app) {
                    app.setSubtitleVisible(!app.subtitleVisible)
                    visModeToast.show(app.subtitleVisible ? "Subtitles: On" : "Subtitles: Off")
                }
            }
        }
        MenuSeparator {}
        Menu {
            title: t("download", "Download")
            enabled: app && app.currentUrl && app.currentUrl.length > 0
            MenuItem { text: t("download_mp4", "Download MP4 (Video)"); onTriggered: if (app) app.downloadCurrentMedia("mp4") }
            MenuItem { text: t("download_mp3", "Download MP3 (Audio)"); onTriggered: if (app) app.downloadCurrentMedia("mp3") }
        }
        MenuSeparator {}
        MenuItem { text: t("media_info", "Media Info") + "                 I"; onTriggered: mediaInfoVisible = !mediaInfoVisible }
        MenuItem { text: t("quit", "Quit") + "                     Ctrl+Q"; onTriggered: Qt.quit() }
    }

    // =========================================================================
    // EQUALIZER OVERLAY PANEL
    // =========================================================================
    Rectangle {
        id: eqPanel
        visible: eqVisible
        anchors.bottom: bottomBar.top
        anchors.bottomMargin: 10
        anchors.right: parent.right
        anchors.rightMargin: 20
        width: 380
        height: 240
        radius: 12
        color: "#0f172a"
        border.color: "#38bdf8"
        border.width: 1
        z: 60

        Column {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            Row {
                width: parent.width
                Text {
                    text: "🎚️ " + t("equalizer", "Equalizer (10 Bands)")
                    color: "#ffffff"
                    font.bold: true
                    font.pixelSize: 14
                    anchors.verticalCenter: parent.verticalCenter
                }
                Item { Layout.fillWidth: true; width: 10 }
                Text {
                    text: "✕"
                    color: "#94a3b8"
                    font.pixelSize: 14
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: eqVisible = false
                    }
                }
            }

            // Presets Row + Reset Button
            Row {
                spacing: 10
                Text { text: "Preset:"; color: "#94a3b8"; font.pixelSize: 11; anchors.verticalCenter: parent.verticalCenter }
                ComboBox {
                    id: eqPresetCombo
                    width: 140
                    height: 26
                    model: eqPresetNames
                    onActivated: function(index) {
                        if (app) {
                            app.applyEqPreset(index)
                            syncEqGains()
                        }
                    }
                }

                Rectangle {
                    width: 54
                    height: 26
                    radius: 4
                    color: resetEqMa.containsMouse ? "#2563eb" : "#1e293b"
                    border.color: "#38bdf8"
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: t("reset", "Reset")
                        color: "#ffffff"
                        font.pixelSize: 11
                        font.bold: true
                    }

                    MouseArea {
                        id: resetEqMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (app) {
                                app.resetEq()
                                syncEqGains()
                                eqPresetCombo.currentIndex = 0
                            }
                        }
                    }
                }
            }

            // 10 Frequency Sliders with Reactive Gains & dB Display
            Row {
                width: parent.width
                height: 130
                spacing: 6

                Repeater {
                    model: ["32", "64", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
                    Column {
                        width: (parent.width - 54) / 10
                        height: parent.height
                        spacing: 4

                        Slider {
                            id: eqBandSlider
                            orientation: Qt.Vertical
                            height: 85
                            anchors.horizontalCenter: parent.horizontalCenter
                            from: 0.0
                            to: 4.0
                            value: (eqGains && eqGains[index] !== undefined) ? eqGains[index] : 1.0
                            onMoved: {
                                var newGains = eqGains.slice(0)
                                newGains[index] = value
                                eqGains = newGains
                                if (app) app.setEqGain(index, value)
                            }
                            Binding on value {
                                value: (eqGains && eqGains[index] !== undefined) ? eqGains[index] : 1.0
                                when: !eqBandSlider.pressed
                            }
                        }

                        Text {
                            text: modelData + "\n" + (eqGains && eqGains[index] !== undefined ? ((Math.round((eqGains[index] - 1.0) * 12) >= 0 ? "+" : "") + Math.round((eqGains[index] - 1.0) * 12) + "dB") : "0dB")
                            color: "#94a3b8"
                            font.pixelSize: 8
                            horizontalAlignment: Text.AlignHCenter
                            anchors.horizontalCenter: parent.horizontalCenter
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // MEDIA INFO OVERLAY PANEL
    // =========================================================================
    Rectangle {
        id: mediaInfoPanel
        visible: mediaInfoVisible
        anchors.bottom: bottomBar.top
        anchors.bottomMargin: 10
        anchors.right: parent.right
        anchors.rightMargin: 20
        width: 380
        height: 270
        radius: 12
        color: "#0a101f"
        border.color: "#38bdf8"
        border.width: 1.5
        z: 999
        clip: true

        Column {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 8

            // Header row with title and close button
            Row {
                width: parent.width
                Text {
                    text: "ℹ️  " + t("media_info", "Media Information")
                    color: "#38bdf8"
                    font.pixelSize: 13
                    font.bold: true
                    width: parent.width - 24
                    elide: Text.ElideRight
                }
                Text {
                    text: "✕"
                    color: "#94a3b8"
                    font.pixelSize: 13
                    font.bold: true
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mediaInfoVisible = false
                    }
                }
            }

            Rectangle { width: parent.width; height: 1; color: "#1e293b" }

            // Metadata Grid / Rows
            Grid {
                columns: 2
                rowSpacing: 6
                columnSpacing: 12
                width: parent.width

                Text { text: t("info_file", "File") + ":"; color: "#64748b"; font.pixelSize: 11; width: 85 }
                Text {
                    text: (app && app.mediaInfo && app.mediaInfo.filename) ? app.mediaInfo.filename : (app && app.currentTitle ? app.currentTitle : "—")
                    color: "#f8fafc"; font.pixelSize: 11; font.bold: true; elide: Text.ElideMiddle; width: 250
                }

                Text { text: t("info_format", "Format") + ":"; color: "#64748b"; font.pixelSize: 11; width: 85 }
                Text {
                    text: (app && app.mediaInfo && app.mediaInfo.format) ? app.mediaInfo.format : (app && app.isAudioSource ? "Audio Stream" : "Video / Stream")
                    color: "#38bdf8"; font.pixelSize: 11; width: 250
                }

                Text { text: t("info_resolution", "Resolution") + ":"; color: "#64748b"; font.pixelSize: 11; width: 85 }
                Text {
                    text: (app && app.mediaInfo && app.mediaInfo.resolution) ? (app.mediaInfo.resolution + " @" + (app.mediaInfo.frame_rate || "—") + " fps") : "—"
                    color: "#f8fafc"; font.pixelSize: 11; width: 250
                }

                Text { text: t("info_vcodec", "Video Codec") + ":"; color: "#64748b"; font.pixelSize: 11; width: 85 }
                Text {
                    text: (app && app.mediaInfo && app.mediaInfo.video_codec) ? (app.mediaInfo.video_codec + (app.mediaInfo.video_bitrate ? " (" + app.mediaInfo.video_bitrate + ")" : "")) : "—"
                    color: "#f8fafc"; font.pixelSize: 11; width: 250
                }

                Text { text: t("info_acodec", "Audio Codec") + ":"; color: "#64748b"; font.pixelSize: 11; width: 85 }
                Text {
                    text: (app && app.mediaInfo && app.mediaInfo.audio_codec) ? (app.mediaInfo.audio_codec + " (" + (app.mediaInfo.channels || "Stereo") + ")") : (app && app.isAudioSource ? "Audio Stream" : "—")
                    color: "#f8fafc"; font.pixelSize: 11; width: 250
                }

                Text { text: t("info_samplerate", "Sample Rate") + ":"; color: "#64748b"; font.pixelSize: 11; width: 85 }
                Text {
                    text: (app && app.mediaInfo && app.mediaInfo.sample_rate) ? app.mediaInfo.sample_rate : "44.1 kHz"
                    color: "#f8fafc"; font.pixelSize: 11; width: 250
                }

                Text { text: t("info_duration", "Duration") + ":"; color: "#64748b"; font.pixelSize: 11; width: 85 }
                Text {
                    text: formatTime(app ? app.duration : 0)
                    color: "#f8fafc"; font.pixelSize: 11; width: 250
                }
            }
        }
    }

    // =========================================================================
    // ATTRACTIVE & PROFESSIONAL ONLINE STREAM / YOUTUBE MODAL DIALOG
    // =========================================================================
    Dialog {
        id: openUrlDialog
        modal: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        width: Math.min(560, parent.width - 40)
        height: 270
        padding: 0

        background: Rectangle {
            color: "#0c1527"
            radius: 14
            border.color: "#2563eb"
            border.width: 1.5

            // Top gradient accent line
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 3
                radius: 14
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#ef4444" }
                    GradientStop { position: 0.5; color: "#38bdf8" }
                    GradientStop { position: 1.0; color: "#8b5cf6" }
                }
            }
        }

        onOpened: {
            var clip = app ? app.getClipboardText() : ""
            if (clip && (clip.indexOf("http") === 0 || clip.indexOf("youtu") !== -1)) {
                urlInputField.text = clip.trim()
            }
            urlInputField.forceActiveFocus()
            urlInputField.selectAll()
        }

        contentItem: Item {
            anchors.fill: parent

            Column {
                anchors.fill: parent
                anchors.margins: 22
                spacing: 14

                // 1. Header with Icon + Title + Subtitle + Close Button
                Row {
                    width: parent.width
                    spacing: 12

                    Rectangle {
                        width: 38
                        height: 38
                        radius: 8
                        color: "#18243c"
                        border.color: "#38bdf8"
                        border.width: 1
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                            anchors.centerIn: parent
                            text: "▶"
                            color: "#ef4444"
                            font.pixelSize: 18
                            font.bold: true
                        }
                    }

                    Column {
                        width: parent.width - 86
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Text {
                            text: "Open YouTube / Online Video"
                            color: "#ffffff"
                            font.pixelSize: 16
                            font.bold: true
                        }
                        Text {
                            text: "Paste any YouTube link, HLS live stream, or online media URL to play"
                            color: "#94a3b8"
                            font.pixelSize: 11
                            wrapMode: Text.WordWrap
                            width: parent.width
                        }
                    }

                    Rectangle {
                        width: 26
                        height: 26
                        radius: 13
                        color: closeDialogMa.containsMouse ? "#283b5e" : "transparent"
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            color: closeDialogMa.containsMouse ? "#ffffff" : "#64748b"
                            font.pixelSize: 13
                        }

                        MouseArea {
                            id: closeDialogMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: openUrlDialog.close()
                        }
                    }
                }

                // 2. URL Input Bar with Link Icon + Auto-Paste Button
                Rectangle {
                    width: parent.width
                    height: 44
                    radius: 8
                    color: "#111c33"
                    border.color: urlInputField.activeFocus ? "#38bdf8" : "#1e3357"
                    border.width: urlInputField.activeFocus ? 1.5 : 1

                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 8
                        spacing: 8

                        Text {
                            text: "🔗"
                            font.pixelSize: 13
                            anchors.verticalCenter: parent.verticalCenter
                            opacity: 0.85
                        }

                        TextInput {
                            id: urlInputField
                            width: parent.width - 100
                            height: parent.height
                            verticalAlignment: TextInput.AlignVCenter
                            color: "#ffffff"
                            font.pixelSize: 12
                            clip: true
                            selectByMouse: true

                            Text {
                                anchors.fill: parent
                                verticalAlignment: Text.AlignVCenter
                                text: "Paste YouTube or media stream link here..."
                                color: "#64748b"
                                font.pixelSize: 12
                                visible: !urlInputField.text && !urlInputField.activeFocus
                            }

                            onAccepted: {
                                if (urlInputField.text.trim()) {
                                    if (app) app.openDirectUrl(urlInputField.text.trim())
                                    openUrlDialog.close()
                                }
                            }
                        }

                        Rectangle {
                            width: 62
                            height: 26
                            radius: 5
                            color: pasteMa.containsMouse ? "#2563eb" : "#1b2a47"
                            border.color: "#3b82f6"
                            border.width: 1
                            anchors.verticalCenter: parent.verticalCenter

                            Row {
                                anchors.centerIn: parent
                                spacing: 4
                                Text { text: "📋"; font.pixelSize: 9 }
                                Text { text: "Paste"; color: "#ffffff"; font.pixelSize: 10; font.bold: true }
                            }

                            MouseArea {
                                id: pasteMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    var clip = app ? app.getClipboardText() : ""
                                    if (clip) urlInputField.text = clip.trim()
                                    urlInputField.forceActiveFocus()
                                }
                            }
                        }
                    }
                }

                // 3. Quick Test Samples
                Row {
                    spacing: 8
                    Text {
                        text: "Try:"
                        color: "#64748b"
                        font.pixelSize: 11
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Repeater {
                        model: [
                            { name: "NASA Live", url: "https://ntv1.akamaized.net/hls/live/2014075/NASA-NTV1-HLS/master.m3u8" },
                            { name: "Big Buck Bunny", url: "https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4" },
                            { name: "SomaFM Groove", url: "https://ice6.somafm.com/groovesalad-128-mp3" }
                        ]

                        Rectangle {
                            height: 22
                            width: sampleTxt.width + 14
                            radius: 11
                            color: sampleMa.containsMouse ? "#2563eb" : "#14213d"
                            border.color: "#1e3860"

                            Text {
                                id: sampleTxt
                                anchors.centerIn: parent
                                text: modelData.name
                                color: sampleMa.containsMouse ? "#ffffff" : "#94a3b8"
                                font.pixelSize: 10
                            }

                            MouseArea {
                                id: sampleMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: urlInputField.text = modelData.url
                            }
                        }
                    }
                }

                // 4. Action Buttons (Cancel + Primary Play)
                Row {
                    width: parent.width
                    spacing: 12

                    Item { Layout.fillWidth: true; width: parent.width - 272 }

                    // Cancel Button
                    Rectangle {
                        width: 100
                        height: 38
                        radius: 8
                        color: cancelBtnMa.containsMouse ? "#283b5e" : "#172338"
                        border.color: "#334155"
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: t("cancel", "Cancel")
                            color: "#94a3b8"
                            font.pixelSize: 12
                            font.bold: true
                        }

                        MouseArea {
                            id: cancelBtnMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: openUrlDialog.close()
                        }
                    }

                    // PRIMARY ACTION: Play / Stream
                    Rectangle {
                        width: 160
                        height: 38
                        radius: 8
                        color: playBtnMa.containsMouse ? "#1d4ed8" : "#2563eb"
                        border.color: "#60a5fa"
                        border.width: 1

                        Row {
                            anchors.centerIn: parent
                            spacing: 6
                            Text { text: "▶"; color: "#ffffff"; font.pixelSize: 12; font.bold: true }
                            Text { text: "Play Video"; color: "#ffffff"; font.pixelSize: 12; font.bold: true }
                        }

                        MouseArea {
                            id: playBtnMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                var q = urlInputField.text.trim()
                                if (q && app) {
                                    app.openDirectUrl(q)
                                    openUrlDialog.close()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // SETTINGS DIALOG (I18N + 95 LANGUAGES + STATS)
    // =========================================================================
    Dialog {
        id: settingsDialog
        title: t("settings", "Settings")
        modal: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        standardButtons: Dialog.NoButton
        padding: 0
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        width: Math.min(700, parent.width - 40)
        height: Math.min(650, parent.height - 40)

        property var formatItems: []
        property var selectedExts: ({})
        property string assocStatusMsg: ""
        property string assocCategoryFilter: "All"
        property string assocSearchText: ""

        function refreshFormats() {
            if (!app) return
            var list = app.getSupportedFormats() || []
            formatItems = list
            var sel = {}
            for (var i = 0; i < list.length; i++) {
                if (list[i].associated) {
                    sel[list[i].ext] = true
                }
            }
            selectedExts = sel
        }

        onOpened: {
            refreshFormats()
            assocStatusMsg = ""
        }

        Dialog {
            id: assocConfirmDialog
            modal: true
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
            standardButtons: Dialog.NoButton
            padding: 20
            x: Math.round((settingsDialog.width - width) / 2)
            y: Math.round((settingsDialog.height - height) / 2)
            width: 440
            property int savedCount: 0

            background: Rectangle {
                radius: 12
                color: "#223354"
                border.color: "#60a5fa"
                border.width: 1.5
            }

            contentItem: Column {
                spacing: 14

                Row {
                    spacing: 10
                    Text { text: "✅"; font.pixelSize: 22; anchors.verticalCenter: parent.verticalCenter }
                    Text {
                        text: "File Associations Registered (" + assocConfirmDialog.savedCount + " formats)"
                        color: "#ffffff"
                        font.pixelSize: 15
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Text {
                    width: parent.width
                    color: "#e2e8f0"
                    font.pixelSize: 12
                    wrapMode: Text.WordWrap
                    text: "Doda Media Player has registered your selected formats in Windows.\n\nBecause Windows 10/11 protects your current default apps, please confirm Doda Media Player once in Windows Default Apps (under Music player / Video player) or via Right-Click -> Open with -> Always."
                }

                Row {
                    anchors.right: parent.right
                    spacing: 10

                    Rectangle {
                        height: 34
                        width: 185
                        radius: 8
                        color: openWinDefMa.containsMouse ? "#2563eb" : "#1d4ed8"
                        border.color: "#60a5fa"
                        Text {
                            anchors.centerIn: parent
                            text: "🪟 Open Windows Default Apps"
                            color: "#ffffff"
                            font.pixelSize: 12
                            font.bold: true
                        }
                        MouseArea {
                            id: openWinDefMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (app) app.openWindowsDefaultApps()
                                assocConfirmDialog.close()
                            }
                        }
                    }

                    Rectangle {
                        height: 34
                        width: 90
                        radius: 8
                        color: okAssocMa.containsMouse ? "#3b5587" : "#2d446e"
                        border.color: "#64748b"
                        Text {
                            anchors.centerIn: parent
                            text: "Done"
                            color: "#ffffff"
                            font.pixelSize: 12
                            font.bold: true
                        }
                        MouseArea {
                            id: okAssocMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: assocConfirmDialog.close()
                        }
                    }
                }
            }
        }

        background: Rectangle {
            radius: 14
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#f8fafc" }
                GradientStop { position: 1.0; color: "#e2e8f0" }
            }
            border.color: "#94a3b8"
            border.width: 1.5

            // Top gradient accent line
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 3
                radius: 14
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#0284c7" }
                    GradientStop { position: 0.5; color: "#2563eb" }
                    GradientStop { position: 1.0; color: "#7c3aed" }
                }
            }
        }

        header: Rectangle {
            height: 54
            color: "#e2e8f0"
            radius: 14

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                Rectangle {
                    width: 34
                    height: 34
                    radius: 8
                    color: "#ffffff"
                    border.color: "#93c5fd"
                    border.width: 1
                    Text {
                        anchors.centerIn: parent
                        text: "⚙️"
                        font.pixelSize: 16
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Text {
                        color: "#0f172a"
                        font.pixelSize: 16
                        font.bold: true
                        text: t("settings", "Settings & Preferences")
                    }
                    Text {
                        color: "#475569"
                        font.pixelSize: 11
                        text: "Customize playback, audio, languages, and system file associations"
                    }
                }
            }

            Rectangle {
                width: 30
                height: 30
                radius: 8
                color: closeSettingsXMa.containsMouse ? "#ef4444" : "#cbd5e1"
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: "✕"
                    color: closeSettingsXMa.containsMouse ? "#ffffff" : "#1e293b"
                    font.pixelSize: 13
                    font.bold: true
                }

                MouseArea {
                    id: closeSettingsXMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: settingsDialog.close()
                }
            }
        }

        contentItem: Flickable {
            contentHeight: settingsCol.height + 20
            clip: true
            ScrollBar.vertical: ScrollBar {
                id: settingsVScroll
                policy: ScrollBar.AlwaysOn
                width: 16
                contentItem: Rectangle {
                    implicitWidth: 12
                    radius: 6
                    color: settingsVScroll.pressed ? "#1d4ed8" : (settingsVScroll.hovered ? "#2563eb" : "#64748b")
                }
                background: Rectangle {
                    implicitWidth: 16
                    radius: 8
                    color: "#cbd5e1"
                }
            }

            Column {
                id: settingsCol
                spacing: 16
                width: parent.width - 24

                // Language Section
                Text {
                    color: "#0f172a"
                    font.pixelSize: 15
                    font.bold: true
                    text: "🌐 " + t("language", "Language & Internationalization")
                }

                Rectangle {
                    color: "#ffffff"
                    radius: 10
                    width: parent.width
                    height: 70
                    border.color: "#cbd5e1"
                    border.width: 1

                    Row {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 14

                        Column {
                            width: parent.width - 250
                            Text {
                                color: "#0f172a"
                                font.pixelSize: 13
                                font.bold: true
                                text: t("choose_language", "Choose Interface Language")
                            }
                            Text {
                                color: "#475569"
                                font.pixelSize: 11
                                text: "95 languages available (English, Español, Français, Deutsch, हिन्दी, 中文, etc.)"
                            }
                        }

                        ComboBox {
                            width: 220
                            anchors.verticalCenter: parent.verticalCenter
                            model: app ? app.languageNames : []
                            currentIndex: app ? app.currentLanguageIndex : 0
                            onActivated: function(index) {
                                if (app) app.setLanguageByIndex(index)
                            }
                        }
                    }
                }

                // File Associations Section
                Column {
                    width: parent.width
                    spacing: 10

                    Row {
                        width: parent.width
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            color: "#0f172a"
                            font.pixelSize: 15
                            font.bold: true
                            text: "📁 " + t("file_associations", "File Associations")
                        }

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            height: 20
                            radius: 10
                            width: countTxt.width + 12
                            color: "#dbeafe"
                            border.color: "#2563eb"

                            Text {
                                id: countTxt
                                anchors.centerIn: parent
                                text: Object.keys(settingsDialog.selectedExts).length + " / " + settingsDialog.formatItems.length + " selected"
                                color: "#1d4ed8"
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                    }

                    Rectangle {
                        id: assocBox
                        color: "#ffffff"
                        radius: 8
                        width: parent.width
                        height: assocInnerCol.height + 24
                        border.color: "#cbd5e1"

                        Column {
                            id: assocInnerCol
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.margins: 12
                            spacing: 12

                            Text {
                                width: parent.width
                                color: "#475569"
                                font.pixelSize: 11
                                wrapMode: Text.WordWrap
                                text: t("assoc_desc", "Select the multimedia file formats you want Doda Media Player to handle in Windows. Double-clicking associated files will launch and play them directly.")
                            }

                            // Filter & Quick Selection Toolbar
                            Column {
                                width: parent.width
                                spacing: 8

                                Row {
                                    width: parent.width
                                    spacing: 6

                                    // Category Filter Pills (Video, Audio, Playlist, Subtitle)
                                    Repeater {
                                        model: ["All", "Video", "Audio", "Playlist", "Subtitle"]
                                        delegate: Rectangle {
                                            height: 26
                                            radius: 13
                                            width: catTxt.width + 16
                                            property bool isAct: settingsDialog.assocCategoryFilter === modelData
                                            color: isAct ? "#2563eb" : (catMa.containsMouse ? "#cbd5e1" : "#e2e8f0")
                                            border.color: isAct ? "#1d4ed8" : "#94a3b8"

                                            Text {
                                                id: catTxt
                                                anchors.centerIn: parent
                                                text: modelData
                                                color: isAct ? "#ffffff" : "#1e293b"
                                                font.pixelSize: 11
                                                font.bold: isAct
                                            }

                                            MouseArea {
                                                id: catMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: settingsDialog.assocCategoryFilter = modelData
                                            }
                                        }
                                    }

                                    Item { width: 4; height: 1 }

                                    // Search Input Box for filtering formats
                                    Rectangle {
                                        height: 26
                                        width: 170
                                        radius: 6
                                        color: "#f8fafc"
                                        border.color: assocSearchInput.activeFocus ? "#2563eb" : "#94a3b8"
                                        border.width: 1

                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            spacing: 5
                                            anchors.verticalCenter: parent.verticalCenter

                                            Text {
                                                text: "🔍"
                                                font.pixelSize: 10
                                                anchors.verticalCenter: parent.verticalCenter
                                            }

                                            TextInput {
                                                id: assocSearchInput
                                                width: parent.width - 20
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: "#0f172a"
                                                font.pixelSize: 11
                                                clip: true
                                                selectByMouse: true
                                                onTextChanged: settingsDialog.assocSearchText = text

                                                Text {
                                                    text: "Search format..."
                                                    color: "#64748b"
                                                    font.pixelSize: 11
                                                    visible: !assocSearchInput.text && !assocSearchInput.activeFocus
                                                }
                                            }
                                        }
                                    }
                                }

                                // Quick Action Buttons Row
                                Row {
                                    width: parent.width
                                    spacing: 6

                                    // Quick Action: Select All
                                    Rectangle {
                                        height: 24
                                        radius: 4
                                        width: selAllTxt.width + 12
                                        color: selAllMa.containsMouse ? "#dbeafe" : "#f1f5f9"
                                        border.color: "#93c5fd"

                                        Text {
                                            id: selAllTxt
                                            anchors.centerIn: parent
                                            text: "Select All"
                                            color: "#1d4ed8"
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        MouseArea {
                                            id: selAllMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                var sel = {}
                                                for (var i = 0; i < settingsDialog.formatItems.length; i++) {
                                                    sel[settingsDialog.formatItems[i].ext] = true
                                                }
                                                settingsDialog.selectedExts = sel
                                                settingsDialog.assocStatusMsg = ""
                                            }
                                        }
                                    }

                                    // Quick Action: Deselect All
                                    Rectangle {
                                        height: 24
                                        radius: 4
                                        width: deselAllTxt.width + 12
                                        color: deselAllMa.containsMouse ? "#fee2e2" : "#f1f5f9"
                                        border.color: "#fca5a5"

                                        Text {
                                            id: deselAllTxt
                                            anchors.centerIn: parent
                                            text: "Deselect All"
                                            color: "#dc2626"
                                            font.pixelSize: 10
                                            font.bold: true
                                        }

                                        MouseArea {
                                            id: deselAllMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                settingsDialog.selectedExts = {}
                                                settingsDialog.assocStatusMsg = ""
                                            }
                                        }
                                    }

                                    // Quick Action: Video Only
                                    Rectangle {
                                        height: 24
                                        radius: 4
                                        width: selVidTxt.width + 12
                                        color: selVidMa.containsMouse ? "#dbeafe" : "#f1f5f9"
                                        border.color: "#93c5fd"

                                        Text {
                                            id: selVidTxt
                                            anchors.centerIn: parent
                                            text: "Video Only"
                                            color: "#1d4ed8"
                                            font.pixelSize: 10
                                        }

                                        MouseArea {
                                            id: selVidMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                var sel = {}
                                                for (var i = 0; i < settingsDialog.formatItems.length; i++) {
                                                    if (settingsDialog.formatItems[i].category === "Video") {
                                                        sel[settingsDialog.formatItems[i].ext] = true
                                                    }
                                                }
                                                settingsDialog.selectedExts = sel
                                                settingsDialog.assocStatusMsg = ""
                                            }
                                        }
                                    }

                                    // Quick Action: Audio Only
                                    Rectangle {
                                        height: 24
                                        radius: 4
                                        width: selAudTxt.width + 12
                                        color: selAudMa.containsMouse ? "#cffafe" : "#f1f5f9"
                                        border.color: "#67e8f9"

                                        Text {
                                            id: selAudTxt
                                            anchors.centerIn: parent
                                            text: "Audio Only"
                                            color: "#0e7490"
                                            font.pixelSize: 10
                                        }

                                        MouseArea {
                                            id: selAudMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                var sel = {}
                                                for (var i = 0; i < settingsDialog.formatItems.length; i++) {
                                                    if (settingsDialog.formatItems[i].category === "Audio") {
                                                        sel[settingsDialog.formatItems[i].ext] = true
                                                    }
                                                }
                                                settingsDialog.selectedExts = sel
                                                settingsDialog.assocStatusMsg = ""
                                            }
                                        }
                                    }
                                }
                            }

                            // Format Tiles Flow Layout
                            Flow {
                                width: parent.width
                                spacing: 8

                                Repeater {
                                    model: settingsDialog.formatItems
                                    delegate: Rectangle {
                                        property bool isMatchingCat: (settingsDialog.assocCategoryFilter === "All" || modelData.category === settingsDialog.assocCategoryFilter)
                                        property bool isMatchingSearch: {
                                            var q = settingsDialog.assocSearchText.trim().toLowerCase()
                                            if (!q) return true
                                            return (modelData.ext.toLowerCase().indexOf(q) >= 0 || modelData.name.toLowerCase().indexOf(q) >= 0)
                                        }
                                        visible: isMatchingCat && isMatchingSearch
                                        width: (isMatchingCat && isMatchingSearch) ? Math.floor((assocInnerCol.width - 16) / 3) : 0
                                        height: (isMatchingCat && isMatchingSearch) ? 44 : 0
                                        radius: 6
                                        clip: true

                                        property bool isChecked: !!settingsDialog.selectedExts[modelData.ext]
                                        color: isChecked ? "#dbeafe" : (cardMa.containsMouse ? "#f1f5f9" : "#f8fafc")
                                        border.color: isChecked ? "#2563eb" : (cardMa.containsMouse ? "#64748b" : "#cbd5e1")
                                        border.width: isChecked ? 1.5 : 1

                                        Row {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            spacing: 8
                                            anchors.verticalCenter: parent.verticalCenter

                                            // Checkbox square
                                            Rectangle {
                                                width: 18
                                                height: 18
                                                radius: 4
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: isChecked ? "#2563eb" : "transparent"
                                                border.color: isChecked ? "#3b82f6" : "#475569"
                                                border.width: 1.5

                                                Text {
                                                    visible: isChecked
                                                    anchors.centerIn: parent
                                                    text: "✓"
                                                    color: "#ffffff"
                                                    font.pixelSize: 11
                                                    font.bold: true
                                                }
                                            }

                                            Column {
                                                anchors.verticalCenter: parent.verticalCenter
                                                spacing: 1
                                                width: parent.width - 26

                                                Row {
                                                    spacing: 6
                                                    Text {
                                                        text: "." + modelData.ext.toUpperCase()
                                                        color: "#0f172a"
                                                        font.pixelSize: 11
                                                        font.bold: true
                                                    }
                                                    Rectangle {
                                                        height: 14
                                                        radius: 3
                                                        width: catBadgeTxt.width + 6
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        color: modelData.category === "Video" ? "#dbeafe" : (modelData.category === "Audio" ? "#cffafe" : (modelData.category === "Playlist" ? "#ede9fe" : "#fce7f3"))
                                                        Text {
                                                            id: catBadgeTxt
                                                            anchors.centerIn: parent
                                                            text: modelData.category
                                                            color: modelData.category === "Video" ? "#1d4ed8" : (modelData.category === "Audio" ? "#0e7490" : (modelData.category === "Playlist" ? "#6d28d9" : "#be185d"))
                                                            font.pixelSize: 8
                                                            font.bold: true
                                                        }
                                                    }
                                                }

                                                Text {
                                                    text: modelData.name
                                                    color: "#475569"
                                                    font.pixelSize: 9
                                                    elide: Text.ElideRight
                                                    width: parent.width
                                                }
                                            }
                                        }

                                        MouseArea {
                                            id: cardMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                var copy = Object.assign({}, settingsDialog.selectedExts)
                                                if (copy[modelData.ext]) {
                                                    delete copy[modelData.ext]
                                                } else {
                                                    copy[modelData.ext] = true
                                                }
                                                settingsDialog.selectedExts = copy
                                                settingsDialog.assocStatusMsg = ""
                                            }
                                        }
                                    }
                                }
                            }

                            // Apply Button Row
                            Row {
                                width: parent.width
                                spacing: 10

                                Rectangle {
                                    height: 32
                                    width: 165
                                    radius: 6
                                    color: applyAssocMa.containsMouse ? "#2563eb" : "#1d4ed8"
                                    border.color: "#3b82f6"

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Text { text: "💾"; font.pixelSize: 12 }
                                        Text {
                                            text: "Apply Associations"
                                            color: "#ffffff"
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                    }

                                    MouseArea {
                                        id: applyAssocMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            var keys = Object.keys(settingsDialog.selectedExts)
                                            if (app) {
                                                var ok = app.applyFileAssociations(keys)
                                                if (ok) {
                                                    settingsDialog.assocStatusMsg = "✓ Saved " + keys.length + " formats!"
                                                    settingsDialog.refreshFormats()
                                                    assocConfirmDialog.savedCount = keys.length
                                                    assocConfirmDialog.open()
                                                } else {
                                                    settingsDialog.assocStatusMsg = "Notice: Updated format selection."
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    height: 32
                                    width: 175
                                    radius: 6
                                    color: winDefMa.containsMouse ? "#e2e8f0" : "#f1f5f9"
                                    border.color: "#94a3b8"

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Text { text: "🪟"; font.pixelSize: 12 }
                                        Text {
                                            text: "Windows Default Apps"
                                            color: "#0f172a"
                                            font.pixelSize: 12
                                            font.bold: true
                                        }
                                    }

                                    MouseArea {
                                        id: winDefMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (app) app.openWindowsDefaultApps()
                                        }
                                    }
                                }

                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: settingsDialog.assocStatusMsg
                                    color: "#4ade80"
                                    font.pixelSize: 11
                                    font.bold: true
                                    visible: settingsDialog.assocStatusMsg.length > 0
                                }
                            }

                            Text {
                                width: parent.width
                                color: "#475569"
                                font.pixelSize: 10
                                wrapMode: Text.WordWrap
                                text: "Note: Windows 10/11 requires confirming default apps once in Windows Default Apps (or via Right-Click -> Open with -> Always)."
                            }
                        }
                    }
                }

                // Statistics Section
                Text {
                    color: "#0f172a"
                    font.pixelSize: 15
                    font.bold: true
                    text: "📊 " + t("statistics", "Playback Statistics")
                }

                Rectangle {
                    color: "#ffffff"
                    radius: 10
                    width: parent.width
                    height: 64
                    border.color: "#cbd5e1"
                    border.width: 1

                    Row {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 14

                        Column {
                            width: parent.width - 80
                            Text {
                                color: "#0f172a"
                                font.pixelSize: 13
                                font.bold: true
                                text: t("enable_stats", "Enable watch time statistics")
                            }
                            Text {
                                color: "#475569"
                                font.pixelSize: 11
                                text: t("stats_desc", "Tracks play count and total time per file. Stored locally only.")
                            }
                        }

                        // Custom modern toggle switch
                        Item {
                            id: statsToggle
                            width: 44
                            height: 24
                            anchors.verticalCenter: parent.verticalCenter
                            property bool isChecked: app ? app.statsEnabled : false

                            Rectangle {
                                anchors.fill: parent
                                radius: 12
                                color: statsToggle.isChecked ? "#0284c7" : "#1e293b"
                                border.color: statsToggle.isChecked ? "#38bdf8" : "#475569"
                                border.width: 1.5
                                Behavior on color { ColorAnimation { duration: 150 } }

                                Rectangle {
                                    width: 18
                                    height: 18
                                    radius: 9
                                    color: "#ffffff"
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: statsToggle.isChecked ? (parent.width - width - 3) : 3
                                    Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (app) app.setStatsEnabled(!statsToggle.isChecked)
                                }
                            }
                        }
                    }
                }

                // Dialog Bottom Actions Bar
                Item {
                    width: parent.width
                    height: 44

                    Rectangle {
                        anchors.right: parent.right
                        width: 130
                        height: 36
                        radius: 8
                        color: doneSettingsMa.containsMouse ? "#2563eb" : "#1d4ed8"
                        border.color: "#3b82f6"

                        Row {
                            anchors.centerIn: parent
                            spacing: 6
                            Text { text: "✓"; color: "#ffffff"; font.bold: true; font.pixelSize: 13 }
                            Text { text: "Done"; color: "#ffffff"; font.bold: true; font.pixelSize: 13 }
                        }

                        MouseArea {
                            id: doneSettingsMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsDialog.close()
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // DEDICATED UPDATE MODAL DIALOG (Cloudflare R2 CDN)
    // =========================================================================
    Dialog {
        id: updateDialog
        objectName: "updateDialog"
        modal: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        standardButtons: Dialog.NoButton
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        width: Math.min(560, parent.width - 40)
        height: 510
        padding: 0

        background: Rectangle {
            radius: 14
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#f8fafc" }
                GradientStop { position: 1.0; color: "#e2e8f0" }
            }
            border.color: "#94a3b8"
            border.width: 1.5

            // Top gradient accent line
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 3
                radius: 14
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#38bdf8" }
                    GradientStop { position: 0.5; color: "#6366f1" }
                    GradientStop { position: 1.0; color: "#ec4899" }
                }
            }
        }

        onOpened: {
            if (app && app.updateStatus !== "checking" && app.updateStatus !== "downloading") {
                app.checkForUpdates()
            }
        }

        contentItem: Item {
            anchors.fill: parent

            Column {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 12

                // Header Row with Title and Close (✕) Button
                Item {
                    width: parent.width
                    height: 42

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 12

                        Rectangle {
                            width: 38
                            height: 38
                            radius: 10
                            color: "#ffffff"
                            border.color: "#93c5fd"
                            border.width: 1
                            Text {
                                anchors.centerIn: parent
                                text: "🔄"
                                font.pixelSize: 18
                            }
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Text {
                                text: t("software_updates", "Software Updates")
                                color: "#0f172a"
                                font.pixelSize: 16
                                font.bold: true
                            }
                            Text {
                                text: "Cloudflare R2 Edge CDN • download.dodatech.com"
                                color: "#475569"
                                font.pixelSize: 11
                            }
                        }
                    }

                    Rectangle {
                        width: 30
                        height: 30
                        radius: 8
                        color: closeXMa.containsMouse ? "#ef4444" : "#cbd5e1"
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                            anchors.centerIn: parent
                            text: "✕"
                            color: closeXMa.containsMouse ? "#ffffff" : "#1e293b"
                            font.pixelSize: 13
                            font.bold: true
                        }

                        MouseArea {
                            id: closeXMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: updateDialog.close()
                        }
                    }
                }

                // Status Card
                Rectangle {
                    width: parent.width
                    height: 238
                    radius: 12
                    gradient: Gradient {
                        GradientStop {
                            position: 0.0
                            color: {
                                if (!app) return "#ffffff"
                                if (app.updateStatus === "available") return "#eff6ff"
                                if (app.updateStatus === "up_to_date") return "#ecfdf5"
                                if (app.updateStatus === "error") return "#fef2f2"
                                return "#ffffff"
                            }
                        }
                        GradientStop {
                            position: 1.0
                            color: {
                                if (!app) return "#f8fafc"
                                if (app.updateStatus === "available") return "#dbeafe"
                                if (app.updateStatus === "up_to_date") return "#d1fae5"
                                if (app.updateStatus === "error") return "#fee2e2"
                                return "#f8fafc"
                            }
                        }
                    }
                    border.color: {
                        if (!app) return "#cbd5e1"
                        if (app.updateStatus === "available") return "#3b82f6"
                        if (app.updateStatus === "up_to_date") return "#10b981"
                        if (app.updateStatus === "error") return "#ef4444"
                        return "#cbd5e1"
                    }
                    border.width: 1.5
                    clip: true

                    // State A: Checking
                    Item {
                        anchors.fill: parent
                        anchors.margins: 16
                        visible: app ? (app.updateStatus === "checking") : false

                        Column {
                            anchors.centerIn: parent
                            spacing: 12

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "⏳"
                                font.pixelSize: 32
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "Checking for updates..."
                                color: "#b45309"
                                font.pixelSize: 14
                                font.bold: true
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "Querying download.dodatech.com/dodamediaplayer/latest.json"
                                color: "#475569"
                                font.pixelSize: 11
                            }
                        }
                    }

                    // State B: Up to Date
                    Item {
                        anchors.fill: parent
                        anchors.margins: 16
                        visible: app ? (app.updateStatus === "up_to_date" || app.updateStatus === "idle") : true

                        Column {
                            anchors.centerIn: parent
                            spacing: 10

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "✨"
                                font.pixelSize: 32
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: t("up_to_date_msg", "You're running the latest version!")
                                color: "#047857"
                                font.pixelSize: 15
                                font.bold: true
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "Doda Media Player v" + (app ? app.appVersion : "2.0.2") + " is current. No updates needed."
                                color: "#334155"
                                font.pixelSize: 12
                            }
                        }
                    }

                    // State C: Update Available
                    Item {
                        anchors.fill: parent
                        anchors.margins: 14
                        visible: app ? (app.updateStatus === "available") : false

                        Column {
                            anchors.fill: parent
                            spacing: 8

                            Row {
                                spacing: 8
                                Text { text: "🚀"; font.pixelSize: 18 }
                                Text {
                                    text: "New Version Available: v" + (app ? app.updateLatestVersion : "")
                                    color: "#1d4ed8"
                                    font.pixelSize: 14
                                    font.bold: true
                                }
                            }

                            // Release notes box (scrollable)
                            Rectangle {
                                width: parent.width
                                height: 132
                                color: "#ffffff"
                                radius: 8
                                border.color: "#93c5fd"
                                clip: true

                                Flickable {
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    contentHeight: notesDlgTxt.implicitHeight + 8
                                    clip: true
                                    ScrollBar.vertical: ScrollBar {
                                        id: updNotesScroll
                                        policy: ScrollBar.AsNeeded
                                        width: 12
                                        contentItem: Rectangle {
                                            implicitWidth: 8
                                            radius: 4
                                            color: updNotesScroll.pressed ? "#1d4ed8" : (updNotesScroll.hovered ? "#2563eb" : "#64748b")
                                        }
                                        background: Rectangle {
                                            implicitWidth: 12
                                            radius: 6
                                            color: "#e2e8f0"
                                        }
                                    }

                                    Text {
                                        id: notesDlgTxt
                                        width: parent.width - 18
                                        text: app ? app.updateNotes : ""
                                        color: "#0f172a"
                                        font.pixelSize: 11
                                        lineHeight: 1.3
                                        wrapMode: Text.WordWrap
                                    }
                                }
                            }

                            Rectangle {
                                width: 180
                                height: 32
                                radius: 6
                                color: dlBtnMa.containsMouse ? "#059669" : "#10b981"

                                Row {
                                    anchors.centerIn: parent
                                    spacing: 6
                                    Text { text: "⬇️"; font.pixelSize: 13 }
                                    Text {
                                        text: "Download Update"
                                        color: "#ffffff"
                                        font.pixelSize: 12
                                        font.bold: true
                                    }
                                }

                                MouseArea {
                                    id: dlBtnMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: { if (app) app.downloadLatestUpdate() }
                                }
                            }
                        }
                    }

                    // State D: Error
                    Item {
                        anchors.fill: parent
                        anchors.margins: 16
                        visible: app ? (app.updateStatus === "error") : false

                        Column {
                            anchors.centerIn: parent
                            spacing: 10

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "⚠️"
                                font.pixelSize: 32
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "Unable to Check for Updates"
                                color: "#dc2626"
                                font.pixelSize: 14
                                font.bold: true
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: app ? app.updateMessage : "Could not reach CDN"
                                color: "#334155"
                                font.pixelSize: 11
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                width: 400
                            }
                        }
                    }
                }

                // Preferences Card (Toggle switch)
                Rectangle {
                    width: parent.width
                    height: 56
                    color: "#ffffff"
                    radius: 10
                    border.color: "#cbd5e1"
                    border.width: 1

                    Item {
                        anchors.fill: parent
                        anchors.margins: 12

                        Column {
                            anchors.left: parent.left
                            anchors.right: updAutoToggle.left
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                text: t("auto_check_updates", "Check for updates automatically on startup")
                                color: "#0f172a"
                                font.pixelSize: 12
                                font.bold: true
                            }
                            Text {
                                text: "Checks download.dodatech.com edge CDN in the background."
                                color: "#475569"
                                font.pixelSize: 10
                            }
                        }

                        // Custom Toggle Switch
                        Item {
                            id: updAutoToggle
                            width: 44
                            height: 24
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            property bool isChecked: app ? app.autoCheckUpdates : true

                            Rectangle {
                                anchors.fill: parent
                                radius: 12
                                color: updAutoToggle.isChecked ? "#0284c7" : "#1e293b"
                                border.color: updAutoToggle.isChecked ? "#38bdf8" : "#475569"
                                border.width: 1.5
                                Behavior on color { ColorAnimation { duration: 150 } }

                                Rectangle {
                                    width: 18
                                    height: 18
                                    radius: 9
                                    color: "#ffffff"
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: updAutoToggle.isChecked ? (parent.width - width - 3) : 3
                                    Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (app) app.setAutoCheckUpdates(!updAutoToggle.isChecked)
                                }
                            }
                        }
                    }
                }

                // Metadata info row (Item with left/right anchors - zero Row anchor conflict warnings!)
                Item {
                    width: parent.width
                    height: 16

                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Installed: v" + (app ? app.appVersion : "2.0.2") + " (64-bit Windows)"
                        color: "#334155"
                        font.pixelSize: 11
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: "download.dodatech.com"
                        color: "#334155"
                        font.pixelSize: 11
                        font.family: "monospace"
                    }
                }

                // Separator line
                Rectangle {
                    width: parent.width
                    height: 1
                    color: "#cbd5e1"
                }

                // Dialog Footer Actions Bar
                Item {
                    width: parent.width
                    height: 34

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        // Check Again Button
                        Rectangle {
                            width: 120
                            height: 32
                            radius: 6
                            color: recheckMa.containsMouse ? "#2563eb" : "#1d4ed8"
                            border.color: "#3b82f6"
                            enabled: app ? (app.updateStatus !== "checking") : true
                            opacity: enabled ? 1.0 : 0.6

                            Row {
                                anchors.centerIn: parent
                                spacing: 6
                                Text {
                                    text: (app && app.updateStatus === "checking") ? "⏳" : "🔄"
                                    font.pixelSize: 11
                                }
                                Text {
                                    text: (app && app.updateStatus === "checking") ? "Checking..." : "Check Again"
                                    color: "#ffffff"
                                    font.pixelSize: 12
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                id: recheckMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: { if (app) app.checkForUpdates() }
                            }
                        }

                        // Close Button
                        Rectangle {
                            width: 75
                            height: 32
                            radius: 6
                            color: closeUpdMa.containsMouse ? "#cbd5e1" : "#e2e8f0"
                            border.color: "#94a3b8"

                            Text {
                                anchors.centerIn: parent
                                text: "Close"
                                color: "#0f172a"
                                font.pixelSize: 12
                                font.bold: true
                            }

                            MouseArea {
                                id: closeUpdMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: updateDialog.close()
                            }
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // ABOUT DIALOG
    // =========================================================================
    Dialog {
        id: aboutDialog
        title: t("about_title", "About Doda Media Player")
        modal: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        standardButtons: Dialog.NoButton
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        width: Math.min(480, parent.width - 40)
        padding: 0

        background: Rectangle {
            radius: 14
            gradient: Gradient {
                GradientStop { position: 0.0; color: "#f8fafc" }
                GradientStop { position: 1.0; color: "#e2e8f0" }
            }
            border.color: "#94a3b8"
            border.width: 1.5

            // Top gradient accent line
            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 3
                radius: 14
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: "#0284c7" }
                    GradientStop { position: 0.5; color: "#2563eb" }
                    GradientStop { position: 1.0; color: "#7c3aed" }
                }
            }
        }

        header: Rectangle {
            height: 48
            color: "#e2e8f0"
            radius: 14

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Rectangle {
                    width: 30
                    height: 30
                    radius: 7
                    color: "#ffffff"
                    border.color: "#93c5fd"
                    border.width: 1
                    Text {
                        anchors.centerIn: parent
                        text: "ℹ️"
                        font.pixelSize: 14
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    color: "#0f172a"
                    font.pixelSize: 15
                    font.bold: true
                    text: t("about_title", "About Doda Media Player")
                }
            }

            Rectangle {
                width: 28
                height: 28
                radius: 7
                color: closeAboutXMa.containsMouse ? "#ef4444" : "#cbd5e1"
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter

                Text {
                    anchors.centerIn: parent
                    text: "✕"
                    color: closeAboutXMa.containsMouse ? "#ffffff" : "#1e293b"
                    font.pixelSize: 12
                    font.bold: true
                }

                MouseArea {
                    id: closeAboutXMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: aboutDialog.close()
                }
            }
        }

        contentItem: Item {
            implicitWidth: aboutCol.implicitWidth + 32
            implicitHeight: aboutCol.implicitHeight + 32

            Column {
                id: aboutCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16
                spacing: 10

                // Logo with crisp light container
                Item {
                    width: parent.width
                    height: 76

                    Rectangle {
                        anchors.centerIn: parent
                        width: 112
                        height: 72
                        radius: 14
                        color: "#ffffff"
                        border.color: "#cbd5e1"
                        border.width: 1
                    }

                    Image {
                        anchors.centerIn: parent
                        source: "assets/logo.png"
                        width: 96
                        height: 62
                        smooth: true
                        fillMode: Image.PreserveAspectFit
                    }
                }

                // App Title & Version Pill
                Column {
                    width: parent.width
                    spacing: 4

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Doda Media Player"
                        color: "#0f172a"
                        font.pixelSize: 20
                        font.bold: true
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 6

                        Rectangle {
                            height: 22
                            radius: 11
                            width: verTxt.width + 16
                            color: "#d1fae5"
                            border.color: "#10b981"
                            border.width: 1

                            Text {
                                id: verTxt
                                anchors.centerIn: parent
                                text: app ? ("v" + app.appVersion + " Free Edition") : "v2.0.1 Free Edition"
                                color: "#047857"
                                font.pixelSize: 11
                                font.bold: true
                            }
                        }

                        Rectangle {
                            height: 22
                            radius: 11
                            width: x64Txt.width + 14
                            color: "#e2e8f0"
                            border.color: "#94a3b8"

                            Text {
                                id: x64Txt
                                anchors.centerIn: parent
                                text: "64-bit Windows"
                                color: "#1e293b"
                                font.pixelSize: 11
                            }
                        }
                    }
                }

                // Features Chips Row
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6

                    Repeater {
                        model: ["⚡ 4K 60FPS", "🎛 10-Band EQ", "📻 35K+ Radios", "📺 Live IPTV", "✨ Spectrum"]
                        delegate: Rectangle {
                            height: 22
                            radius: 5
                            width: chipTxt.width + 12
                            color: "#dbeafe"
                            border.color: "#93c5fd"

                            Text {
                                id: chipTxt
                                anchors.centerIn: parent
                                text: modelData
                                color: "#1d4ed8"
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }
                    }
                }

                // Information Card
                Rectangle {
                    width: parent.width
                    height: 84
                    radius: 8
                    color: "#ffffff"
                    border.color: "#cbd5e1"

                    Column {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 4

                        Text {
                            text: t("about_desc", "A modern, high-performance multimedia player with studio audio visualizer, internet radio, and IPTV streaming.")
                            color: "#1e293b"
                            font.pixelSize: 11
                            wrapMode: Text.WordWrap
                            width: parent.width
                            lineHeight: 1.2
                        }

                        Item { height: 2; width: 1 }

                        Row {
                            spacing: 12
                            Text {
                                text: "Core: Qt 6.12 • PyAV Hardware Engine • FFmpeg"
                                color: "#475569"
                                font.pixelSize: 10
                            }
                        }

                        Text {
                            text: "Published by DodaTech • https://dodatech.com"
                            color: "#0284c7"
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                }

                // Action Buttons
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 12

                    Rectangle {
                        width: 110
                        height: 34
                        radius: 7
                        color: aboutCloseBtnMa.containsMouse ? "#cbd5e1" : "#e2e8f0"
                        border.color: "#94a3b8"

                        Text {
                            anchors.centerIn: parent
                            text: "Close"
                            color: "#0f172a"
                            font.pixelSize: 12
                            font.bold: true
                        }

                        MouseArea {
                            id: aboutCloseBtnMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: aboutDialog.close()
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // VISUALIZER SPECTRUM POLLING TIMER
    // =========================================================================
    Timer {
        id: visPollTimer
        interval: 33
        repeat: true
        running: app ? (app.playbackState === 1 && visualizerVisible) : false
        onTriggered: visCanvas.poll()
    }

    // =========================================================================
    // VISUALIZER MODE NOTIFICATION TOAST
    // =========================================================================
    Rectangle {
        id: visModeToast
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 65
        height: 38
        width: toastRow.width + 36
        radius: 19
        color: Qt.rgba(0.02, 0.06, 0.16, 0.94)
        border.color: "#38bdf8"
        border.width: 1.5
        z: 9999
        opacity: 0.0
        visible: opacity > 0.0

        Behavior on opacity {
            NumberAnimation { duration: 200 }
        }

        Row {
            id: toastRow
            anchors.centerIn: parent
            spacing: 8
            Text {
                id: toastIcon
                text: "⚡"
                font.pixelSize: 14
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                id: toastTitle
                text: visualizerVisible ? (visModeNames[visualizerMode] || "Visualizer") : "Visualizer Off"
                color: "#ffffff"
                font.pixelSize: 13
                font.bold: true
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                id: toastSub
                text: "• (V/H)"
                color: "#38bdf8"
                font.pixelSize: 11
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Timer {
            id: toastTimer
            interval: 1800
            onTriggered: visModeToast.opacity = 0.0
        }

        function show(customMsg) {
            if (customMsg) {
                toastTitle.text = customMsg
                toastSub.text = ""
                toastIcon.text = "ℹ️"
            } else {
                toastTitle.text = visualizerVisible ? (visModeNames[visualizerMode] || "Visualizer") : "Visualizer Off"
                toastSub.text = "• (V/H)"
                toastIcon.text = "⚡"
            }
            opacity = 1.0
            toastTimer.restart()
        }
    }

    Component.onCompleted: {
        syncEqGains()
    }

    Connections {
        target: app
        function onEqChanged() {
            syncEqGains()
        }
        function onPlaybackStateChanged(state) {
            if (!app) return
            var cur = app.currentUrl || (app.playlist ? app.playlist.currentPath() : "")
            if (state === 1) {
                app.trackPlayStart(cur)
            } else if (state === 0) {
                app.trackPlayStop(cur)
            }
        }
        function onRecordingNotification(msg) {
            visModeToast.show(msg)
        }
        function onErrorOccurred(msg) {
            visModeToast.show(msg)
        }
    }

    // =========================================================================
    // DRAG AND DROP AREA FOR MEDIA FILES AND URLS
    // =========================================================================
    DropArea {
        anchors.fill: parent
        onDropped: function(drop) {
            if (drop.hasText && (drop.text.indexOf("http") === 0 || drop.text.indexOf("youtu") !== -1)) {
                if (app) app.openDirectUrl(drop.text.trim())
            } else if (drop.urls && drop.urls.length > 0) {
                var rawPath = drop.urls[0].toString()
                var path = decodeURIComponent(rawPath)
                if (path.indexOf("file:///") === 0) {
                    path = (Qt.platform.os === "windows") ? path.substring(8) : path.substring(7)
                }
                if (app) {
                    if (path.indexOf("http") === 0 || path.indexOf("youtu") !== -1) {
                        app.openDirectUrl(path)
                    } else {
                        app.openPath(path)
                    }
                }
            }
        }
    }

    // =========================================================================
    // GLOBAL KEYBOARD SHORTCUTS
    // =========================================================================
    Shortcut { sequence: "Space"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: { if (app) app.playPause() } }
    Shortcut { sequence: "P"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: { if (app) app.playPrevious() } }
    Shortcut { sequence: "N"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: { if (app) app.playNext() } }
    Shortcut { sequence: "Ctrl+Left"; context: Qt.ApplicationShortcut; onActivated: { if (app) app.playPrevious() } }
    Shortcut { sequence: "Ctrl+Right"; context: Qt.ApplicationShortcut; onActivated: { if (app) app.playNext() } }
    Shortcut { sequence: "V"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: { visualizerVisible = true; visualizerMode = (visualizerMode + 1) % 16; visModeToast.show() } }
    Shortcut { sequence: "H"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: { visualizerVisible = !visualizerVisible; visModeToast.show() } }
    Shortcut { sequence: "F"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: window.toggleFullscreen() }
    Shortcut { sequence: "M"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: { if (app) app.muted = !app.muted } }
    Shortcut { sequence: "O"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: { if (app) app.openFile() } }
    Shortcut { sequence: "Ctrl+U"; context: Qt.ApplicationShortcut; onActivated: openUrlDialog.open() }
    Shortcut { sequence: "Ctrl+T"; context: Qt.ApplicationShortcut; onActivated: settingsDialog.open() }
    Shortcut { sequence: "Ctrl+Q"; context: Qt.ApplicationShortcut; onActivated: Qt.quit() }
    Shortcut { sequence: "E"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: eqVisible = !eqVisible }
    Shortcut {
        sequence: "L"
        context: Qt.ApplicationShortcut
        enabled: !isTextInputActive
        onActivated: {
            if (!isRightPanelOpen) {
                activeNav = "radio"
                isRightPanelOpen = true
            } else {
                isRightPanelOpen = false
            }
        }
    }
    Shortcut {
        sequence: "Ctrl+L"
        context: Qt.ApplicationShortcut
        onActivated: {
            if (!isRightPanelOpen) {
                activeNav = "radio"
                isRightPanelOpen = true
            } else {
                isRightPanelOpen = false
            }
        }
    }
    Shortcut {
        sequence: "S"
        context: Qt.ApplicationShortcut
        enabled: !isTextInputActive
        onActivated: {
            if (app && app.playlist) {
                app.playlist.shuffle = !app.playlist.shuffle
                visModeToast.show(app.playlist.shuffle ? "Shuffle: On" : "Shuffle: Off")
            }
        }
    }
    Shortcut {
        sequence: "R"
        context: Qt.ApplicationShortcut
        enabled: !isTextInputActive
        onActivated: {
            if (app && app.playlist) {
                app.playlist.repeatMode = (app.playlist.repeatMode + 1) % 3
                var rNames = ["Repeat: Off", "Repeat: One", "Repeat: All"]
                visModeToast.show(rNames[app.playlist.repeatMode])
            }
        }
    }
    Shortcut { sequence: "Z"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: cycleSpeed() }
    Shortcut {
        sequence: "Y"
        context: Qt.ApplicationShortcut
        enabled: !isTextInputActive
        onActivated: {
            if (app) {
                app.setSubtitleVisible(!app.subtitleVisible)
                visModeToast.show(app.subtitleVisible ? "Subtitles: On" : "Subtitles: Off")
            }
        }
    }
    Shortcut { sequence: "Ctrl+P"; context: Qt.ApplicationShortcut; onActivated: togglePip() }
    Shortcut { sequence: "Left"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: { if (app) app.position = Math.max(0, app.position - 5000) } }
    Shortcut { sequence: "Right"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: { if (app) app.position = Math.min(app.duration, app.position + 5000) } }
    Shortcut { sequence: "Ctrl+R"; context: Qt.ApplicationShortcut; onActivated: { if (app) app.toggleRecording() } }
    Shortcut { sequence: "Up"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: { if (app) app.volume = Math.min(1.0, app.volume + 0.1) } }
    Shortcut { sequence: "Down"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: { if (app) app.volume = Math.max(0.0, app.volume - 0.1) } }
    Shortcut { sequence: "I"; context: Qt.ApplicationShortcut; enabled: !isTextInputActive; onActivated: mediaInfoVisible = !mediaInfoVisible }
    Shortcut { sequence: "Ctrl+I"; context: Qt.ApplicationShortcut; onActivated: mediaInfoVisible = !mediaInfoVisible }
    Shortcut {
        sequence: "-"
        context: Qt.ApplicationShortcut
        enabled: !isTextInputActive
        onActivated: {
            if (app) {
                app.subtitleDelay -= 100
                visModeToast.show("Subtitle Delay: " + app.subtitleDelay + " ms")
            }
        }
    }
    Shortcut {
        sequence: "="
        context: Qt.ApplicationShortcut
        enabled: !isTextInputActive
        onActivated: {
            if (app) {
                app.subtitleDelay += 100
                visModeToast.show("Subtitle Delay: " + app.subtitleDelay + " ms")
            }
        }
    }
    Shortcut {
        sequence: "A"
        context: Qt.ApplicationShortcut
        enabled: !isTextInputActive
        onActivated: {
            if (app) {
                var state = app.toggleABRepeat()
                visModeToast.show("A-B Repeat: " + state)
            }
        }
    }
    Shortcut {
        sequence: "]"
        context: Qt.ApplicationShortcut
        enabled: !isTextInputActive
        onActivated: {
            window.videoBrightness = Math.min(1.0, window.videoBrightness + 0.1)
            visModeToast.show("Brightness: " + Math.round(window.videoBrightness * 100) + "%")
        }
    }
    Shortcut {
        sequence: "["
        context: Qt.ApplicationShortcut
        enabled: !isTextInputActive
        onActivated: {
            window.videoBrightness = Math.max(-1.0, window.videoBrightness - 0.1)
            visModeToast.show("Brightness: " + Math.round(window.videoBrightness * 100) + "%")
        }
    }
    Shortcut {
        sequence: "Ctrl+]"
        context: Qt.ApplicationShortcut
        onActivated: {
            window.videoContrast = Math.min(1.0, window.videoContrast + 0.1)
            visModeToast.show("Contrast: " + Math.round(window.videoContrast * 100) + "%")
        }
    }
    Shortcut {
        sequence: "Ctrl+["
        context: Qt.ApplicationShortcut
        onActivated: {
            window.videoContrast = Math.max(-1.0, window.videoContrast - 0.1)
            visModeToast.show("Contrast: " + Math.round(window.videoContrast * 100) + "%")
        }
    }
    Shortcut {
        sequence: "Shift+]"
        context: Qt.ApplicationShortcut
        onActivated: {
            window.videoSaturation = Math.min(1.0, window.videoSaturation + 0.1)
            visModeToast.show("Saturation: " + Math.round(window.videoSaturation * 100) + "%")
        }
    }
    Shortcut {
        sequence: "Shift+["
        context: Qt.ApplicationShortcut
        onActivated: {
            window.videoSaturation = Math.max(-1.0, window.videoSaturation - 0.1)
            visModeToast.show("Saturation: " + Math.round(window.videoSaturation * 100) + "%")
        }
    }
    Shortcut {
        sequence: "Ctrl+0"
        context: Qt.ApplicationShortcut
        onActivated: {
            window.videoBrightness = 0.0
            window.videoContrast = 0.0
            window.videoSaturation = 0.0
            visModeToast.show("Video Filters: Reset")
        }
    }
    Shortcut { sequence: "Escape"; context: Qt.ApplicationShortcut; onActivated: {
        if (openUrlDialog.visible) openUrlDialog.close()
        else if (updateDialog.visible) updateDialog.close()
        else if (settingsDialog.visible) settingsDialog.close()
        else if (aboutDialog.visible) aboutDialog.close()
        else if (mediaInfoVisible) mediaInfoVisible = false
        else if (eqVisible) eqVisible = false
        else if (pipMode) togglePip()
        else if (window.visibility === Window.FullScreen) window.showNormal()
    } }
}
