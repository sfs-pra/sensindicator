public class InstanceConfig : Object {
    public string instance_id { get; set; default = "default"; }
    public string display_name { get; set; default = "default"; }
    public string sensor_id { get; set; default = ""; }
    public string sensor_kind { get; set; default = "temp"; }
    public bool show_label { get; set; default = false; }
    public string label_format { get; set; default = "{value:.0f}C"; }
    public bool show_degree { get; set; default = true; }
    public double warn { get; set; default = 75.0; }
    public double crit { get; set; default = 90.0; }
    public double warn_hysteresis { get; set; default = 2.0; }
    public double crit_hysteresis { get; set; default = 2.0; }
    public uint interval_ms { get; set; default = 1500; }
    public bool autostart { get; set; default = false; }

    public string config_path { get; set; default = ""; }
    public string load_error { get; private set; default = ""; }

    public static InstanceConfig load (CliOptions options) {
        string path = options.config_path ?? default_config_path (options.instance_name);
        var cfg = load_from_path (path, options.instance_name);

        if (options.sensor_id != null) {
            cfg.sensor_id = options.sensor_id;
        }

        return cfg;
    }

    public static InstanceConfig load_from_path (string path, string instance_hint = "default") {
        var cfg = new InstanceConfig ();
        cfg.instance_id = instance_hint;
        cfg.display_name = instance_hint;
        cfg.config_path = path;

        if (!FileUtils.test (cfg.config_path, FileTest.EXISTS)) {
            return cfg;
        }

        var key_file = new KeyFile ();
        try {
            key_file.load_from_file (cfg.config_path, KeyFileFlags.NONE);
            cfg.instance_id = get_string_or (key_file, "instance", "id", cfg.instance_id);
            cfg.display_name = get_string_or (key_file, "instance", "name", cfg.display_name);
            cfg.sensor_id = get_string_or (key_file, "sensor", "id", cfg.sensor_id);
            cfg.sensor_kind = get_string_or (key_file, "sensor", "kind", cfg.sensor_kind);
            cfg.show_label = get_bool_or (key_file, "display", "show_label", cfg.show_label);
            cfg.label_format = get_string_or (key_file, "display", "label_format", cfg.label_format);
            cfg.show_degree = get_bool_or (key_file, "display", "show_degree", cfg.show_degree);
            cfg.warn = get_double_or (key_file, "thresholds", "warn", cfg.warn);
            cfg.crit = get_double_or (key_file, "thresholds", "crit", cfg.crit);
            cfg.warn_hysteresis = get_double_or (key_file, "thresholds", "warn_hysteresis", cfg.warn_hysteresis);
            cfg.crit_hysteresis = get_double_or (key_file, "thresholds", "crit_hysteresis", cfg.crit_hysteresis);
            cfg.interval_ms = (uint) get_int_or (key_file, "update", "interval_ms", (int) cfg.interval_ms);
            cfg.autostart = get_bool_or (key_file, "instance", "autostart", cfg.autostart);
            if (cfg.interval_ms < 250) {
                cfg.interval_ms = 250;
            }
        } catch (Error e) {
            cfg.load_error = e.message;
            warning ("Unable to parse config %s: %s", cfg.config_path, e.message);
        }

        return cfg;
    }

    public static string config_path_for_instance (string instance_name) {
        return default_config_path (instance_name);
    }

    public bool save () {
        var key_file = new KeyFile ();
        key_file.set_string ("instance", "id", instance_id);
        key_file.set_string ("instance", "name", display_name);
        key_file.set_string ("sensor", "id", sensor_id);
        key_file.set_string ("sensor", "kind", sensor_kind);
        key_file.set_boolean ("display", "show_label", show_label);
        key_file.set_string ("display", "label_format", label_format);
        key_file.set_boolean ("display", "show_degree", show_degree);
        key_file.set_double ("thresholds", "warn", warn);
        key_file.set_double ("thresholds", "crit", crit);
        key_file.set_double ("thresholds", "warn_hysteresis", warn_hysteresis);
        key_file.set_double ("thresholds", "crit_hysteresis", crit_hysteresis);
        key_file.set_integer ("update", "interval_ms", (int) interval_ms);
        key_file.set_boolean ("instance", "autostart", autostart);

        string dir = Path.get_dirname (config_path);
        try {
            DirUtils.create_with_parents (dir, 0755);
            FileUtils.set_contents (config_path, key_file.to_data ());
            return true;
        } catch (Error e) {
            warning ("Unable to save config to %s: %s", config_path, e.message);
            return false;
        }
    }

    private static string default_config_path (string instance_name) {
        string base_dir = Path.build_filename (Environment.get_user_config_dir (), "sensindicator", "instances");
        return Path.build_filename (base_dir, "%s.ini".printf (instance_name));
    }

    public InstanceConfig copy () {
        var out_cfg = new InstanceConfig ();
        out_cfg.apply_from (this);
        return out_cfg;
    }

    public void apply_from (InstanceConfig other) {
        instance_id = other.instance_id;
        display_name = other.display_name;
        sensor_id = other.sensor_id;
        sensor_kind = other.sensor_kind;
        show_label = other.show_label;
        label_format = other.label_format;
        show_degree = other.show_degree;
        warn = other.warn;
        crit = other.crit;
        warn_hysteresis = other.warn_hysteresis;
        crit_hysteresis = other.crit_hysteresis;
        interval_ms = other.interval_ms;
        autostart = other.autostart;
        config_path = other.config_path;
    }

    public bool validate (out string message) {
        if (warn >= crit) {
            message = "warn must be lower than crit";
            return false;
        }
        if (warn_hysteresis < 0.0 || crit_hysteresis < 0.0) {
            message = "hysteresis values must be >= 0";
            return false;
        }
        if (interval_ms < 250) {
            message = "interval must be at least 250 ms";
            return false;
        }
        message = "";
        return true;
    }

    private static string get_string_or (KeyFile key_file, string group, string key, string fallback) {
        try {
            return key_file.get_string (group, key);
        } catch (Error e) {
            return fallback;
        }
    }

    private static bool get_bool_or (KeyFile key_file, string group, string key, bool fallback) {
        try {
            return key_file.get_boolean (group, key);
        } catch (Error e) {
            return fallback;
        }
    }

    private static double get_double_or (KeyFile key_file, string group, string key, double fallback) {
        try {
            return key_file.get_double (group, key);
        } catch (Error e) {
            return fallback;
        }
    }

    private static int get_int_or (KeyFile key_file, string group, string key, int fallback) {
        try {
            return key_file.get_integer (group, key);
        } catch (Error e) {
            return fallback;
        }
    }
}
