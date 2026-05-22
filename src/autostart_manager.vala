public class AutostartManager : Object {
    public static bool is_enabled (string instance_id) {
        string path = config_path_for_instance (instance_id);
        var key_file = new KeyFile ();
        try {
            key_file.load_from_file (path, KeyFileFlags.NONE);
            return key_file.get_boolean ("instance", "autostart");
        } catch (Error e) {
            return false;
        }
    }

    public static bool enable (InstanceConfig config) {
        config.autostart = true;
        if (!config.save ()) {
            warning ("Unable to save autostart=true for %s", config.instance_id);
            return false;
        }

        try {
            ensure_desktop_file ();
            return true;
        } catch (Error e) {
            warning ("Unable to enable autostart for %s: %s", config.instance_id, e.message);
            return false;
        }
    }

    public static bool disable (string instance_id) {
        string path = config_path_for_instance (instance_id);
        bool success = false;

        if (!FileUtils.test (path, FileTest.EXISTS)) {
            maybe_remove_desktop_file ();
            return true;
        }

        try {
            var key_file = new KeyFile ();
            key_file.load_from_file (path, KeyFileFlags.NONE);
            key_file.set_boolean ("instance", "autostart", false);

            string dir = Path.get_dirname (path);
            DirUtils.create_with_parents (dir, 0755);
            FileUtils.set_contents (path, key_file.to_data ());
            success = true;
        } catch (Error e) {
            warning ("Unable to disable autostart for %s: %s", instance_id, e.message);
        } finally {
            maybe_remove_desktop_file ();
        }

        return success;
    }

    public static void ensure_desktop_file () throws Error {
        string path = desktop_path ();
        if (FileUtils.test (path, FileTest.EXISTS)) {
            return;
        }

        string dir = autostart_dir ();
        DirUtils.create_with_parents (dir, 0755);

        string content = "[Desktop Entry]\n"
            + "Type=Application\n"
            + "Name=sensindicator\n"
            + "Comment=System tray sensor indicators\n"
            + "Exec=sensindicator-autostart.sh\n"
            + "Icon=sensindicator\n"
            + "X-GNOME-Autostart-enabled=true\n";

        FileUtils.set_contents (path, content);
    }

    public static void maybe_remove_desktop_file () {
        try {
            Dir dir = Dir.open (instances_dir ());
            string? name;
            while ((name = dir.read_name ()) != null) {
                if (!name.has_suffix (".ini")) {
                    continue;
                }

                string instance_id = name.substring (0, name.length - 4);
                if (is_enabled (instance_id)) {
                    return;
                }
            }
        } catch (Error e) {
            // If the instances directory is missing or unreadable, fall through and remove.
        }

        FileUtils.remove (desktop_path ());
    }

    public static string desktop_path () {
        return Path.build_filename (autostart_dir (), "sensindicator-autostart.desktop");
    }

    private static string config_path_for_instance (string instance_id) {
        return Path.build_filename (
            Environment.get_user_config_dir (), "sensindicator", "instances",
            "%s.ini".printf (instance_id)
        );
    }

    private static string instances_dir () {
        return Path.build_filename (Environment.get_user_config_dir (), "sensindicator", "instances");
    }

    private static string autostart_dir () {
        return Path.build_filename (Environment.get_user_config_dir (), "autostart");
    }
}
