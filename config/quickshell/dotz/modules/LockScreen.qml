import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Services.UPower
import Quickshell.Wayland
import qs.theme
import qs.components
import qs.services

// Expressive Sonic Mania native Wayland Lock Screen (WlSessionLock + PAM):
// - Deep midnight Sonic Mania starfield with twinkling pixel stars and
//   counter-rotating golden/amber/cobalt/slate geometric rings
// - Giant centered Sonic Mania EggTV clock with hard black 3D shadow + date ribbon
// - Real PAM authentication (uses /etc/pam.d/hyprlock -> login)
// - Every typed character spawns an animated vector ○ (Circle) × (Cross)
//   □ (Square) △ (Triangle) glyph with spring pop, spin, shockwave ring,
//   and trailing colored offset shadow!
// - Wrong password shakes & scatters all glyphs; success triggers STAGE CLEAR
//   ring burst straight back to your desktop.
Item {
    id: win

    readonly property bool isLocked: ShellState.locked
    readonly property string userName: Quickshell.env("USER") || "USER"
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery !== null && battery.percentage > 0
    readonly property bool charging: hasBattery && (battery.state === 1 || battery.state === 5)

    // Shared auth & glyph state (lives above per-monitor lock surfaces)
    property string password: ""
    property string pendingPassword: ""
    property bool authenticating: false
    property bool unlocking: false
    property bool entered: false
    property string statusText: "ENTER PASSWORD"
    property bool statusError: false
    property bool capsLockOn: false
    property string kbLayout: ""
    property string pamConfig: "hyprlock"
    property bool pamPromptPending: false
    property int glyphCounter: 0
    property int lastKind: -1
    property int shakeToken: 0
    property int scatterToken: 0
    property int unlockBurstToken: 0
    property int failCount: 0

    // Max visible glyphs kept animated inside the bar; extra chars show +N badge
    readonly property int maxVisibleGlyphs: 16

    // Color & shape palette for ○ (0), × (1), □ (2), △ (3)
    readonly property var shapePalette: [
        { fill: "#FF2848", shadow: "#C80800" }, // ○ Circle
        { fill: "#28D8FF", shadow: "#0028D8" }, // × Cross
        { fill: "#FF52C8", shadow: "#A80078" }, // □ Square
        { fill: "#20E860", shadow: "#007828" }  // △ Triangle
    ]

    ListModel {
        id: glyphModel
    }

    Process {
        id: pamDetectProc
        command: ["sh", "-c", "for c in hyprlock login system-auth; do [ -f /etc/pam.d/$c ] && { printf '%s' \"$c\"; exit 0; }; done; printf 'login'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const c = (this.text || "").trim()
                if (c.length > 0) win.pamConfig = c
            }
        }
    }

    Process {
        id: kbStateProc
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                const raw = (this.text || "").trim()
                if (!raw) return
                try {
                    const d = JSON.parse(raw)
                    const kbs = Array.isArray(d.keyboards) ? d.keyboards : []
                    const mainKb = kbs.find(k => k.main) || kbs[0]
                    if (mainKb) {
                        win.capsLockOn = !!mainKb.capsLock
                        const lay = String(mainKb.active_keymap || "")
                        win.kbLayout = lay.length > 0 ? lay.split(" ")[0].slice(0, 3).toUpperCase() : ""
                    }
                } catch (e) {}
            }
        }
    }

    Timer {
        id: kbPollTimer
        interval: 600
        repeat: true
        running: win.isLocked
        triggeredOnStart: true
        onTriggered: { if (!kbStateProc.running) kbStateProc.running = true }
    }

    Component.onCompleted: {
        if (!pamDetectProc.running) pamDetectProc.running = true
        if (isLocked) {
            win.resetState()
            sessionLock.locked = true
            enterTimer.restart()
        }
    }

    onIsLockedChanged: {
        if (isLocked) {
            win.resetState()
            sessionLock.locked = true
            enterTimer.restart()
        } else {
            enterTimer.stop()
            unlockTimer.stop()
            win.entered = false
            win.unlocking = false
            win.password = ""
            win.pendingPassword = ""
            glyphModel.clear()
            if (pam.active) pam.abort()
            sessionLock.locked = false
        }
    }

    function resetState() {
        win.password = ""
        win.pendingPassword = ""
        win.authenticating = false
        win.unlocking = false
        win.statusText = "ENTER PASSWORD"
        win.statusError = false
        win.failCount = 0
        glyphModel.clear()
        if (pam.active) pam.abort()
    }

    function nextShapeKind() {
        // Alternate playfully across ○ × □ △ with slight randomness, never repeating twice in a row
        const next = (win.glyphCounter % 4 === 0 && win.glyphCounter > 0)
            ? (win.lastKind + 1 + Math.floor(Math.random() * 3)) % 4
            : (win.lastKind + 1) % 4
        win.lastKind = next
        return next
    }

    function appendText(txt) {
        if (win.authenticating || win.unlocking) return
        if (win.statusError) {
            win.statusError = false
            win.statusText = "ENTER PASSWORD"
        }
        for (let i = 0; i < txt.length; i++) {
            const code = txt.charCodeAt(i)
            if (code < 32 || code === 127) continue
            win.password += txt[i]
            win.glyphCounter++
            const kind = win.nextShapeKind()
            glyphModel.append({
                gid: win.glyphCounter,
                kind: kind,
                spinDir: (win.glyphCounter % 2 === 0) ? 1 : -1,
                fromTop: (win.glyphCounter % 2 === 0)
            })
        }
    }

    function backspace() {
        if (win.authenticating || win.unlocking || win.password.length === 0) return
        win.password = win.password.slice(0, -1)
        if (glyphModel.count > 0) {
            glyphModel.remove(glyphModel.count - 1)
        }
    }

    function clearAll() {
        if (win.authenticating || win.unlocking) return
        win.password = ""
        if (glyphModel.count > 0) {
            win.scatterToken++
            clearDelay.restart()
        }
    }

    function submit() {
        if (win.unlocking) return
        // Multi-step PAM prompt (e.g. OTP/2FA): respond directly to the active session.
        if (win.pamPromptPending && pam.active && pam.responseRequired) {
            const otp = win.password
            win.password = ""
            win.pamPromptPending = false
            win.statusError = false
            win.statusText = "VERIFYING..."
            glyphModel.clear()
            pam.respond(otp)
            return
        }
        if (win.authenticating) return
        if (win.password.length === 0) {
            win.statusText = "TYPE PASSWORD!"
            win.statusError = true
            win.shakeToken++
            return
        }
        win.authenticating = true
        win.statusError = false
        win.statusText = "VERIFYING..."
        win.pendingPassword = win.password
        win.password = ""
        if (pam.active) {
            pam.abort()
            pamStartTimer.restart()
            return
        }
        win._beginPam()
    }

    function _beginPam() {
        if (!pam.start()) {
            win.pendingPassword = ""
            win.authenticating = false
            win.triggerFail("PAM START FAILED")
        }
    }

    Timer {
        id: pamStartTimer
        interval: 60
        onTriggered: if (win.authenticating) win._beginPam()
    }

    function triggerFail(msg) {
        win.authenticating = false
        win.pendingPassword = ""
        win.password = ""
        win.failCount++
        win.statusText = msg
        win.statusError = true
        win.shakeToken++
        win.scatterToken++
        clearDelay.restart()
        statusResetTimer.restart()
    }

    function startUnlock() {
        win.authenticating = false
        win.pendingPassword = ""
        win.password = ""
        win.unlocking = true
        win.statusError = false
        win.statusText = "STAGE CLEAR!"
        win.unlockBurstToken++
        unlockTimer.restart()
    }

    Timer {
        id: enterTimer
        interval: 40
        onTriggered: win.entered = true
    }

    Timer {
        id: clearDelay
        interval: 340
        onTriggered: glyphModel.clear()
    }

    Timer {
        id: statusResetTimer
        interval: 2200
        onTriggered: {
            if (!win.authenticating && !win.unlocking && win.statusError) {
                win.statusError = false
                win.statusText = "ENTER PASSWORD"
            }
        }
    }

    Timer {
        id: unlockTimer
        interval: 540
        onTriggered: {
            ShellState.unlockScreen()
        }
    }

    PamContext {
        id: pam
        config: win.pamConfig
        user: win.userName

        onResponseRequiredChanged: {
            if (!pam.responseRequired || !win.authenticating) return
            if (win.pendingPassword.length > 0) {
                const pw = win.pendingPassword
                win.pendingPassword = ""
                pam.respond(pw)
            } else {
                // Multi-step PAM challenge (e.g. OTP / 2FA)
                win.pamPromptPending = true
                win.statusError = false
                const msg = String(pam.message || "ENTER CODE").trim().toUpperCase()
                win.statusText = msg.length > 0 ? msg : "ENTER CODE"
                glyphModel.clear()
            }
        }

        onCompleted: (result) => {
            win.pamPromptPending = false
            if (result === PamResult.Success) {
                win.startUnlock()
            } else if (result === PamResult.MaxTries) {
                win.triggerFail("TOO MANY TRIES!")
            } else if (result === PamResult.Failed) {
                win.triggerFail("ACCESS DENIED!")
            } else {
                win.triggerFail("AUTH ERROR")
            }
        }

        onError: (err) => {
            win.pamPromptPending = false
            win.triggerFail(PamError.toString(err).toUpperCase())
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: false

        WlSessionLockSurface {
            id: surf
            color: Theme.night

            readonly property real uiScale: Math.max(0.68, Math.min(1.12, Math.min(width / 1280, height / 760)))
            readonly property real boxW: Math.round(Math.min(Math.max(280, width - 48), 540 * uiScale))
            readonly property real boxH: Math.round(68 * uiScale)
            readonly property int visCount: Math.min(glyphModel.count, win.maxVisibleGlyphs)
            readonly property int startIdx: Math.max(0, glyphModel.count - win.maxVisibleGlyphs)
            readonly property real extraChars: Math.max(0, glyphModel.count - win.maxVisibleGlyphs)
            readonly property real baseGlyphSz: Math.round(28 * uiScale)
            readonly property real slotStep: visCount > 0 ? Math.min(baseGlyphSz + Math.round(8 * uiScale), (boxW - Math.round(76 * uiScale)) / Math.max(1, visCount)) : baseGlyphSz

            property real shakeX: 0
            property real flashOpacity: 0
            property real burstScale: 0.15
            property real burstOpacity: 0

            Component.onCompleted: keySink.forceActiveFocus()

            SequentialAnimation {
                id: shakeAnim
                NumberAnimation { target: surf; property: "shakeX"; to: -20; duration: 55; easing.type: Easing.OutCubic }
                NumberAnimation { target: surf; property: "shakeX"; to: 18; duration: 68; easing.type: Easing.InOutSine }
                NumberAnimation { target: surf; property: "shakeX"; to: -13; duration: 66; easing.type: Easing.InOutSine }
                NumberAnimation { target: surf; property: "shakeX"; to: 8; duration: 62; easing.type: Easing.InOutSine }
                NumberAnimation { target: surf; property: "shakeX"; to: -4; duration: 56; easing.type: Easing.InOutSine }
                NumberAnimation { target: surf; property: "shakeX"; to: 0; duration: 75; easing.type: Easing.OutCubic }
            }

            SequentialAnimation {
                id: redFlashAnim
                NumberAnimation { target: surf; property: "flashOpacity"; to: 0.34; duration: 90; easing.type: Easing.OutCubic }
                NumberAnimation { target: surf; property: "flashOpacity"; to: 0.0; duration: 360; easing.type: Easing.OutExpo }
            }

            ParallelAnimation {
                id: unlockBurstAnim
                NumberAnimation { target: surf; property: "burstScale"; from: 0.12; to: 2.8; duration: 520; easing.type: Easing.OutExpo }
                NumberAnimation { target: surf; property: "burstOpacity"; from: 0.96; to: 0.0; duration: 520; easing.type: Easing.OutCubic }
            }

            Connections {
                target: win
                function onShakeTokenChanged() {
                    shakeAnim.restart()
                    redFlashAnim.restart()
                }
                function onUnlockBurstTokenChanged() {
                    unlockBurstAnim.restart()
                }
            }

            Item {
                id: keySink
                anchors.fill: parent
                focus: true
                opacity: win.unlocking ? 0.0 : (win.entered ? 1.0 : 0.0)
                scale: win.unlocking ? 1.06 : 1.0

                Behavior on opacity { NumberAnimation { duration: win.unlocking ? 460 : 320; easing.type: win.unlocking ? Easing.InOutCubic : Easing.OutCubic } }
                Behavior on scale { NumberAnimation { duration: 480; easing.type: Easing.OutExpo } }

                Keys.onPressed: (ev) => {
                    if (ev.key === Qt.Key_CapsLock) {
                        if (!kbStateProc.running) kbStateProc.running = true
                        ev.accepted = true
                        return
                    }
                    if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter) {
                        if (!ev.isAutoRepeat) win.submit()
                        ev.accepted = true
                    } else if (ev.key === Qt.Key_Backspace) {
                        if (ev.modifiers & Qt.ControlModifier) win.clearAll()
                        else win.backspace()
                        ev.accepted = true
                    } else if (ev.key === Qt.Key_U && (ev.modifiers & Qt.ControlModifier)) {
                        win.clearAll()
                        ev.accepted = true
                    } else if (ev.key === Qt.Key_Escape) {
                        win.clearAll()
                        ev.accepted = true
                    } else if (ev.text && ev.text.length > 0 && !(ev.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                        win.appendText(ev.text)
                        ev.accepted = true
                    }
                }

                // 1) Deep midnight sky gradient + diagonal Mania corner slashes
                Rectangle {
                    anchors.fill: parent
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "#03031A" }
                        GradientStop { position: 0.52; color: "#080C3A" }
                        GradientStop { position: 1.0; color: "#050424" }
                    }
                }

                // Subtle slanted speed-band corners in royal blue & crimson
                Shape {
                    anchors.fill: parent
                    opacity: 0.22
                    ShapePath {
                        fillColor: Theme.blue
                        strokeWidth: 0
                        startX: 0; startY: 0
                        PathLine { x: surf.width * 0.24; y: 0 }
                        PathLine { x: surf.width * 0.08; y: surf.height }
                        PathLine { x: 0; y: surf.height }
                        PathLine { x: 0; y: 0 }
                    }
                    ShapePath {
                        fillColor: Theme.crimson
                        strokeWidth: 0
                        startX: surf.width * 0.92; startY: 0
                        PathLine { x: surf.width; y: 0 }
                        PathLine { x: surf.width; y: surf.height }
                        PathLine { x: surf.width * 0.78; y: surf.height }
                        PathLine { x: surf.width * 0.92; y: 0 }
                    }
                }

                // 2) Twinkling retro pixel stars across the lock canvas
                Repeater {
                    model: 34
                    Item {
                        required property int index
                        readonly property real rx: ((index * 197 + 41) % 97) / 97.0
                        readonly property real ry: ((index * 313 + 73) % 89) / 89.0
                        readonly property int sz: (index % 5 === 0) ? 6 : ((index % 3 === 0) ? 4 : 3)
                        readonly property color starCol: (index % 6 === 0) ? Theme.gold : ((index % 4 === 0) ? Theme.cyan : Theme.white)

                        x: Math.round(rx * surf.width)
                        y: Math.round(ry * surf.height)
                        width: sz
                        height: sz

                        Rectangle {
                            anchors.fill: parent
                            color: parent.starCol
                            opacity: 0.25
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                running: surf.visible && !Config.reducedMotion
                                PauseAnimation { duration: (index * 211) % 1800 }
                                NumberAnimation { to: 0.95; duration: 680 + (index * 97) % 700; easing.type: Easing.InOutSine }
                                NumberAnimation { to: 0.18; duration: 760 + (index * 131) % 700; easing.type: Easing.InOutSine }
                            }
                        }
                    }
                }

                // 3) Giant counter-rotating Sonic Mania ring motif behind the clock
                Item {
                    id: lockRings
                    anchors.centerIn: parent
                    readonly property real d: Math.min(surf.width * 0.74, surf.height * 0.80, 740)
                    width: d
                    height: d
                    scale: win.unlocking ? 1.65 : (win.entered ? 1.0 : 0.62)
                    opacity: win.entered ? (win.unlocking ? 0.0 : 0.42) : 0.0

                    Behavior on scale { NumberAnimation { duration: win.unlocking ? 500 : 680; easing.type: Easing.OutExpo } }
                    Behavior on opacity { NumberAnimation { duration: win.unlocking ? 440 : 520; easing.type: Easing.OutCubic } }

                    // Outer slate-blue dashed ring (pure GPU Shape, zero 740x740 Canvas FBO)
                    Item {
                        id: outerLockRing
                        anchors.fill: parent
                        readonly property real cx: width / 2
                        readonly property real r: width * 0.46
                        readonly property real lw: Math.max(8, width * 0.018)
                        Shape {
                            anchors.fill: parent
                            ShapePath { fillColor: "transparent"; strokeColor: Theme.ringSlate; strokeWidth: outerLockRing.lw; capStyle: ShapePath.FlatCap; PathAngleArc { centerX: outerLockRing.cx; centerY: outerLockRing.cx; radiusX: outerLockRing.r; radiusY: outerLockRing.r; startAngle: 9.167; sweepAngle: 71.665 } }
                            ShapePath { fillColor: "transparent"; strokeColor: Theme.ringSlate; strokeWidth: outerLockRing.lw; capStyle: ShapePath.FlatCap; PathAngleArc { centerX: outerLockRing.cx; centerY: outerLockRing.cx; radiusX: outerLockRing.r; radiusY: outerLockRing.r; startAngle: 99.167; sweepAngle: 71.665 } }
                            ShapePath { fillColor: "transparent"; strokeColor: Theme.ringSlate; strokeWidth: outerLockRing.lw; capStyle: ShapePath.FlatCap; PathAngleArc { centerX: outerLockRing.cx; centerY: outerLockRing.cx; radiusX: outerLockRing.r; radiusY: outerLockRing.r; startAngle: 189.167; sweepAngle: 71.665 } }
                            ShapePath { fillColor: "transparent"; strokeColor: Theme.ringSlate; strokeWidth: outerLockRing.lw; capStyle: ShapePath.FlatCap; PathAngleArc { centerX: outerLockRing.cx; centerY: outerLockRing.cx; radiusX: outerLockRing.r; radiusY: outerLockRing.r; startAngle: 279.167; sweepAngle: 71.665 } }
                        }
                        RotationAnimation on rotation {
                            from: 0; to: 360; duration: 42000; loops: Animation.Infinite
                            running: surf.visible && !Config.reducedMotion
                        }
                    }

                    // Inner golden-amber segmented ring (pure GPU Shape)
                    Item {
                        id: innerLockRing
                        anchors.centerIn: parent
                        width: parent.width * 0.74
                        height: width
                        readonly property real cx: width / 2
                        readonly property real r: width * 0.45
                        readonly property real lw: Math.max(10, width * 0.028)
                        Shape {
                            anchors.fill: parent
                            ShapePath { fillColor: "transparent"; strokeColor: Theme.ringAmber; strokeWidth: innerLockRing.lw; capStyle: ShapePath.FlatCap; PathAngleArc { centerX: innerLockRing.cx; centerY: innerLockRing.cx; radiusX: innerLockRing.r; radiusY: innerLockRing.r; startAngle: 9.648; sweepAngle: 77.184 } }
                            ShapePath { fillColor: "transparent"; strokeColor: Theme.ringAmber; strokeWidth: innerLockRing.lw; capStyle: ShapePath.FlatCap; PathAngleArc { centerX: innerLockRing.cx; centerY: innerLockRing.cx; radiusX: innerLockRing.r; radiusY: innerLockRing.r; startAngle: 126.63; sweepAngle: 78.39 } }
                            ShapePath { fillColor: "transparent"; strokeColor: Theme.ringAmber; strokeWidth: innerLockRing.lw; capStyle: ShapePath.FlatCap; PathAngleArc { centerX: innerLockRing.cx; centerY: innerLockRing.cx; radiusX: innerLockRing.r; radiusY: innerLockRing.r; startAngle: 247.23; sweepAngle: 84.42 } }
                        }
                        RotationAnimation on rotation {
                            from: 360; to: 0; duration: 24000; loops: Animation.Infinite
                            running: surf.visible && !Config.reducedMotion
                        }
                    }

                    // Orbiting Mania diamond gems
                    Repeater {
                        model: 4
                        Item {
                            required property int index
                            anchors.fill: parent
                            rotation: index * 90
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 4
                                width: Math.round(16 * surf.uiScale)
                                height: width
                                color: index % 2 === 0 ? Theme.gold : Theme.red
                                border.color: Theme.ink
                                border.width: 2
                                rotation: 45
                            }
                            RotationAnimation on rotation {
                                from: index * 90; to: index * 90 + 360; duration: 28000; loops: Animation.Infinite
                                running: surf.visible && !Config.reducedMotion
                            }
                        }
                    }
                }

                // Red flash overlay on wrong password
                Rectangle {
                    anchors.fill: parent
                    color: Theme.red
                    opacity: surf.flashOpacity
                }

                // Click anywhere to keep keyboard focus locked on keySink
                MouseArea {
                    anchors.fill: parent
                    onClicked: keySink.forceActiveFocus()
                }

                // Top status strip (battery only if present — real hardware data!)
                Row {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: Math.round(22 * surf.uiScale)
                    anchors.rightMargin: Math.round(26 * surf.uiScale)
                    spacing: 12
                    visible: win.hasBattery

                    Slant {
                        width: batLbl.implicitWidth + 32
                        height: Math.round(28 * surf.uiScale)
                        slant: 8
                        fill: Theme.ink
                        borderColor: win.charging ? Theme.cyan : Theme.gold
                        borderWidth: 2
                        shadowVisible: false

                        CutoutText {
                            id: batLbl
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: -2
                            text: (win.charging ? "CHG " : "BAT ") + Math.round((win.battery ? win.battery.percentage : 0) * 100) + "%"
                            color: win.charging ? Theme.cyan : (win.battery && win.battery.percentage < 0.2 ? Theme.red : Theme.gold)
                            outlineColor: Theme.ink
                            shadowColor: Theme.ink
                            outlineWidth: 1.8
                            shadowX: 1
                            shadowY: 1.5
                            shadowSteps: 1
                            font.family: Theme.logoFamily
                            font.pixelSize: Math.max(11, Math.round(13 * surf.uiScale))
                        }
                    }
                }

                // 4) CENTER STAGE: GPU-accelerated curved entrance (zero relayout jitter!)
                Column {
                    id: centerStage
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -Math.round(8 * surf.uiScale)
                    width: Math.min(surf.width - 36, Math.round(820 * surf.uiScale))
                    spacing: Math.round(16 * surf.uiScale)
                    opacity: win.entered ? 1 : 0
                    scale: win.entered ? 1.0 : 0.92
                    transform: Translate {
                        y: win.entered ? 0 : Math.round(52 * surf.uiScale)
                        Behavior on y { NumberAnimation { duration: 540; easing.type: Easing.OutExpo } }
                    }
                    Behavior on opacity { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: 520; easing.type: Easing.OutBack; easing.overshoot: 1.15 } }

                    // BIG CENTERED CLOCK (Sonic Mania EggTV + bold black 3D shadow!)
                    Item {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: clockRow.implicitWidth
                        height: clockRow.implicitHeight
                        scale: win.unlocking ? 1.15 : 1.0
                        transform: Translate {
                            y: win.unlocking ? -52 : 0
                            Behavior on y { NumberAnimation { duration: 360; easing.type: Easing.InCubic } }
                        }
                        Behavior on scale { SpringAnimation { spring: 5.0; damping: 0.35 } }

                        Row {
                            id: clockRow
                            anchors.centerIn: parent
                            spacing: Math.round(4 * surf.uiScale)

                            CutoutText {
                                text: Time.use24h ? Time.hh : Time.hh12
                                color: Theme.gold
                                bottomColor: Theme.goldDeep
                                outlineColor: Theme.ink
                                shadowColor: Theme.ink
                                outlineWidth: Math.max(3, Math.round(5 * surf.uiScale))
                                shadowX: Math.round(4 * surf.uiScale)
                                shadowY: Math.round(6 * surf.uiScale)
                                shadowSteps: 3
                                font.family: Theme.titleFamily
                                font.pixelSize: Math.max(62, Math.round(122 * surf.uiScale))
                                font.letterSpacing: 3
                            }

                            CutoutText {
                                text: ":"
                                color: Theme.gold
                                bottomColor: Theme.goldDeep
                                outlineColor: Theme.ink
                                shadowColor: Theme.ink
                                outlineWidth: Math.max(3, Math.round(5 * surf.uiScale))
                                shadowX: Math.round(4 * surf.uiScale)
                                shadowY: Math.round(6 * surf.uiScale)
                                shadowSteps: 3
                                font.family: Theme.titleFamily
                                font.pixelSize: Math.max(62, Math.round(122 * surf.uiScale))
                                opacity: 1.0
                                SequentialAnimation on opacity {
                                    loops: Animation.Infinite
                                    running: surf.visible && !Config.reducedMotion && !win.unlocking
                                    NumberAnimation { to: 0.38; duration: 500; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 1.0; duration: 500; easing.type: Easing.InOutSine }
                                }
                            }

                            CutoutText {
                                text: Time.mm
                                color: Theme.gold
                                bottomColor: Theme.goldDeep
                                outlineColor: Theme.ink
                                shadowColor: Theme.ink
                                outlineWidth: Math.max(3, Math.round(5 * surf.uiScale))
                                shadowX: Math.round(4 * surf.uiScale)
                                shadowY: Math.round(6 * surf.uiScale)
                                shadowSteps: 3
                                font.family: Theme.titleFamily
                                font.pixelSize: Math.max(62, Math.round(122 * surf.uiScale))
                                font.letterSpacing: 3
                            }

                            CutoutText {
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: Math.round(14 * surf.uiScale)
                                text: Time.ss
                                color: Theme.cyan
                                bottomColor: Theme.blue
                                outlineColor: Theme.ink
                                shadowColor: Theme.ink
                                outlineWidth: Math.max(2, Math.round(3 * surf.uiScale))
                                shadowX: Math.round(2 * surf.uiScale)
                                shadowY: Math.round(3 * surf.uiScale)
                                shadowSteps: 2
                                font.family: Theme.titleFamily
                                font.pixelSize: Math.max(24, Math.round(44 * surf.uiScale))
                                font.letterSpacing: 1.5
                            }
                        }
                    }

                    // Date ribbon (cobalt hexagonal ManiaHeader!)
                    ManiaHeader {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Time.dateLong
                        minRibbonWidth: 0
                        maxRibbonWidth: Math.max(240, surf.width - 48)
                        fontSize: Math.max(16, Math.round(24 * surf.uiScale))
                        ribbonHeight: Math.round(30 * surf.uiScale)
                        pointSize: Math.round(18 * surf.uiScale)
                        trimThickness: Math.max(4, Math.round(5 * surf.uiScale))
                        sidePadding: Math.round(26 * surf.uiScale)
                        toothCount: 6
                    }

                    // Breathing spacer between Clock and Password bar
                    Item { width: 1; height: Math.round(26 * surf.uiScale) }

                    // Password container with user badge + expressive ○ × □ △ slot bar
                    Item {
                        id: pwArea
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: surf.boxW
                        height: surf.boxH + Math.round(28 * surf.uiScale)
                        transform: Translate { x: surf.shakeX }

                        // Trailing offset shadow behind password bar (smooth delayed parallax lag!)
                        Slant {
                            x: win.entered ? 7 : 22
                            y: Math.round(26 * surf.uiScale) + (win.entered ? 7 : 18)
                            width: surf.boxW
                            height: surf.boxH
                            slant: Math.round(18 * surf.uiScale)
                            fill: win.unlocking ? Theme.green : (win.statusError ? Theme.red : (win.authenticating ? Theme.cyan : Theme.crimson))
                            shadowVisible: false
                            Behavior on x { NumberAnimation { duration: 640; easing.type: Easing.OutExpo } }
                            Behavior on y { NumberAnimation { duration: 640; easing.type: Easing.OutExpo } }
                        }

                        // Main pure-black slanted password bar
                        Slant {
                            id: pwBar
                            x: 0
                            y: Math.round(26 * surf.uiScale)
                            width: surf.boxW
                            height: surf.boxH
                            slant: Math.round(18 * surf.uiScale)
                            fill: Theme.ink
                            borderColor: win.unlocking ? Theme.green : (win.statusError ? Theme.red : (win.authenticating ? Theme.cyan : Theme.gold))
                            borderWidth: 3.5
                            shadowVisible: false

                            // Placeholder prompt when empty
                            CutoutText {
                                anchors.centerIn: parent
                                visible: glyphModel.count === 0 && !win.authenticating && !win.unlocking
                                text: "TYPE PASSWORD..."
                                color: "#8A98C4"
                                outlineColor: Theme.ink
                                shadowColor: Theme.ink
                                outlineWidth: 1.8
                                shadowX: 1
                                shadowY: 1.5
                                shadowSteps: 1
                                font.family: Theme.logoFamily
                                font.pixelSize: Math.max(14, Math.round(20 * surf.uiScale))
                                font.letterSpacing: 1.6
                                SequentialAnimation on opacity {
                                    loops: Animation.Infinite
                                    running: glyphModel.count === 0 && surf.visible && !Config.reducedMotion
                                    NumberAnimation { to: 0.45; duration: 850; easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 1.0; duration: 850; easing.type: Easing.InOutSine }
                                }
                            }

                            // Verifying pulsing dots bar
                            Row {
                                anchors.centerIn: parent
                                spacing: 14
                                visible: win.authenticating
                                Repeater {
                                    model: 4
                                    Rectangle {
                                        required property int index
                                        width: Math.round(14 * surf.uiScale)
                                        height: width
                                        rotation: 45
                                        color: win.shapePalette[index].fill
                                        border.color: Theme.ink
                                        border.width: 2
                                        SequentialAnimation on scale {
                                            loops: Animation.Infinite
                                            running: win.authenticating && !Config.reducedMotion
                                            PauseAnimation { duration: index * 110 }
                                            NumberAnimation { to: 1.45; duration: 220; easing.type: Easing.OutCubic }
                                            NumberAnimation { to: 0.7; duration: 220; easing.type: Easing.InCubic }
                                        }
                                    }
                                }
                            }

                            // ANIMATED ○ × □ △ GLYPH STAGE!
                            Item {
                                id: glyphStage
                                anchors.centerIn: parent
                                visible: !win.authenticating
                                width: Math.max(0, surf.visCount * surf.slotStep)
                                height: surf.boxH

                                Repeater {
                                    model: glyphModel
                                    delegate: Item {
                                        id: gItem
                                        required property int index
                                        required property int gid
                                        required property int kind
                                        required property int spinDir
                                        required property bool fromTop

                                        readonly property bool inView: index >= surf.startIdx
                                        readonly property int visIdx: index - surf.startIdx
                                        readonly property var col: win.shapePalette[kind % 4]
                                        readonly property real sz: Math.min(surf.baseGlyphSz, Math.max(16, surf.slotStep * 0.80))

                                        property bool landed: false
                                        property bool scattering: false
                                        property real ringScale: 0.3
                                        property real ringOp: 0.9
                                        property real scatterX: 0
                                        property real scatterY: 0
                                        property real scatterRot: 0
                                        property real scatterOp: 1

                                        visible: inView
                                        x: visIdx * surf.slotStep + (surf.slotStep - sz) / 2
                                        y: (glyphStage.height - sz) / 2
                                        width: sz
                                        height: sz

                                        Behavior on x {
                                            NumberAnimation { duration: 240; easing.type: Easing.OutExpo }
                                        }

                                        Component.onCompleted: {
                                            landTimer.start()
                                            burstRingAnim.start()
                                        }

                                        Timer {
                                            id: landTimer
                                            interval: 12
                                            onTriggered: gItem.landed = true
                                        }

                                        ParallelAnimation {
                                            id: burstRingAnim
                                            NumberAnimation { target: gItem; property: "ringScale"; from: 0.35; to: 2.1; duration: 380; easing.type: Easing.OutExpo }
                                            NumberAnimation { target: gItem; property: "ringOp"; from: 0.9; to: 0.0; duration: 380; easing.type: Easing.OutCubic }
                                        }

                                        Connections {
                                            target: win
                                            function onScatterTokenChanged() {
                                                gItem.scattering = true
                                                gItem.scatterX = (gItem.visIdx - surf.visCount / 2) * 28 + (Math.random() - 0.5) * 40
                                                gItem.scatterY = 64 + Math.random() * 54
                                                gItem.scatterRot = gItem.spinDir * (140 + Math.random() * 140)
                                                gItem.scatterOp = 0
                                            }
                                            function onUnlockBurstTokenChanged() {
                                                gItem.scattering = true
                                                const rel = (gItem.visIdx - surf.visCount / 2)
                                                gItem.scatterX = rel * 48 + (rel >= 0 ? 36 : -36)
                                                gItem.scatterY = -80 - Math.random() * 70
                                                gItem.scatterRot = gItem.spinDir * 240
                                                gItem.scatterOp = 0
                                            }
                                        }

                                        opacity: gItem.scattering ? gItem.scatterOp : (gItem.landed ? 1 : 0)
                                        Behavior on opacity { NumberAnimation { duration: gItem.scattering ? 320 : 160; easing.type: gItem.scattering ? Easing.InCubic : Easing.OutCubic } }

                                        transform: Translate {
                                            x: gItem.scattering ? gItem.scatterX : 0
                                            y: gItem.scattering ? gItem.scatterY : (gItem.landed ? 0 : (gItem.fromTop ? -36 : 36))
                                            Behavior on x { NumberAnimation { duration: gItem.scattering ? 340 : 280; easing.type: gItem.scattering ? Easing.OutCubic : Easing.OutExpo } }
                                            Behavior on y { NumberAnimation { duration: gItem.scattering ? 360 : 300; easing.type: gItem.scattering ? Easing.InCubic : Easing.OutBack; easing.overshoot: 1.45 } }
                                        }

                                        // Shockwave ring spawned behind every new glyph!
                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: gItem.sz
                                            height: gItem.sz
                                            radius: width / 2
                                            color: "transparent"
                                            border.color: gItem.col.fill
                                            border.width: 2.5
                                            scale: gItem.ringScale
                                            opacity: gItem.ringOp
                                        }

                                        // Subtle idle arcade bob wave once landed
                                        Item {
                                            anchors.fill: parent
                                            transform: Translate {
                                                id: waveY
                                                y: 0
                                                SequentialAnimation on y {
                                                    loops: Animation.Infinite
                                                    running: gItem.landed && !gItem.scattering && surf.visible && !Config.reducedMotion
                                                    PauseAnimation { duration: (gItem.index * 90) % 720 }
                                                    NumberAnimation { to: -3.5; duration: 480; easing.type: Easing.InOutSine }
                                                    NumberAnimation { to: 3.5; duration: 480; easing.type: Easing.InOutSine }
                                                }
                                            }

                                            // Trailing offset shadow behind shape (moves slower than front glyph!)
                                            Item {
                                                x: 3
                                                y: 4
                                                width: gItem.sz
                                                height: gItem.sz
                                                opacity: 0.92
                                                scale: gItem.landed ? 1.0 : 0.25
                                                rotation: gItem.scattering ? gItem.scatterRot * 0.75 : (gItem.landed ? 0 : gItem.spinDir * -110)
                                                Behavior on scale { NumberAnimation { duration: 360; easing.type: Easing.OutExpo } }
                                                Behavior on rotation { NumberAnimation { duration: 380; easing.type: Easing.OutExpo } }

                                                Rectangle {
                                                    visible: gItem.kind === 0
                                                    anchors.centerIn: parent
                                                    width: gItem.sz * 0.86
                                                    height: width
                                                    radius: width / 2
                                                    color: "transparent"
                                                    border.color: gItem.col.shadow
                                                    border.width: Math.max(4, Math.round(gItem.sz * 0.21))
                                                }
                                                Shape {
                                                    visible: gItem.kind === 1
                                                    anchors.fill: parent
                                                    ShapePath {
                                                        fillColor: gItem.col.shadow
                                                        strokeWidth: 0
                                                        startX: gItem.sz * 0.24; startY: gItem.sz * 0.08
                                                        PathLine { x: gItem.sz * 0.50; y: gItem.sz * 0.34 }
                                                        PathLine { x: gItem.sz * 0.76; y: gItem.sz * 0.08 }
                                                        PathLine { x: gItem.sz * 0.92; y: gItem.sz * 0.24 }
                                                        PathLine { x: gItem.sz * 0.66; y: gItem.sz * 0.50 }
                                                        PathLine { x: gItem.sz * 0.92; y: gItem.sz * 0.76 }
                                                        PathLine { x: gItem.sz * 0.76; y: gItem.sz * 0.92 }
                                                        PathLine { x: gItem.sz * 0.50; y: gItem.sz * 0.66 }
                                                        PathLine { x: gItem.sz * 0.24; y: gItem.sz * 0.92 }
                                                        PathLine { x: gItem.sz * 0.08; y: gItem.sz * 0.76 }
                                                        PathLine { x: gItem.sz * 0.34; y: gItem.sz * 0.50 }
                                                        PathLine { x: gItem.sz * 0.08; y: gItem.sz * 0.24 }
                                                        PathLine { x: gItem.sz * 0.24; y: gItem.sz * 0.08 }
                                                    }
                                                }
                                                Rectangle {
                                                    visible: gItem.kind === 2
                                                    anchors.centerIn: parent
                                                    width: gItem.sz * 0.78
                                                    height: width
                                                    color: "transparent"
                                                    border.color: gItem.col.shadow
                                                    border.width: Math.max(4, Math.round(gItem.sz * 0.20))
                                                }
                                                Shape {
                                                    visible: gItem.kind === 3
                                                    anchors.fill: parent
                                                    ShapePath {
                                                        fillColor: gItem.col.shadow
                                                        strokeWidth: 0
                                                        startX: gItem.sz * 0.50; startY: gItem.sz * 0.08
                                                        PathLine { x: gItem.sz * 0.92; y: gItem.sz * 0.86 }
                                                        PathLine { x: gItem.sz * 0.08; y: gItem.sz * 0.86 }
                                                        PathLine { x: gItem.sz * 0.50; y: gItem.sz * 0.08 }
                                                    }
                                                }
                                            }

                                            // Front crisp vector glyph (springs FAST with overshoot!)
                                            Item {
                                                anchors.fill: parent
                                                scale: gItem.landed ? 1.0 : 0.15
                                                rotation: gItem.scattering ? gItem.scatterRot : (gItem.landed ? 0 : gItem.spinDir * -120)
                                                Behavior on scale { NumberAnimation { duration: 280; easing.type: Easing.OutBack; easing.overshoot: 1.65 } }
                                                Behavior on rotation { NumberAnimation { duration: 300; easing.type: Easing.OutBack; easing.overshoot: 1.3 } }

                                                // ○ CIRCLE (crisp bold ring)
                                                Rectangle {
                                                    visible: gItem.kind === 0
                                                    anchors.centerIn: parent
                                                    width: gItem.sz * 0.86
                                                    height: width
                                                    radius: width / 2
                                                    color: "transparent"
                                                    border.color: gItem.col.fill
                                                    border.width: Math.max(4, Math.round(gItem.sz * 0.21))
                                                }
                                                Rectangle {
                                                    visible: gItem.kind === 0
                                                    anchors.centerIn: parent
                                                    width: gItem.sz * 0.92
                                                    height: width
                                                    radius: width / 2
                                                    color: "transparent"
                                                    border.color: Theme.ink
                                                    border.width: 2
                                                }

                                                // × CROSS (bold arcade X)
                                                Shape {
                                                    visible: gItem.kind === 1
                                                    anchors.fill: parent
                                                    ShapePath {
                                                        fillColor: gItem.col.fill
                                                        strokeColor: Theme.ink
                                                        strokeWidth: 2
                                                        joinStyle: ShapePath.MiterJoin
                                                        startX: gItem.sz * 0.24; startY: gItem.sz * 0.08
                                                        PathLine { x: gItem.sz * 0.50; y: gItem.sz * 0.34 }
                                                        PathLine { x: gItem.sz * 0.76; y: gItem.sz * 0.08 }
                                                        PathLine { x: gItem.sz * 0.92; y: gItem.sz * 0.24 }
                                                        PathLine { x: gItem.sz * 0.66; y: gItem.sz * 0.50 }
                                                        PathLine { x: gItem.sz * 0.92; y: gItem.sz * 0.76 }
                                                        PathLine { x: gItem.sz * 0.76; y: gItem.sz * 0.92 }
                                                        PathLine { x: gItem.sz * 0.50; y: gItem.sz * 0.66 }
                                                        PathLine { x: gItem.sz * 0.24; y: gItem.sz * 0.92 }
                                                        PathLine { x: gItem.sz * 0.08; y: gItem.sz * 0.76 }
                                                        PathLine { x: gItem.sz * 0.34; y: gItem.sz * 0.50 }
                                                        PathLine { x: gItem.sz * 0.08; y: gItem.sz * 0.24 }
                                                        PathLine { x: gItem.sz * 0.24; y: gItem.sz * 0.08 }
                                                    }
                                                }

                                                // □ SQUARE (bold hollow neon square)
                                                Rectangle {
                                                    visible: gItem.kind === 2
                                                    anchors.centerIn: parent
                                                    width: gItem.sz * 0.78
                                                    height: width
                                                    color: "transparent"
                                                    border.color: gItem.col.fill
                                                    border.width: Math.max(4, Math.round(gItem.sz * 0.20))
                                                }
                                                Rectangle {
                                                    visible: gItem.kind === 2
                                                    anchors.centerIn: parent
                                                    width: gItem.sz * 0.86
                                                    height: width
                                                    color: "transparent"
                                                    border.color: Theme.ink
                                                    border.width: 2
                                                }

                                                // △ TRIANGLE (crisp hollow-accent arcade triangle)
                                                Shape {
                                                    visible: gItem.kind === 3
                                                    anchors.fill: parent
                                                    ShapePath {
                                                        fillColor: gItem.col.fill
                                                        strokeColor: Theme.ink
                                                        strokeWidth: 2
                                                        joinStyle: ShapePath.MiterJoin
                                                        startX: gItem.sz * 0.50; startY: gItem.sz * 0.08
                                                        PathLine { x: gItem.sz * 0.92; y: gItem.sz * 0.86 }
                                                        PathLine { x: gItem.sz * 0.08; y: gItem.sz * 0.86 }
                                                        PathLine { x: gItem.sz * 0.50; y: gItem.sz * 0.08 }
                                                    }
                                                    ShapePath {
                                                        fillColor: Theme.ink
                                                        strokeWidth: 0
                                                        startX: gItem.sz * 0.50; startY: gItem.sz * 0.42
                                                        PathLine { x: gItem.sz * 0.67; y: gItem.sz * 0.72 }
                                                        PathLine { x: gItem.sz * 0.33; y: gItem.sz * 0.72 }
                                                        PathLine { x: gItem.sz * 0.50; y: gItem.sz * 0.42 }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Overflow counter badge if password exceeds 16 visible glyphs
                            Slant {
                                visible: surf.extraChars > 0 && !win.authenticating
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                width: extraLbl.implicitWidth + 18
                                height: 22
                                slant: 6
                                fill: Theme.blue
                                borderColor: Theme.ink
                                borderWidth: 1.5
                                shadowVisible: false

                                CutoutText {
                                    id: extraLbl
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: -1
                                    text: "+" + surf.extraChars
                                    color: Theme.gold
                                    outlineColor: Theme.ink
                                    shadowColor: Theme.ink
                                    outlineWidth: 1.5
                                    shadowX: 1
                                    shadowY: 1
                                    shadowSteps: 1
                                    font.family: Theme.logoFamily
                                    font.pixelSize: 11
                                }
                            }
                        }

                        // Protruding USER badge on top-left of password bar
                        Slant {
                            x: Math.round(18 * surf.uiScale)
                            y: 0
                            width: userLbl.implicitWidth + 32
                            height: Math.round(28 * surf.uiScale)
                            slant: 8
                            fill: Theme.blue
                            borderColor: Theme.ink
                            borderWidth: 2
                            shadowVisible: false

                            CutoutText {
                                id: userLbl
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: -2
                                text: win.userName
                                uppercase: true
                                color: Theme.gold
                                outlineColor: Theme.ink
                                shadowColor: Theme.ink
                                outlineWidth: 2
                                shadowX: 1.2
                                shadowY: 1.5
                                shadowSteps: 1
                                font.family: Theme.logoFamily
                                font.pixelSize: Math.max(12, Math.round(15 * surf.uiScale))
                                font.letterSpacing: 1
                            }
                        }
                    }

                    // Dynamic status cutout label
                    CutoutText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: win.statusText
                        color: win.unlocking ? Theme.green : (win.statusError ? Theme.red : (win.authenticating ? Theme.cyan : Theme.white))
                        outlineColor: Theme.ink
                        shadowColor: Theme.ink
                        outlineWidth: 2.2
                        shadowX: 1.5
                        shadowY: 2
                        shadowSteps: 1
                        font.family: Theme.logoFamily
                        font.pixelSize: Math.max(13, Math.round(17 * surf.uiScale))
                        font.letterSpacing: 1.4
                    }

                    // Subtle keyboard hint line
                    CutoutText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "ENTER: UNLOCK   /   BACKSPACE: DELETE   /   ESC: CLEAR"
                        color: Theme.muted
                        outlineColor: Theme.ink
                        shadowColor: Theme.ink
                        outlineWidth: 1.6
                        shadowX: 1
                        shadowY: 1.5
                        shadowSteps: 1
                        font.family: Theme.monoFamily
                        font.pixelSize: Math.max(10, Math.round(11 * surf.uiScale))
                    }
                }

                // Giant golden STAGE CLEAR unlock ring burst
                Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(surf.width, surf.height) * 0.55
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.color: Theme.gold
                    border.width: 18
                    scale: surf.burstScale
                    opacity: surf.burstOpacity
                }
            }
        }
    }
}
