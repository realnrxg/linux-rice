hl.monitor({
    output   = "HDMI-A-2",
    mode     = "1920x1080@239.76",
    position = "0x0",
    scale    = 1,
})

-- MY PROGRAMS
local programs = require("configs.programs")

-- decoration
hl.config({ ["decoration.screen_shader"] = "/home/nrxg/.config/hypr/color.glsl" })

-- AUTOSTART
hl.on("hyprland.start", function()
hl.exec_cmd("qs")
hl.exec_cmd("awww-daemon")
hl.exec_cmd("nvibrant 614 614 614")
hl.exec_cmd("sleep 1 && hyprctl setcursor Afterglow-cursors 24")
-- start desktop portals so flatpak/GTK apps pick up the dark color-scheme
hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_DATA_DIRS 2>/dev/null")
hl.exec_cmd("systemctl --user start xdg-desktop-portal-hyprland.service xdg-desktop-portal-gtk.service")
end)

-- ENVIRONMENT VARIABLES
hl.env("XCURSOR_SIZE", "24")
hl.env("XCURSOR_THEME", "Afterglow-cursors")
hl.env("XCURSOR_PATH", "/home/nrxg/.local/share/icons:/usr/share/icons:/usr/local/share/icons")

-- GTK follows the desktop color-scheme preference set by the theme picker.
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")
-- XDG_DATA_DIRS: dedupe, and make sure flatpak exports are included so
-- flatpak apps (e.g. Sober) are visible to GTK/portals
local data_dirs = {}
local seen_dir = {}
local current_dirs = os.getenv("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
for entry in (current_dirs .. ":"):gmatch("([^:]+):") do
    if not seen_dir[entry] then
        seen_dir[entry] = true
        data_dirs[#data_dirs + 1] = entry
    end
end
for _, dir in ipairs({
    "/var/lib/flatpak/exports/share",
    "/run/current-system/sw/share/gsettings-schemas/gsettings-desktop-schemas-47.1/share/gsettings-schemas",
}) do
    if not seen_dir[dir] then
        seen_dir[dir] = true
        data_dirs[#data_dirs + 1] = dir
    end
end
hl.env("XDG_DATA_DIRS", table.concat(data_dirs, ":"))

-- Please note permission changes here require a Hyprland restart and are not applied on-the-fly
-- for security reasons

-- hl.config({
--     ecosystem = {
--         enforce_permissions = true,
--     },
-- })

-- hl.permission("/usr/(bin|local/bin)/grim", "screencopy", "allow")
-- hl.permission("/usr/(lib|libexec|lib64)/xdg-desktop-portal-hyprland", "screencopy", "allow")
-- hl.permission("/usr/(bin|local/bin)/hyprpm", "plugin", "allow")


-- import configs
require("configs.looks")
require("configs.useranim")
require("configs.input")
require("configs.keybinds")

-- smart gaps
-- hl.workspace_rule({ workspace = "w[tv1]", gaps_out = 0, gaps_in = 0 })
-- hl.workspace_rule({ workspace = "f[1]", gaps_out = 0, gaps_in = 0 })
-- hl.window_rule({ name = "no-gaps-wtv1", match = { float = false, workspace = "w[tv1]" }, border_size = 0, rounding = 0 })
-- hl.window_rule({ name = "no-gaps-f1", match = { float = false, workspace = "f[1]" }, border_size = 0, rounding = 0 })

hl.window_rule({
    name = "dim-vscode",
    match = { class = "^(Code)$" },
               opacity = "0.8 0.7",
})
hl.window_rule({
    name = "dim-vscodium",
    match = { class = "^(codium)$" },
               opacity = "0.8 0.7",
})

hl.config({
    dwindle = {
        -- pseudotile = true,
        preserve_split = true,
    },
})

hl.config({
    master = {
        new_status = "master",
    },
})

hl.config({
    misc = {
        force_default_wallpaper = 0,
            disable_hyprland_logo = true,
    },
})

hl.config({
    render = {
        new_render_scheduling = true,
    },
})
pcall(require, "/home/nrxg/.config/hypr/openwhispr-binds.lua")
