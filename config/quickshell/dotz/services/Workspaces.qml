pragma Singleton
import QtQuick
import Quickshell
import qs.services

// Unified Workspace & App-Icon Resolver shared by ALL dotz UI skin plugins.
// Routes compositor reads through Compositor.qml (zero direct Hyprland coupling!).
Singleton {
    id: root

    readonly property var all: {
        const list = Compositor.workspaces || []
        return list.filter(w => w.id > 0 && w.name !== "").sort((a, b) => a.id - b.id)
    }

    readonly property int activeId: Compositor.activeWorkspaceId

    readonly property string activeTitle: {
        const t = Compositor.activeToplevel
        return (t && t.title) ? String(t.title) : ""
    }

    // Cached DesktopEntries class/id/name/binary -> icon name map
    readonly property var appIconMap: {
        const map = ({})
        const list = DesktopEntries.applications ? DesktopEntries.applications.values : []
        for (let i = 0; i < list.length; i++) {
            const a = list[i]
            if (!a || !a.icon) continue
            const icon = String(a.icon)
            const idClean = String(a.id || "").toLowerCase().replace(/\.desktop$/, "")
            const nameLow = String(a.name || "").toLowerCase()
            if (idClean) {
                map[idClean] = icon
                const tail = idClean.split(".").pop()
                if (tail && tail.length >= 2 && !map[tail]) map[tail] = icon
            }
            if (nameLow && !map[nameLow]) map[nameLow] = icon
            if (a.startupClass) {
                const sc = String(a.startupClass).toLowerCase()
                if (!map[sc]) map[sc] = icon
            }
            if (a.command && a.command.length > 0) {
                const bin = String(a.command[0]).split("/").pop().toLowerCase()
                if (bin && !map[bin]) map[bin] = icon
            }
        }
        return map
    }

    function hasWindows(wsId) {
        const tls = Compositor.toplevels || []
        for (let i = 0; i < tls.length; i++) {
            const t = tls[i]
            if (t && t.workspace && t.workspace.id === wsId) return true
        }
        return false
    }

    property var _iconPathCache: ({})
    onAppIconMapChanged: root._iconPathCache = ({})

    function lookupIconForClass(cls) {
        const raw = String(cls || "").trim()
        if (!raw) return ""
        const low = raw.toLowerCase()
        if (root._iconPathCache[low] !== undefined) return root._iconPathCache[low]
        const m = root.appIconMap
        let iconName = m[low] || ""
        if (!iconName) {
            const base = low.replace(/-(bin|esr|wrapper|gui|app|electron)$/i, "")
            if (base && m[base]) iconName = m[base]
        }
        if (!iconName) {
            const tail = low.split(".").pop()
            if (tail && m[tail]) iconName = m[tail]
        }
        const resolved = Quickshell.iconPath(iconName || low, true) || ""
        root._iconPathCache[low] = resolved
        return resolved
    }

    function classForToplevel(t) {
        if (!t) return ""
        const ipc = t.lastIpcObject
        if (ipc) {
            if (ipc.class) return String(ipc.class)
            if (ipc.initialClass) return String(ipc.initialClass)
        }
        return ""
    }

    function appIconFor(wsId) {
        const tls = Compositor.toplevels || []
        for (let i = 0; i < tls.length; i++) {
            const t = tls[i]
            if (t && t.workspace && t.workspace.id === wsId) {
                const url = root.lookupIconForClass(root.classForToplevel(t))
                if (url) return url
            }
        }
        return ""
    }

    function focus(wsId) {
        Compositor.focusWorkspace(wsId)
    }
}
