import QtQml.Models
import QtQuick
import Quickshell.Services.Notifications

Item {
    id: root

    visible: false

    property bool dnd: false

    onDndChanged: {
        if (root.dnd) {
            const hidden = [root.currentToast, ...root.toastQueue];
            root.toastQueue = [];
            root.currentToast = null;
            for (const entry of hidden)
                root.expireDefaultToast(entry);
        }
    }

    readonly property int maxHistory: 30
    property var activeNotifications: new Map()

    NotificationServer {
        id: notifServer

        keepOnReload: false
        bodySupported: true
        bodyMarkupSupported: false
        imageSupported: true
    }

    ListModel {
        id: history
    }

    property var toastQueue: []
    property var currentToast: null
    property int lastHistoryId: 0
    property int lastToastPresentation: 0

    readonly property int count: history.count
    readonly property ListModel historyModel: history

    function syncKey(n) {
        if (!n || !n.hints)
            return "";

        const hint = n.hints["x-canonical-private-synchronous"];

        const sender = n.desktopEntry || n.hints["desktop-entry"] || n.appName;
        if (sender && hint && String(hint) !== "")
            return JSON.stringify([sender, String(hint)]);

        return "";
    }

    function findIndex(key) {
        for (let i = 0; i < history.count; i++) {
            if (history.get(i).key === key)
                return i;
        }

        return -1;
    }

    function updateNotification(n, key) {
        const idx = root.findIndex(key);
        const entry = {
            historyId: idx < 0 ? ++root.lastHistoryId : history.get(idx).historyId,
            key,
            sourceId: n.id,
            appName: n.appName || "",
            appIcon: n.appIcon || "",
            summary: n.summary || "",
            body: n.body || "",
            image: n.image || "",
            critical: n.urgency === NotificationUrgency.Critical,
            time: Date.now()
        };

        if (n.transient) {
            if (idx >= 0)
                history.remove(idx);
        } else if (idx >= 0) {
            history.set(idx, entry);
            if (idx > 0)
                history.move(idx, 0, 1);
        } else {
            history.insert(0, entry);
        }

        if (history.count > root.maxHistory) {
            const oldest = history.get(history.count - 1).key;
            history.remove(history.count - 1);
            root.activeNotifications.get(oldest)?.notification.expire();
        }

        root.enqueueToast(entry);
    }

    function handleNotification(n) {
        const key = root.syncKey(n) || "notification:" + n.id;
        const previous = root.activeNotifications.get(key);
        const tracker = notificationTracker.createObject(root, { notification: n, key });
        if (!tracker)
            return;

        n.tracked = true;
        root.activeNotifications.set(key, tracker);
        tracker.refresh();
        previous?.notification.expire();

        if (root.activeNotifications.size > 2 * root.maxHistory)
            root.activeNotifications.values().next().value.notification.expire();
    }

    Component {
        id: notificationTracker

        Timer {
            id: tracker

            required property var notification
            required property string key
            function refresh() {
                if (!tracker.notification || root.activeNotifications.get(tracker.key) !== tracker)
                    return;

                const n = tracker.notification;
                const timeout = n.expireTimeout;
                stop();
                if (timeout > 0) {
                    interval = timeout;
                    start();
                }
                root.updateNotification(n, tracker.key);
            }

            onTriggered: tracker.notification.expire()

            property Connections notificationChanges: Connections {
                target: tracker.notification

                function onAppNameChanged() { Qt.callLater(tracker.refresh); }
                function onAppIconChanged() { Qt.callLater(tracker.refresh); }
                function onSummaryChanged() { Qt.callLater(tracker.refresh); }
                function onBodyChanged() { Qt.callLater(tracker.refresh); }
                function onImageChanged() { Qt.callLater(tracker.refresh); }
                function onUrgencyChanged() { Qt.callLater(tracker.refresh); }
                function onTransientChanged() { Qt.callLater(tracker.refresh); }
                function onExpireTimeoutChanged() { Qt.callLater(tracker.refresh); }

                function onClosed(reason) {
                    const sourceId = tracker.notification.id;
                    if (reason === NotificationCloseReason.CloseRequested) {
                        const index = root.findIndex(tracker.key);
                        if (index >= 0 && history.get(index).sourceId === sourceId)
                            history.remove(index);
                    }
                    if (root.activeNotifications.get(tracker.key) === tracker)
                        root.activeNotifications.delete(tracker.key);
                    root.toastQueue = root.toastQueue.filter(entry => entry.sourceId !== sourceId);
                    if (root.currentToast?.sourceId === sourceId)
                        root.presentNextToast();
                    tracker.stop();
                    tracker.destroy();
                }
            }
        }
    }

    function enqueueToast(entry) {
        if (root.dnd) {
            Qt.callLater(() => root.expireDefaultToast(entry));
            return;
        }

        if (entry.key !== "") {
            if (root.currentToast && root.currentToast.key === entry.key) {
                entry.presentationId = root.currentToast.presentationId;
                root.currentToast = entry;
                return;
            }

            for (let i = 0; i < root.toastQueue.length; i++) {
                if (root.toastQueue[i].key === entry.key) {
                    root.toastQueue[i] = entry;
                    return;
                }
            }
        }

        if (root.toastQueue.length >= root.maxHistory)
            root.expireDefaultToast(root.toastQueue.shift());
        root.toastQueue.push(entry);
        if (!root.currentToast)
            root.presentNextToast();
    }

    function expireDefaultToast(entry) {
        const n = root.activeNotifications.get(entry?.key)?.notification;
        if (n && n.id === entry.sourceId && n.expireTimeout < 0)
            n.expire();
    }

    function ackToast(dismiss = false) {
        const entry = root.currentToast;
        const n = root.activeNotifications.get(entry?.key)?.notification;
        if (!n || n.id !== entry.sourceId)
            root.presentNextToast();
        else if (dismiss)
            n.dismiss();
        else if (n.expireTimeout < 0)
            n.expire();
        else
            root.presentNextToast();
    }

    function presentNextToast() {
        const entry = root.toastQueue.shift();
        if (entry)
            entry.presentationId = ++root.lastToastPresentation;

        root.currentToast = entry ?? null;
    }

    function dismissAt(index) {
        if (index < 0 || index >= history.count)
            return;

        const entry = history.get(index);
        const key = entry.key;
        const id = entry.historyId;
        history.remove(index);
        root.toastQueue = root.toastQueue.filter(entry => entry.historyId !== id);
        if (root.currentToast?.historyId === id)
            root.presentNextToast();
        root.activeNotifications.get(key)?.notification.dismiss();
    }

    function clearAll() {
        history.clear();
        root.toastQueue = [];
        root.currentToast = null;
        for (const tracker of root.activeNotifications.values())
            tracker.notification.dismiss();
    }

    Connections {
        target: notifServer

        function onNotification(notification) {
            root.handleNotification(notification);
        }
    }
}
