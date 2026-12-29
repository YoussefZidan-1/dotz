pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs.theme

// Notification daemon with:
// 1) Stable ListModel (`activeModel`) for live toasts.
// 2) Persistent history (`historyModel`) saved to ~/.local/share/dotz/notifications.json
//    so notifications survive reboots until the user explicitly removes them.
// 3) Persistent `unreadCount` for the Bar bell icon badge.
Singleton {
    id: root

    property int nextUid: 1
    property int unreadCount: 0
    property var liveMap: ({})     // uid -> real Notification QObject
    property var mockActions: ({}) // uid -> array of { text, idx }
    property var _mockActionCbs: ({}) // uid -> array of callbacks for internal rich toasts
    property var _extIdToUid: ({}) // freedesktop notification.id -> uid (for replacesId updates!)
    property var mutedApps: ({})   // lowercased appName -> true (persisted!)
    property bool loaded: false
    property bool dnd: false
    property int dndRemainingSec: 0
    property bool _dndTimed: false

    readonly property string dndRemainingText: {
        if (!root.dnd) return "Off"
        if (!root._dndTimed) return "On"
        const s = Math.max(0, root.dndRemainingSec)
        const h = Math.floor(s / 3600)
        const m = Math.floor((s % 3600) / 60)
        const sec = s % 60
        if (h > 0) return h + "h " + m + "m"
        return m > 0 ? (m + "m " + (sec < 10 ? "0" : "") + sec + "s") : (sec + "s")
    }

    Timer {
        id: dndExpireTimer
        interval: 1000
        repeat: true
        running: root.dnd && root._dndTimed
        onTriggered: {
            root.dndRemainingSec = Math.max(0, root.dndRemainingSec - 1)
            if (root.dndRemainingSec === 0) {
                root._dndTimed = false
                root.dnd = false
            }
        }
    }

    function setDndForMinutes(mins) {
        const m = Math.round(Number(mins) || 0)
        if (m === 0) {
            root._dndTimed = false
            root.dndRemainingSec = 0
            root.dnd = false
        } else if (m < 0) {
            root._dndTimed = false
            root.dndRemainingSec = 0
            root.dnd = true
        } else {
            root._dndTimed = true
            root.dndRemainingSec = m * 60
            root.dnd = true
        }
    }

    function toggleDnd() {
        if (root.dnd) root.setDndForMinutes(0)
        else root.setDndForMinutes(-1)
    }

    function isAppMuted(appName) {
        const k = String(appName || "").trim().toLowerCase()
        return k.length > 0 && !!root.mutedApps[k]
    }

    function toggleMuteApp(appName) {
        const k = String(appName || "").trim().toLowerCase()
        if (!k) return
        const next = Object.assign({}, root.mutedApps)
        if (next[k]) delete next[k]
        else next[k] = true
        root.mutedApps = next
        root.persist()
    }

    readonly property string storeDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/dotz"
    readonly property string storePath: storeDir + "/notifications.json"
    readonly property int maxHistory: 200

    property alias activeModel: activeModel
    property alias historyModel: historyModel

    ListModel { id: activeModel }
    ListModel { id: historyModel }

    FileView {
        id: storeFile
        path: root.storePath
        blockLoading: true
        printErrors: false
        onLoaded: root.loadFromDisk()
        onLoadFailed: {
            root.loaded = true
            Quickshell.execDetached(["mkdir", "-p", root.storeDir])
        }
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.storeDir])
        if (!root.loaded) root.loadFromDisk()
    }

    function loadFromDisk() {
        if (root.loaded) return
        root.loaded = true
        const raw = storeFile.text()
        if (!raw || raw.trim().length === 0) return
        try {
            const data = JSON.parse(raw)
            historyModel.clear()
            const items = Array.isArray(data.items) ? data.items : []
            let maxUid = 0
            for (let i = 0; i < items.length; i++) {
                const it = items[i]
                const uid = Number(it.uid) || (i + 1)
                if (uid > maxUid) maxUid = uid
                historyModel.append({
                    uid: uid,
                    appName: String(it.appName || "NOTICE"),
                    appIcon: String(it.appIcon || ""),
                    image: String(it.image || ""),
                    summary: String(it.summary || ""),
                    body: String(it.body || ""),
                    urgency: Number(it.urgency ?? 1),
                    timestamp: String(it.timestamp || "")
                })
            }
            root.nextUid = Math.max(Number(data.nextUid) || 1, maxUid + 1)
            root.unreadCount = Math.max(0, Number(data.unreadCount) || 0)
            root.mutedApps = (data.mutedApps && typeof data.mutedApps === "object") ? data.mutedApps : ({})
        } catch (e) {
            console.warn("dotz: could not parse notifications.json:", e)
        }
    }

    property bool _persistDirty: false

    Timer {
        id: persistTimer
        interval: 250
        onTriggered: root._flushPersist()
    }

    Component.onDestruction: {
        if (root._persistDirty) root._flushPersist()
    }

    function persist() {
        root._persistDirty = true
        persistTimer.restart()
    }

    function _flushPersist() {
        root._persistDirty = false
        persistTimer.stop()
        const items = []
        for (let i = 0; i < historyModel.count; i++) {
            const row = historyModel.get(i)
            const rawImg = String(row.image || "")
            // Skip ephemeral in-memory image://qsimage/ URLs (invalid after reboot)
            const persistImg = rawImg.startsWith("image://") ? "" : rawImg
            items.push({
                uid: row.uid,
                appName: row.appName,
                appIcon: row.appIcon,
                image: persistImg,
                summary: row.summary,
                body: row.body,
                urgency: row.urgency,
                timestamp: row.timestamp
            })
        }
        const payload = JSON.stringify({
            nextUid: root.nextUid,
            unreadCount: root.unreadCount,
            mutedApps: root.mutedApps,
            items: items
        })
        try {
            storeFile.setText(payload)
        } catch (e) {
            console.warn("dotz: failed saving notifications.json:", e)
        }
    }

    NotificationServer {
        id: server
        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: false
        actionsSupported: true
        imageSupported: true
        onNotification: (n) => {
            const extId = Number(n.id || 0)
            let uid = (extId > 0 && root._extIdToUid[extId]) ? root._extIdToUid[extId] : 0
            const isReplace = uid > 0
            if (!isReplace) {
                uid = root.nextUid++
                if (extId > 0) root._extIdToUid[extId] = uid
            }
            n.tracked = true
            root.liveMap[uid] = n

            const actionList = []
            if (n.actions) {
                for (let i = 0; i < Math.min(2, n.actions.length); i++) {
                    actionList.push({ text: n.actions[i].text, idx: i })
                }
            }
            root.mockActions[uid] = actionList

            const now = Qt.formatDate(new Date(), "MMM d") + " " + Qt.formatTime(new Date(), "HH:mm")
            // Freedesktop spec / Quickshell reports expireTimeout in milliseconds (> 100) or seconds.
            // Default to user-configured Config.notifTimeoutSec so alerts never stay stuck on screen.
            let timeoutSec = Config.notifTimeoutSec
            if (n.expireTimeout && n.expireTimeout > 0) {
                const rawTimeout = n.expireTimeout > 100 ? (n.expireTimeout / 1000.0) : n.expireTimeout
                timeoutSec = Math.min(30, Math.max(2, rawTimeout))
            }

            const appLabel = n.appName || "NOTICE"
            const rec = {
                uid: uid,
                isMock: false,
                appName: appLabel,
                appIcon: n.appIcon || "",
                image: n.image || "",
                summary: n.summary || "",
                body: n.body || "",
                urgency: n.urgency ?? 1,
                expireMs: Math.round(timeoutSec * 1000),
                timestamp: now
            }

            n.closed.connect(() => {
                if (extId > 0 && root._extIdToUid[extId] === uid) delete root._extIdToUid[extId]
                root.removeActiveByUid(uid)
            })

            const showToast = !root.dnd && !root.isAppMuted(appLabel)
            if (isReplace) {
                let updatedActive = false
                for (let ai = 0; ai < activeModel.count; ai++) {
                    if (activeModel.get(ai).uid === uid) {
                        activeModel.set(ai, rec)
                        updatedActive = true
                        break
                    }
                }
                if (!updatedActive && showToast) activeModel.append(rec)
                let updatedHist = false
                for (let hi = 0; hi < historyModel.count; hi++) {
                    if (historyModel.get(hi).uid === uid) {
                        historyModel.set(hi, {
                            uid: rec.uid, appName: rec.appName, appIcon: rec.appIcon,
                            image: rec.image || "", summary: rec.summary, body: rec.body,
                            urgency: rec.urgency, timestamp: rec.timestamp
                        })
                        updatedHist = true
                        break
                    }
                }
                if (!updatedHist) root.saveHistory(rec)
                else root.persist()
            } else {
                if (showToast) activeModel.append(rec)
                root.saveHistory(rec)
            }
        }
    }

    function saveHistory(rec) {
        historyModel.insert(0, {
            uid: rec.uid,
            appName: rec.appName,
            appIcon: rec.appIcon,
            image: rec.image || "",
            summary: rec.summary,
            body: rec.body,
            urgency: rec.urgency,
            timestamp: rec.timestamp
        })
        while (historyModel.count > root.maxHistory) {
            historyModel.remove(historyModel.count - 1)
        }
        if (ShellState.panel !== "notifications") root.unreadCount++
        root.persist()
    }

    function notifySystem(appName, summary, body, urgency) {
        root.notifyRich({
            appName: appName || "DOTZ",
            summary: summary || "",
            body: body || "",
            urgency: urgency ?? 1
        })
    }

    // Rich internal notification supporting thumbnail `image` and clickable `actions: [{ text, run }]`.
    function notifyRich(opts) {
        const o = opts || ({})
        const uid = root.nextUid++
        const now = Qt.formatDate(new Date(), "MMM d") + " " + Qt.formatTime(new Date(), "HH:mm")
        const acts = Array.isArray(o.actions) ? o.actions : []
        if (acts.length > 0) {
            const list = []
            const cbs = []
            for (let i = 0; i < Math.min(3, acts.length); i++) {
                list.push({ text: String(acts[i].text || "OK"), idx: i })
                cbs.push(typeof acts[i].run === "function" ? acts[i].run : null)
            }
            root.mockActions[uid] = list
            root._mockActionCbs[uid] = cbs
        }
        const rec = {
            uid: uid,
            isMock: true,
            appName: String(o.appName || "DOTZ"),
            appIcon: String(o.appIcon || ""),
            image: String(o.image || ""),
            summary: String(o.summary || ""),
            body: String(o.body || ""),
            urgency: o.urgency ?? 1,
            expireMs: Math.max(2000, Math.min(30000, Number(o.expireMs) || (Config.notifTimeoutSec * 1000))),
            timestamp: now
        }
        activeModel.append(rec)
        root.saveHistory(rec)
    }

    function pushTest(appName, summary, body, urgency) {
        const uid = root.nextUid++
        const now = Qt.formatDate(new Date(), "MMM d") + " " + Qt.formatTime(new Date(), "HH:mm")
        root.mockActions[uid] = [{ text: "OK", idx: 0 }]

        const rec = {
            uid: uid,
            isMock: true,
            appName: appName || "DOTZ",
            appIcon: "",
            image: "",
            summary: summary || "TEST ALERT",
            body: body || "Notification toast preview.",
            urgency: urgency ?? 1,
            expireMs: Config.notifTimeoutSec * 1000,
            timestamp: now
        }

        activeModel.append(rec)
        root.saveHistory(rec)
    }

    function actionsFor(uid) {
        return root.mockActions[uid] || []
    }

    function runAction(uid, idx) {
        const cbs = root._mockActionCbs[uid]
        if (cbs && typeof cbs[idx] === "function") {
            try { cbs[idx]() } catch (e) {}
            return
        }
        const n = root.liveMap[uid]
        if (n && n.actions && n.actions[idx]) {
            try { n.actions[idx].invoke() } catch (e) {}
        }
    }

    function invokeAction(uid, idx) {
        root.runAction(uid, idx)
        root.removeActiveByUid(uid)
    }

    function removeActiveByUid(uid) {
        for (let i = activeModel.count - 1; i >= 0; i--) {
            if (activeModel.get(i).uid === uid) {
                activeModel.remove(i)
            }
        }
        delete root._mockActionCbs[uid]
        delete root.mockActions[uid]
        for (const extKey in root._extIdToUid) {
            if (root._extIdToUid[extKey] === uid) delete root._extIdToUid[extKey]
        }
        delete root.liveMap[uid]
        delete root.mockActions[uid]
    }

    function dismiss(uid, isMock) {
        const n = root.liveMap[uid]
        if (n && !isMock) {
            try { n.dismiss() } catch (e) {}
        }
        root.removeActiveByUid(uid)
    }

    function expire(uid, isMock) {
        const n = root.liveMap[uid]
        if (n && !isMock) {
            try { n.expire() } catch (e) {}
        }
        root.removeActiveByUid(uid)
    }

    function markAllRead() {
        if (root.unreadCount !== 0) {
            root.unreadCount = 0
            root.persist()
        }
    }

    function removeHistoryByUid(uid) {
        for (let i = historyModel.count - 1; i >= 0; i--) {
            if (historyModel.get(i).uid === uid) {
                historyModel.remove(i)
                if (historyModel.count === 0) root.unreadCount = 0
                root.persist()
                return
            }
        }
    }

    function removeHistoryAt(index) {
        if (index >= 0 && index < historyModel.count) {
            historyModel.remove(index)
            if (historyModel.count === 0) root.unreadCount = 0
            root.persist()
        }
    }

    function clearHistory() {
        historyModel.clear()
        root.unreadCount = 0
        root.persist()
    }

    function clear() {
        for (let i = activeModel.count - 1; i >= 0; i--) {
            const row = activeModel.get(i)
            const n = root.liveMap[row.uid]
            if (n && !row.isMock) {
                try { n.dismiss() } catch (e) {}
            }
        }
        activeModel.clear()
        root.liveMap = ({})
        root.mockActions = ({})
    }
}
