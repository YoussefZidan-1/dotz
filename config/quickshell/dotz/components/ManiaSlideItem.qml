import QtQuick
import qs.theme

// Ultra-smooth GPU-accelerated Mania slide wrapper using pure `transform: Translate`
// (zero layout recalculations!) so every element inside a view can cascade in
// independently at its own speed & delay with expressive OutBack overshoot.
Item {
    id: root

    property int token: 0          // bump to replay entrance animation
    property int dir: 1            // +1 slides in from right, -1 from left
    property int delay: 0          // stagger ms
    property int duration: 280
    property real distance: 72
    property real overshoot: 1.25
    property bool active: true
    default property alias content: inner.data

    property real tx: 0
    property real op: 1

    onTokenChanged: {
        if (active) replay()
    }
    onActiveChanged: {
        if (active) replay()
    }

    function replay() {
        anim.stop()
        if (Config.reducedMotion) {
            root.tx = 0
            root.op = 1
            return
        }
        root.tx = root.dir * root.distance
        root.op = 0
        anim.start()
    }

    transform: Translate { x: root.tx }
    opacity: root.op

    SequentialAnimation {
        id: anim
        PauseAnimation { duration: root.delay }
        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "tx"
                to: 0
                duration: root.duration
                easing.type: Easing.OutBack
                easing.overshoot: root.overshoot
            }
            NumberAnimation {
                target: root
                property: "op"
                to: 1
                duration: Math.max(120, Math.round(root.duration * 0.65))
                easing.type: Easing.OutCubic
            }
        }
    }

    Item {
        id: inner
        anchors.fill: parent
    }
}
