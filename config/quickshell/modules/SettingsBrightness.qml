pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Scope {
    id: root

    required property string view
    property var monitors: []
    property bool topologyKnown: false
    property bool monitorQueryComplete: false
    property var backlight: null
    property var ddcDevices: []
    property var readings: ({})
    property string writeError: ""

    readonly property var primary: {
        const candidates = root.candidates();
        return candidates.find(device => root.reading(device)) ?? null;
    }

    property var jobs: []
    property var activeJob: null
    property var lastReadAttempt: ({})
    property double lastBacklightScan: 0
    property double lastDdcScan: 0
    property double lastMonitorQuery: 0
    property string topology: ""
    property int topologyRevision: 0

    function internalOutput(monitor) {
        return /^(eDP|LVDS|DSI)-/.test(monitor.name);
    }

    function forMonitor(monitor) {
        if (!monitor)
            return null;
        if (root.internalOutput(monitor) && root.monitors.filter(root.internalOutput).length === 1)
            return root.backlight;
        const exact = root.ddcDevices.find(device => device.connector === monitor.name);
        if (exact || root.internalOutput(monitor))
            return exact ?? null;
        const unnamed = root.ddcDevices.filter(device => !device.connector);
        const unmatched = root.monitors.filter(output => !root.internalOutput(output)
            && !root.ddcDevices.some(device => device.connector === output.name));
        return unnamed.length === 1 && unmatched.length === 1 && unmatched[0].name === monitor.name
            ? unnamed[0] : null;
    }

    function candidates() {
        const focusedName = Hyprland.focusedMonitor?.name;
        const focusedDevice = root.forMonitor(root.monitors.find(monitor => focusedName
            ? monitor.name === focusedName : monitor.focused));
        const mapped = root.monitors.map(root.forMonitor);
        const devices = root.view === "display" ? mapped : [focusedDevice, root.backlight, ...mapped];
        return [...new Set(devices.filter(Boolean))];
    }

    function reading(device) {
        return device ? root.readings[device.key] ?? null : null;
    }

    function remember(device, percent, maximum, confirmed) {
        const previous = root.reading(device);
        if (previous && previous.percent === percent && previous.maximum === maximum && previous.confirmed === confirmed)
            return;
        root.readings = Object.assign({}, root.readings, {
            [device.key]: { percent, maximum, confirmed }
        });
    }

    function refreshMonitors() {
        if (!monitorQuery.running) {
            monitorQuery.revision = root.topologyRevision;
            root.lastMonitorQuery = Date.now();
            monitorQuery.running = true;
        }
    }

    function replaceDdcDevices(devices) {
        const keys = new Set(devices.map(device => device.key));
        const stale = key => key.startsWith("ddc:") && !keys.has(key);
        const readings = Object.assign({}, root.readings);
        const attempts = Object.assign({}, root.lastReadAttempt);
        for (const device of root.ddcDevices) {
            if (stale(device.key)) {
                delete readings[device.key];
                delete attempts[device.key];
            }
        }
        root.readings = readings;
        root.lastReadAttempt = attempts;
        root.jobs = root.jobs.filter(job => !job.device || !stale(job.device.key));
        root.ddcDevices = devices;
    }

    function invalidateTopology() {
        root.topologyRevision++;
        root.topologyKnown = false;
        root.lastDdcScan = 0;
        root.lastMonitorQuery = 0;
        root.jobs = root.jobs.filter(job => job.type !== "detect");
        root.replaceDdcDevices([]);
        if (root.view)
            root.refreshMonitors();
    }

    function available(device) {
        return device && (device.backend !== "ddc" || root.ddcDevices.includes(device));
    }

    function enqueue(job) {
        const index = root.jobs.findIndex(entry => entry.id === job.id);
        if (index >= 0) {
            if (job.type === "write")
                root.jobs[index] = job;
        } else if (root.activeJob?.id !== job.id || job.type === "write") {
            root.jobs.push(job);
        }
        Qt.callLater(root.runNext);
    }

    function requestUpdates() {
        if (!root.view)
            return;

        const now = Date.now();
        if (now - root.lastBacklightScan >= (root.backlight ? 60000 : 15000))
            root.enqueue({ id: "backlight", type: "backlight" });

        const needsDdc = root.view === "display" || root.monitors.some(monitor => !root.internalOutput(monitor))
            || (root.lastBacklightScan > 0 && !root.backlight);
        if (root.topologyKnown && needsDdc && now - root.lastDdcScan >= (root.ddcDevices.length ? 60000 : 15000))
            root.enqueue({ id: "detect", type: "detect" });

        const devices = root.candidates();
        for (const device of devices) {
            if (now - (root.lastReadAttempt[device.key] || 0) >= 7000)
                root.enqueue({ id: "read:" + device.key, type: "read", device });
            if (root.view !== "display" && root.reading(device))
                break;
        }
    }

    function setLevel(device, percent) {
        const current = root.reading(device);
        if (!current || !root.available(device))
            return;

        const level = Math.max(1, Math.min(100, Math.round(percent)));
        if (level === current.percent)
            return;
        root.writeError = "";
        root.remember(device, level, current.maximum, current.confirmed);
        root.enqueue({ id: "write:" + device.key, type: "write", device, percent: level, maximum: current.maximum });
    }

    function runNext() {
        if (root.activeJob || hardware.running || root.jobs.length === 0)
            return;

        const writeIndex = root.jobs.findIndex(job => job.type === "write");
        if (writeIndex < 0 && !root.view) {
            root.jobs = [];
            return;
        }

        const job = root.jobs.splice(Math.max(writeIndex, 0), 1)[0];
        if (job.device && !root.available(job.device)) {
            Qt.callLater(root.runNext);
            return;
        }
        root.activeJob = job;
        const now = Date.now();
        switch (job.type) {
        case "backlight":
            root.lastBacklightScan = now;
            hardware.command = ["sh", "-c", "brightnessctl -c backlight -m info 2>/dev/null || for device in /sys/class/backlight/*; do "
                + "test -r \"$device/max_brightness\" && test -r \"$device/brightness\" "
                + "&& read -r maximum < \"$device/max_brightness\" && read -r level < \"$device/brightness\" "
                + "&& { printf '%s,sysfs,%s,%s\\n' \"$device\" \"$level\" \"$maximum\"; break; }; done"];
            break;
        case "detect":
            job.revision = root.topologyRevision;
            root.lastDdcScan = now;
            hardware.command = ["env", "LC_ALL=C", "ddcutil", "detect", "--brief"];
            break;
        case "read":
            root.lastReadAttempt[job.device.key] = now;
            hardware.command = root.readCommand(job.device);
            break;
        case "write":
            hardware.command = root.writeCommand(job);
            break;
        }
        hardware.running = true;
    }

    function readCommand(device) {
        if (device.backend === "ddc")
            return ["env", "LC_ALL=C", "ddcutil", ...device.options, "--terse", "getvcp", "10"];
        if (device.backend === "sysfs")
            return ["sh", "-c", 'read -r maximum < "$1/max_brightness" && read -r level < "$1/brightness" && printf "%s,sysfs,%s,%s\\n" "$1" "$level" "$maximum"', "backlight", device.name];
        return ["env", "LC_ALL=C", "brightnessctl", "-c", "backlight", "-d", device.name, "-m", "info"];
    }

    function writeCommand(job) {
        const device = job.device;
        const raw = Math.max(1, Math.round(job.percent * job.maximum / 100));
        if (device.backend === "ddc")
            return ["env", "LC_ALL=C", "ddcutil", ...device.options, "setvcp", "10", String(raw)];
        if (device.backend === "sysfs")
            return ["sh", "-c", 'printf "%s\\n" "$2" > "$1/brightness"', "backlight", device.name, String(raw)];
        return ["env", "LC_ALL=C", "brightnessctl", "-c", "backlight", "-d", device.name, "set", job.percent + "%"];
    }

    function recordReading(device, text) {
        if (root.jobs.some(job => job.type === "write" && job.device.key === device.key))
            return;
        const ddc = /^VCP\s+10\s+C\s+(\d+)\s+(\d+)$/im.exec(text);
        const fields = text.trim().split(",");
        const maximum = ddc ? Number(ddc[2]) : fields[1] === "sysfs" ? Number(fields[3]) : 100;
        const percent = ddc ? Math.round(Number(ddc[1]) * 100 / maximum)
            : fields[1] === "sysfs" ? Math.round(Number(fields[2]) * 100 / maximum)
            : fields[1] === "backlight" && /^\d+%$/.test(fields[3]) ? parseInt(fields[3], 10) : NaN;
        if (maximum > 0 && Number.isFinite(percent))
            root.remember(device, percent, maximum, percent);
    }

    function discoverDdc(text) {
        const devices = [];
        const records = text.split(/^[ \t]*(Display\s+\d+|Invalid display)[ \t]*$/mi);
        for (let index = 1; index < records.length; index += 2) {
            if (!/^Display/i.test(records[index]))
                continue;
            const record = records[index + 1];
            const bus = /I2C bus:\s+\/dev\/i2c-(\d+)/.exec(record);
            const connector = /DRM connector:\s+card\d+-([^\s]+)/.exec(record);
            if (!bus)
                continue;
            const key = "ddc:" + bus[1] + ":" + (connector?.[1] ?? "");
            devices.push(root.ddcDevices.find(device => device.key === key) ?? {
                key, backend: "ddc", connector: connector?.[1] ?? "", options: ["--bus", bus[1]]
            });
        }
        root.replaceDdcDevices(devices);
    }

    function complete(job, exitCode, text) {
        if (job.device && !root.available(job.device))
            return;
        if (job.type === "backlight" && exitCode === 0) {
            const fields = text.trim().split(",");
            if (fields[0] && (fields[1] === "backlight" || fields[1] === "sysfs")) {
                const device = { key: "backlight:" + fields[0], name: fields[0], backend: fields[1] };
                root.backlight = device;
                root.lastReadAttempt[device.key] = Date.now();
                root.recordReading(device, text);
            }
        } else if (job.type === "detect") {
            if (exitCode === 0 && job.revision === root.topologyRevision)
                root.discoverDdc(text);
        } else if (job.type === "read" && exitCode === 0) {
            root.recordReading(job.device, text);
        } else if (job.type === "write") {
            const reading = root.reading(job.device);
            const confirmed = exitCode === 0 ? job.percent : reading.confirmed;
            const moreWrites = root.jobs.some(entry => entry.id === job.id);
            root.remember(job.device, moreWrites ? reading.percent : confirmed, reading.maximum, confirmed);
            root.lastReadAttempt[job.device.key] = Date.now();
            if (exitCode !== 0 && !moreWrites)
                root.writeError = "Couldn’t set display brightness.";
        }
    }

    onViewChanged: {
        root.jobs = root.jobs.filter(job => job.type === "write");
        if (root.view) {
            if (Date.now() - root.lastMonitorQuery >= 10000)
                root.refreshMonitors();
            root.requestUpdates();
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name.startsWith("monitoradded") || event.name.startsWith("monitorremoved"))
                root.invalidateTopology();
        }
    }

    Process {
        id: monitorQuery

        property int revision: 0
        command: ["hyprctl", "-j", "monitors"]
        stdout: StdioCollector { id: monitorsOutput }

        onExited: exitCode => {
            if (monitorQuery.revision !== root.topologyRevision) {
                if (root.view)
                    Qt.callLater(root.refreshMonitors);
                return;
            }
            root.monitorQueryComplete = true;
            if (exitCode !== 0)
                return;
            try {
                const monitors = JSON.parse(monitorsOutput.text);
                if (!Array.isArray(monitors))
                    return;
                const topology = monitors.map(monitor => monitor.name).sort().join(",");
                if (root.topology !== topology) {
                    root.topology = topology;
                    root.topologyRevision++;
                    root.replaceDdcDevices([]);
                    root.lastDdcScan = 0;
                }
                root.topologyKnown = true;
                root.monitors = monitors;
                root.requestUpdates();
            } catch (error) {
            }
        }
    }

    Process {
        id: hardware

        stdout: StdioCollector { id: hardwareOutput }

        onExited: exitCode => {
            const job = root.activeJob;
            root.complete(job, exitCode, hardwareOutput.text);
            root.activeJob = null;
            root.requestUpdates();
            Qt.callLater(root.runNext);
        }
    }

    Timer {
        interval: 7500
        repeat: true
        running: root.view !== ""
        onTriggered: {
            if (!root.topologyKnown)
                root.refreshMonitors();
            root.requestUpdates();
        }
    }
}
