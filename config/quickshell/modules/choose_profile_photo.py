import os
import sys

folder_mode = sys.argv[1:2] == ["--folder"]
if folder_mode:
    os.environ["GTK_USE_PORTAL"] = "1"

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import GLib, Gtk

if folder_mode:
    dialog = Gtk.FileChooserNative.new(
        "Choose wallpaper folder", None, Gtk.FileChooserAction.SELECT_FOLDER, "Choose", "Cancel"
    )
else:
    Gtk.Settings.get_default().set_property("gtk-application-prefer-dark-theme", True)
    dialog = Gtk.FileChooserDialog(title="Choose lock screen photo", action=Gtk.FileChooserAction.OPEN)
    dialog.add_buttons("Cancel", Gtk.ResponseType.CANCEL, "Choose", Gtk.ResponseType.ACCEPT)
    dialog.set_default_response(Gtk.ResponseType.ACCEPT)
dialog.set_local_only(True)
pictures = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_PICTURES)
preferred = sys.argv[2] if folder_mode and len(sys.argv) > 2 else ""
initial = preferred if os.path.isdir(preferred) else pictures
if initial:
    dialog.set_current_folder(initial)
if not folder_mode:
    images = Gtk.FileFilter()
    images.set_name("Images")
    for mime in ("image/png", "image/jpeg", "image/webp"):
        images.add_mime_type(mime)
    dialog.add_filter(images)
if dialog.run() == Gtk.ResponseType.ACCEPT:
    print(dialog.get_uri())
dialog.destroy()
