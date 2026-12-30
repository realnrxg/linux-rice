pragma Singleton
import QtQuick
import QtCore as Core
import Quickshell

QtObject {
    id: root

    function scheme(id, name, background, panel, raised, border, text, secondary, muted, accent, onAccent) {
        return { id, name, background, panel, raised, border, text, secondary, muted, accent, onAccent };
    }

    readonly property var options: [
        scheme("classic-dark", "Classic Dark", "#000000", "#18191d", "#282a30", "#393b43", "#f2f2f7", "#b0b0ba", "#90909a", "#0a84ff", "#071524"),
        scheme("classic-light", "Classic Light", "#fafafd", "#ededf2", "#e0e1e8", "#bbbec8", "#191a20", "#444651", "#61636f", "#0067cb", "#ffffff"),
        scheme("catppuccin", "Catppuccin Mocha", "#1e1e2e", "#313244", "#45475a", "#585b70", "#cdd6f4", "#bac2de", "#a6adc8", "#cba6f7", "#1e1e2e"),
        scheme("tokyo-night", "Tokyo Night", "#1a1b26", "#24283b", "#30364c", "#454d69", "#c0caf5", "#a9b1d6", "#94a1c6", "#7aa2f7", "#1a1b26"),
        scheme("dracula", "Dracula", "#282a36", "#333543", "#44475a", "#626581", "#f8f8f2", "#d5d5de", "#b9bbce", "#bd93f9", "#282a36"),
        scheme("gruvbox", "Gruvbox Dark", "#282828", "#32302f", "#3c3836", "#665c54", "#ebdbb2", "#d5c4a1", "#bdae93", "#fabd2f", "#282828"),
        scheme("nord", "Nord", "#2e3440", "#3b4252", "#434c5e", "#596579", "#eceff4", "#e5e9f0", "#c0cad7", "#88c0d0", "#2e3440"),
        scheme("everforest", "Everforest", "#2d353b", "#343f44", "#3d484d", "#56635f", "#d3c6aa", "#b6c0aa", "#9da9a0", "#a7c080", "#2d353b"),
        scheme("rose-pine", "Rosé Pine", "#191724", "#1f1d2e", "#26233a", "#524f67", "#e0def4", "#c4a7e7", "#908caa", "#ebbcba", "#191724"),
        scheme("solarized-dark", "Solarized Dark", "#002b36", "#073642", "#164450", "#586e75", "#eee8d5", "#93a1a1", "#839496", "#2aa198", "#002b36"),
        scheme("one-dark", "One Dark", "#282c34", "#2c313a", "#3e4451", "#5c6370", "#abb2bf", "#a6adba", "#929aa8", "#61afef", "#282c34")
    ]

    readonly property Core.Settings preferences: Core.Settings {
        location: "file://" + (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/island-theme.ini"
        property string desktopPreset: ""
    }
    readonly property var current: options[0]
    readonly property string currentId: preferences.desktopPreset
    readonly property color background: current.background
    readonly property color panel: current.panel
    readonly property color raised: current.raised
    readonly property color border: current.border
    readonly property color text: current.text
    readonly property color secondary: current.secondary
    readonly property color muted: current.muted
    readonly property color accent: current.accent
    readonly property color onAccent: current.onAccent
    readonly property color selected: Qt.tint(panel, Qt.alpha(accent, 0.18))
    readonly property color error: "#ffa3a1"
    readonly property color warning: "#ffc466"

    function rememberDesktopPreset(id) {
        if (id === "" || options.some(entry => entry.id === id)) {
            preferences.desktopPreset = id;
            preferences.sync();
        }
    }
}
