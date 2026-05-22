public enum SensorState {
    NORMAL,
    WARN,
    CRIT,
    MISSING,
}

[CCode (cname = "getpid", cheader_filename = "unistd.h")]
private extern int native_getpid ();

public class IndicatorRuntime : Object {
    private const string MENU_OBJECT_PATH = "/MenuBar";

    private InstanceConfig config;
    private SensorBackend backend;
    private IconRenderer renderer;

    private SniItem sni;
    private SniDbusmenu dbusmenu;
    private PreferencesWindow? prefs_window;
    private InstanceIpcServer? ipc_server;
    private string selected_sensor_name = "n/a";

    private string? last_icon_name;
    private uint timeout_id = 0;
    private SensorState current_state = SensorState.NORMAL;
    private bool has_state = false;

    private GLib.DBusConnection? bus_connection = null;
    private uint bus_owner_id = 0;

    public IndicatorRuntime (InstanceConfig config, SensorBackend backend) {
        this.config = config;
        this.backend = backend;
        this.renderer = new IconRenderer (config.instance_id);

        string indicator_id = "sensindicator-%s".printf (config.instance_id);

        this.sni = new SniItem (indicator_id, MENU_OBJECT_PATH);
        this.sni.set_title (_("sensindicator (%s)").printf (config.display_name));
        this.sni.set_status ("Active");

        this.dbusmenu = new SniDbusmenu (MENU_OBJECT_PATH, on_menu_action);
        build_menu ();
    }

    public void start () {
        ensure_sensor_selected ();
        refresh_selected_sensor_name ();
        tick ();
        restart_timer ();

        if (ipc_server == null) {
            ipc_server = new InstanceIpcServer (
                config.instance_id,
                reload_config_from_disk,
                request_shutdown
            );
            ipc_server.start ();
        }

        acquire_bus ();
    }

    ~IndicatorRuntime () {
        if (timeout_id != 0) {
            Source.remove (timeout_id);
            timeout_id = 0;
        }

        if (ipc_server != null) {
            ipc_server.stop ();
            ipc_server = null;
        }

        sni.unregister ();
        dbusmenu.unregister ();

        if (bus_owner_id != 0) {
            Bus.unown_name (bus_owner_id);
            bus_owner_id = 0;
        }
    }

    private void acquire_bus () {
        if (bus_owner_id != 0) {
            return;
        }

        string bus_name = "org.kde.StatusNotifierItem-%d-%s".printf (
            native_getpid (),
            config.instance_id
        );

        string safe_bus_name = sanitize_bus_name (bus_name);

        bus_owner_id = Bus.own_name (
            BusType.SESSION,
            safe_bus_name,
            BusNameOwnerFlags.NONE,
            on_bus_acquired,
            null,
            () => {
                warning ("Unable to own bus name %s", safe_bus_name);
            }
        );
    }

    private void on_bus_acquired (DBusConnection connection, string name) {
        bus_connection = connection;
        dbusmenu.register (connection);
        sni.register (connection);
    }

    private static string sanitize_bus_name (string input) {
        StringBuilder sb = new StringBuilder ();
        for (int i = 0; i < input.length; i++) {
            char c = input[i];
            bool ok = (c >= 'a' && c <= 'z')
                || (c >= 'A' && c <= 'Z')
                || (c >= '0' && c <= '9')
                || c == '.'
                || c == '_';
            if (ok) {
                sb.append_c (c);
            } else {
                sb.append_c ('_');
            }
        }
        return sb.str;
    }

    private void build_menu () {
        dbusmenu.begin_update ();
        dbusmenu.add_info_item (_("Sensor: n/a"));
        dbusmenu.add_info_item (_("Value: n/a"));
        dbusmenu.add_separator ();
        dbusmenu.add_action_item ("manage", _("Manage Indicators"), "applications-system");
        dbusmenu.add_action_item ("preferences", _("Preferences"), "document-properties");
        dbusmenu.add_action_item ("quit", _("Quit"), "application-exit");
        dbusmenu.end_update ();
    }

    private void on_menu_action (string action_id) {
        switch (action_id) {
        case "manage":
            open_manage_instances ();
            break;
        case "preferences":
            open_preferences ();
            break;
        case "quit":
            on_quit_requested ();
            break;
        }
    }

    private void on_quit_requested () {
        request_shutdown ();
    }

    public void request_shutdown () {
        Idle.add (() => {
            if (timeout_id != 0) {
                Source.remove (timeout_id);
                timeout_id = 0;
            }

            if (ipc_server != null) {
                ipc_server.stop ();
                ipc_server = null;
            }

            sni.unregister ();
            dbusmenu.unregister ();

            if (bus_owner_id != 0) {
                Bus.unown_name (bus_owner_id);
                bus_owner_id = 0;
            }

            Gtk.main_quit ();
            return false;
        });
    }

    private void open_preferences () {
        if (prefs_window == null) {
            prefs_window = new PreferencesWindow (config, backend, PreferencesMode.LIVE_INSTANCE, (updated, save_requested) => {
                reconfigure (updated, save_requested);
                return true;
            });
        }
        prefs_window.show_for_instance ();
    }

    private void open_manage_instances () {
        try {
            Process.spawn_command_line_async ("sensindicator --manage-instances");
        } catch (Error e) {
            warning ("Unable to open manager window: %s", e.message);
        }
    }

    private void reconfigure (InstanceConfig updated, bool save_requested) {
        uint previous_interval = config.interval_ms;
        string previous_sensor = config.sensor_id;
        bool previous_show_degree = config.show_degree;
        string previous_kind = config.sensor_kind;
        string previous_name = config.display_name;

        config.apply_from (updated);
        if (save_requested) {
            if (!config.save ()) {
                warning ("Unable to save config for instance %s", config.instance_id);
            }
        }

        if (previous_name != config.display_name) {
            sni.set_title (_("sensindicator (%s)").printf (config.display_name));
        }

        if (previous_interval != config.interval_ms) {
            restart_timer ();
        }

        if (previous_sensor != config.sensor_id || previous_kind != config.sensor_kind) {
            has_state = false;
            refresh_selected_sensor_name ();
        }

        if (previous_show_degree != config.show_degree || previous_sensor != config.sensor_id) {
            force_icon_refresh ();
        }

        tick ();
    }

    private void reload_config_from_disk () {
        string path = config.config_path;
        if (path == "") {
            path = InstanceConfig.config_path_for_instance (config.instance_id);
        }

        var reloaded = InstanceConfig.load_from_path (path, config.instance_id);
        reconfigure (reloaded, false);
    }

    private void restart_timer () {
        if (timeout_id != 0) {
            Source.remove (timeout_id);
            timeout_id = 0;
        }

        timeout_id = Timeout.add (config.interval_ms, () => {
            tick ();
            return true;
        });
    }

    private void force_icon_refresh () {
        last_icon_name = null;
    }

    private void ensure_sensor_selected () {
        if (config.sensor_id != "") {
            return;
        }

        var sensors = backend.list_sensors (config.sensor_kind);
        if (sensors.length == 0 && config.sensor_kind != "") {
            sensors = backend.list_sensors (null);
        }

        if (sensors.length > 0) {
            var selected = sensors[0];
            config.sensor_id = selected.id;
            config.sensor_kind = selected.kind;
            selected_sensor_name = selected.name;
            if (!config.save ()) {
                warning ("Unable to save selected sensor for instance %s", config.instance_id);
            }
        }
    }

    private void refresh_selected_sensor_name () {
        if (config.sensor_id == "") {
            selected_sensor_name = "n/a";
            return;
        }

        var sensors = backend.list_sensors (null);
        foreach (var sensor in sensors) {
            if (sensor.id == config.sensor_id) {
                selected_sensor_name = sensor.name;
                return;
            }
        }

        selected_sensor_name = config.sensor_id;
    }

    private void tick () {
        if (config.sensor_id == "") {
            current_state = SensorState.MISSING;
            has_state = true;
            update_ui (SensorState.MISSING, "NA", _("No sensor selected"), "n/a", "temp");
            return;
        }

        double value;
        if (!backend.read_sensor (config.sensor_id, out value)) {
            current_state = SensorState.MISSING;
            has_state = true;
            update_ui (SensorState.MISSING, "NA", selected_sensor_name, "n/a", config.sensor_kind);
            return;
        }

        var kind = guess_kind_from_id (config.sensor_id, config.sensor_kind);
        var state = evaluate_state_with_hysteresis (kind, value);
        var icon_text = format_icon_text (kind, value);
        var formatted = format_value (kind, value);

        current_state = state;
        has_state = true;
        update_ui (state, icon_text, selected_sensor_name, formatted, kind);
    }

    private void update_ui (SensorState state, string icon_text, string sensor_desc, string value_desc, string kind) {
        bool show_degree = should_show_degree (state, icon_text, kind);
        string icon_name = renderer.render_icon (state, icon_text, show_degree);
        if (last_icon_name != icon_name) {
            int w, h;
            uint8[] argb = renderer.render_icon_argb (state, icon_text, show_degree, out w, out h);
            sni.set_icon_pixmap (w, h, argb);
            sni.set_tooltip ("%s: %s".printf (sensor_desc, value_desc), "");
            last_icon_name = icon_name;
        }

        dbusmenu.update_item_label ("sensor-info", _("Sensor: %s").printf (sensor_desc));
        dbusmenu.update_item_label ("value-info", _("Value: %s").printf (value_desc));
    }

    private SensorState evaluate_state_with_hysteresis (string kind, double value) {
        if (kind != "temp") {
            return SensorState.NORMAL;
        }

        double warn_h = Math.fmax (0.0, config.warn_hysteresis);
        double crit_h = Math.fmax (0.0, config.crit_hysteresis);

        if (!has_state || current_state == SensorState.MISSING) {
            return classify_initial_state (value);
        }

        switch (current_state) {
        case SensorState.CRIT:
            if (value >= config.crit - crit_h) {
                return SensorState.CRIT;
            }
            if (value >= config.warn) {
                return SensorState.WARN;
            }
            return SensorState.NORMAL;
        case SensorState.WARN:
            if (value >= config.crit) {
                return SensorState.CRIT;
            }
            if (value < config.warn - warn_h) {
                return SensorState.NORMAL;
            }
            return SensorState.WARN;
        case SensorState.NORMAL:
        default:
            if (value >= config.crit) {
                return SensorState.CRIT;
            }
            if (value >= config.warn) {
                return SensorState.WARN;
            }
            return SensorState.NORMAL;
        }
    }

    private SensorState classify_initial_state (double value) {
        if (value >= config.crit) {
            return SensorState.CRIT;
        }
        if (value >= config.warn) {
            return SensorState.WARN;
        }
        return SensorState.NORMAL;
    }

    private string guess_kind_from_id (string sensor_id, string fallback_kind) {
        if (sensor_id.contains ("/temp") || (sensor_id.contains ("_input") && sensor_id.contains ("temp"))) {
            return "temp";
        }
        if (sensor_id.contains ("/fan") || sensor_id.contains ("fan")) {
            return "fan";
        }
        if (sensor_id.contains ("/in") || sensor_id.contains ("volt")) {
            return "volt";
        }
        return fallback_kind;
    }

    private string format_icon_text (string kind, double value) {
        int short_value;

        switch (kind) {
        case "temp":
            short_value = (int) Math.round (value);
            break;
        case "fan":
            short_value = (int) Math.round (value / 100.0);
            break;
        case "volt":
            short_value = (int) Math.round (value * 10.0);
            break;
        default:
            short_value = (int) Math.round (value);
            break;
        }

        if (short_value > 999 || short_value < -99) {
            return "HI";
        }
        return "%d".printf (short_value);
    }

    private bool should_show_degree (SensorState state, string icon_text, string kind) {
        if (!config.show_degree) {
            return false;
        }
        if (state == SensorState.MISSING) {
            return false;
        }
        if (icon_text == "NA" || icon_text == "HI") {
            return false;
        }
        return kind == "temp";
    }

    private string format_value (string kind, double value) {
        switch (kind) {
        case "temp":
            return "%.1f C".printf (value);
        case "fan":
            return "%.0f RPM".printf (value);
        case "volt":
            return "%.3f V".printf (value);
        default:
            return "%.2f".printf (value);
        }
    }
}
