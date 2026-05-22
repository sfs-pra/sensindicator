public delegate bool PreferencesApplyHandler (InstanceConfig updated, bool save_requested);

public enum PreferencesMode {
    LIVE_INSTANCE,
    CONFIG_ONLY,
}

public class PreferencesWindow : Gtk.Window {
    private InstanceConfig config;
    private SensorBackend backend;
    private PreferencesApplyHandler on_apply;
    private PreferencesMode mode;

    private SensorInfo[] cached_sensors = {};
    private bool loading_ui = false;
    private bool dirty = false;

    private Gtk.Entry name_entry;
    private Gtk.CheckButton autostart_check;
    private Gtk.ComboBoxText type_combo;
    private Gtk.ComboBoxText sensor_combo;
    private Gtk.SpinButton interval_spin;
    private Gtk.SpinButton warn_spin;
    private Gtk.SpinButton warn_hyst_spin;
    private Gtk.SpinButton crit_spin;
    private Gtk.SpinButton crit_hyst_spin;
    private Gtk.CheckButton show_degree_check;
    private Gtk.Label validation_label;
    private Gtk.Label subtitle_label;
    private Gtk.Button save_button;
    private Gtk.Box content_box;
    private Gtk.Box loading_box;
    private uint sensors_reload_idle_id = 0;

    public PreferencesWindow (
        InstanceConfig config,
        SensorBackend backend,
        PreferencesMode mode,
        owned PreferencesApplyHandler on_apply
    ) {
        this.config = config;
        this.backend = backend;
        this.mode = mode;
        this.on_apply = (owned) on_apply;

        this.title = _("Indicator Preferences");
        this.default_width = 490;
        this.set_border_width (10);
        this.icon_name = "sensindicator";

        build_ui ();
        refresh_mode_ui ();
        connect_signals ();

        load_from_config ();
        this.show_all ();
        this.hide ();

        this.delete_event.connect ((event) => request_close ());
    }

    public void show_for_instance () {
        cancel_pending_sensor_reload ();
        load_from_config ();

        /* Show window immediately with loading text */
        content_box.set_no_show_all (true);
        content_box.hide ();
        loading_box.set_no_show_all (false);
        loading_box.show_all ();
        this.show_all ();
        this.present ();

        /* Load sensors in idle — UI renders first */
        sensors_reload_idle_id = Idle.add (() => {
            sensors_reload_idle_id = 0;
            reload_sensors ();
            loading_box.hide ();
            loading_box.set_no_show_all (true);
            content_box.set_no_show_all (false);
            content_box.show_all ();
            this.resize (1, 1);
            return false;
        });
    }

    public void load_from_config () {
        loading_ui = true;

        name_entry.text = config.display_name;
        autostart_check.active = config.autostart;
        type_combo.set_active_id (config.sensor_kind != "" ? config.sensor_kind : "temp");
        sensor_combo.set_active_id (config.sensor_id);
        interval_spin.value = (double) config.interval_ms;
        warn_spin.value = config.warn;
        warn_hyst_spin.value = config.warn_hysteresis;
        crit_spin.value = config.crit;
        crit_hyst_spin.value = config.crit_hysteresis;
        show_degree_check.active = config.show_degree;

        loading_ui = false;
        mark_dirty (false);
        validate_form ();
    }

    public void reload_sensors () {
        string? selected_id = sensor_combo.get_active_id ();
        cached_sensors = backend.list_sensors (null);
        populate_sensor_list (type_combo.get_active_id (), selected_id);
        validate_form ();
    }

    private void build_ui () {
        var root = new Gtk.Box (Gtk.Orientation.VERTICAL, 10);
        this.add (root);

        var title_label = new Gtk.Label (_("Indicator settings"));
        title_label.xalign = 0.0f;
        title_label.get_style_context ().add_class ("title");
        root.pack_start (title_label, false, false, 0);

        subtitle_label = new Gtk.Label ("");
        subtitle_label.xalign = 0.0f;
        subtitle_label.wrap = true;
        subtitle_label.margin_top = 0;
        subtitle_label.margin_bottom = 0;
        subtitle_label.set_no_show_all (true);
        subtitle_label.hide ();
        root.pack_start (subtitle_label, false, false, 0);

        /* ── Loading indicator ── */
        loading_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 12);
        loading_box.valign = Gtk.Align.CENTER;
        loading_box.set_no_show_all (true);
        loading_box.hide ();
        var loading_label = new Gtk.Label (_("Reading sensors…"));
        loading_label.get_style_context ().add_class ("dim-label");
        loading_box.pack_start (loading_label, false, false, 0);
        root.pack_start (loading_box, true, true, 0);

        /* ── Main content ── */
        content_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 6);
        root.pack_start (content_box, false, false, 0);

        var indicator_section = new Gtk.Label (_("Indicator"));
        indicator_section.xalign = 0.0f;
        indicator_section.get_style_context ().add_class ("dim-label");
        content_box.pack_start (indicator_section, false, false, 0);

        var indicator_grid = new Gtk.Grid ();
        indicator_grid.column_spacing = 10;
        indicator_grid.row_spacing = 5;
        indicator_grid.margin_start = 6;
        indicator_grid.margin_end = 6;
        content_box.pack_start (indicator_grid, false, false, 0);

        var name_label = new Gtk.Label (_("Name"));
        name_label.xalign = 0.0f;
        name_label.set_size_request (120, -1);
        indicator_grid.attach (name_label, 0, 0, 1, 1);
        name_entry = new Gtk.Entry ();
        name_entry.hexpand = true;
        name_entry.tooltip_text = _("Indicator name. Tray icon order follows alphabetical name sort.");
        indicator_grid.attach (name_entry, 1, 0, 1, 1);

        var type_label = new Gtk.Label (_("Type"));
        type_label.xalign = 0.0f;
        type_label.set_size_request (120, -1);
        indicator_grid.attach (type_label, 0, 1, 1, 1);
        type_combo = new Gtk.ComboBoxText ();
        type_combo.append ("temp", _("Temperature"));
        type_combo.append ("fan", _("Fan"));
        type_combo.append ("volt", _("Voltage"));
        type_combo.append ("all", _("All"));
        type_combo.hexpand = true;
        type_combo.tooltip_text = _("Filter the sensor list by sensor type.");
        indicator_grid.attach (type_combo, 1, 1, 1, 1);

        var sensor_label = new Gtk.Label (_("Sensor"));
        sensor_label.xalign = 0.0f;
        sensor_label.set_size_request (120, -1);
        indicator_grid.attach (sensor_label, 0, 2, 1, 1);
        sensor_combo = new Gtk.ComboBoxText ();
        sensor_combo.hexpand = true;
        sensor_combo.tooltip_text = _("Sensor used by this indicator. Names are taken from libsensors.");
        indicator_grid.attach (sensor_combo, 1, 2, 1, 1);

        var interval_label = new Gtk.Label (_("Refresh (ms)"));
        interval_label.xalign = 0.0f;
        indicator_grid.attach (interval_label, 0, 3, 1, 1);
        interval_spin = new Gtk.SpinButton.with_range (250.0, 60000.0, 100.0);
        interval_spin.hexpand = true;
        interval_spin.tooltip_text = _("How often sensor value is refreshed.");
        indicator_grid.attach (interval_spin, 1, 3, 1, 1);

        autostart_check = new Gtk.CheckButton.with_label (_("Autostart"));
        autostart_check.tooltip_text = _("Launch this indicator automatically on login.");
        indicator_grid.attach (autostart_check, 0, 4, 2, 1);

        var thresholds_section = new Gtk.Label (_("Thresholds"));
        thresholds_section.xalign = 0.0f;
        thresholds_section.get_style_context ().add_class ("dim-label");
        thresholds_section.margin_top = 4;
        content_box.pack_start (thresholds_section, false, false, 0);

        var tgrid = new Gtk.Grid ();
        tgrid.column_spacing = 6;
        tgrid.row_spacing = 5;
        tgrid.margin_start = 6;
        tgrid.margin_end = 6;
        content_box.pack_start (tgrid, false, false, 0);

        /* Warn row: colored square + colored label + threshold spin + rollback label + hyst spin */
        var warn_color = new Gtk.DrawingArea ();
        warn_color.set_size_request (16, 16);
        warn_color.valign = Gtk.Align.CENTER;
        warn_color.draw.connect ((cr) => {
            cr.set_source_rgb (0.70, 0.48, 0.05);
            cr.rectangle (0, 0, 16, 16);
            cr.fill ();
            return true;
        });
        tgrid.attach (warn_color, 0, 0, 1, 1);

        var warn_label = new Gtk.Label (_("Warn"));
        warn_label.xalign = 0.0f;
        warn_label.set_size_request (50, -1);
        tgrid.attach (warn_label, 1, 0, 1, 1);

        warn_spin = new Gtk.SpinButton.with_range (-100.0, 250.0, 0.5);
        warn_spin.width_chars = 7;
        warn_spin.tooltip_text = _("Temperature where state changes from normal to warning.");
        tgrid.attach (warn_spin, 2, 0, 1, 1);

        var warn_ret_label = new Gtk.Label (_("rollback"));
        warn_ret_label.xalign = 1.0f;
        tgrid.attach (warn_ret_label, 3, 0, 1, 1);

        warn_hyst_spin = new Gtk.SpinButton.with_range (0.0, 50.0, 0.1);
        warn_hyst_spin.width_chars = 5;
        warn_hyst_spin.tooltip_text = _("Degrees below threshold to return to normal. Prevents icon flickering.");
        tgrid.attach (warn_hyst_spin, 4, 0, 1, 1);

        /* Crit row: colored square + colored label + threshold spin + rollback label + hyst spin */
        var crit_color = new Gtk.DrawingArea ();
        crit_color.set_size_request (16, 16);
        crit_color.valign = Gtk.Align.CENTER;
        crit_color.draw.connect ((cr) => {
            cr.set_source_rgb (0.64, 0.16, 0.16);
            cr.rectangle (0, 0, 16, 16);
            cr.fill ();
            return true;
        });
        tgrid.attach (crit_color, 0, 1, 1, 1);

        var crit_label = new Gtk.Label (_("Crit"));
        crit_label.xalign = 0.0f;
        crit_label.set_size_request (50, -1);
        tgrid.attach (crit_label, 1, 1, 1, 1);

        crit_spin = new Gtk.SpinButton.with_range (-100.0, 250.0, 0.5);
        crit_spin.width_chars = 7;
        crit_spin.tooltip_text = _("Temperature where state changes from warning to critical.");
        tgrid.attach (crit_spin, 2, 1, 1, 1);

        var crit_ret_label = new Gtk.Label (_("rollback"));
        crit_ret_label.xalign = 1.0f;
        tgrid.attach (crit_ret_label, 3, 1, 1, 1);

        crit_hyst_spin = new Gtk.SpinButton.with_range (0.0, 50.0, 0.1);
        crit_hyst_spin.width_chars = 5;
        crit_hyst_spin.tooltip_text = _("Degrees below threshold to drop from critical to warning. Prevents icon flickering.");
        tgrid.attach (crit_hyst_spin, 4, 1, 1, 1);

        /* Show degree checkbox */
        show_degree_check = new Gtk.CheckButton.with_label (_("Show degree mark for temperatures"));
        show_degree_check.tooltip_text = _("Append degree mark to numeric icon text for temperature sensors.");
        tgrid.attach (show_degree_check, 0, 2, 5, 1);

        /* ── Footer: status + buttons ── */
        validation_label = new Gtk.Label ("");
        validation_label.xalign = 0.0f;
        validation_label.hexpand = true;
        validation_label.wrap = true;
        validation_label.set_no_show_all (true);
        validation_label.hide ();

        var footer = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
        var actions = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
        actions.halign = Gtk.Align.END;
        footer.pack_start (validation_label, true, true, 0);

        var cancel_button = new Gtk.Button.with_label (_("Cancel"));
        cancel_button.set_image (new Gtk.Image.from_icon_name ("window-close", Gtk.IconSize.BUTTON));
        cancel_button.set_always_show_image (true);
        cancel_button.clicked.connect (() => {
            request_close ();
        });
        actions.pack_start (cancel_button, false, false, 0);

        save_button = new Gtk.Button.with_label (_("OK"));
        save_button.set_image (new Gtk.Image.from_icon_name ("document-save", Gtk.IconSize.BUTTON));
        save_button.set_always_show_image (true);

        save_button.tooltip_text = _("Save and apply settings.");
        save_button.clicked.connect (() => {
            save_and_apply ();
        });
        actions.pack_start (save_button, false, false, 0);

        footer.pack_end (actions, false, false, 0);
        content_box.pack_start (footer, false, false, 0);
    }

    private void connect_signals () {
        name_entry.changed.connect (() => {
            mark_dirty (true);
            validate_form ();
        });
        type_combo.changed.connect (() => {
            populate_sensor_list (type_combo.get_active_id (), sensor_combo.get_active_id ());
            mark_dirty (true);
            validate_form ();
        });
        sensor_combo.changed.connect (() => {
            mark_dirty (true);
            validate_form ();
        });
        warn_spin.value_changed.connect (() => {
            mark_dirty (true);
            validate_form ();
        });
        crit_spin.value_changed.connect (() => {
            mark_dirty (true);
            validate_form ();
        });
        warn_hyst_spin.value_changed.connect (() => {
            mark_dirty (true);
            validate_form ();
        });
        crit_hyst_spin.value_changed.connect (() => {
            mark_dirty (true);
            validate_form ();
        });
        interval_spin.value_changed.connect (() => {
            mark_dirty (true);
            validate_form ();
        });
        show_degree_check.toggled.connect (() => {
            mark_dirty (true);
            validate_form ();
        });
        autostart_check.toggled.connect (() => {
            mark_dirty (true);
            validate_form ();
        });
    }

    private void refresh_mode_ui () {
        subtitle_label.set_label (_("Configure the selected indicator and its autostart behavior."));
        subtitle_label.get_style_context ().add_class ("dim-label");
        subtitle_label.show ();
    }

    private void populate_sensor_list (string? kind_filter, string? selected_sensor_id) {
        loading_ui = true;

        sensor_combo.remove_all ();
        string? first_id = null;

        foreach (var sensor in cached_sensors) {
            if (kind_filter != null && kind_filter != "all" && sensor.kind != kind_filter) {
                continue;
            }

            if (first_id == null) {
                first_id = sensor.id;
            }

            string label = sensor.name;
            double value;
            if (backend.read_sensor (sensor.id, out value)) {
                label = "%s    %s".printf (sensor.name, format_sensor_value (sensor.kind, value));
            }
            sensor_combo.append (sensor.id, label);
        }

        if (config.sensor_id != "") {
            sensor_combo.set_active_id (config.sensor_id);
        }
        if (sensor_combo.get_active_id () == null && selected_sensor_id != null) {
            sensor_combo.set_active_id (selected_sensor_id);
        }
        if (sensor_combo.get_active_id () == null && first_id != null) {
            sensor_combo.set_active_id (first_id);
        }

        loading_ui = false;
    }

    private string format_sensor_value (string kind, double value) {
        switch (kind) {
        case "temp":
            return "%.1f \u00b0C".printf (value);
        case "fan":
            return "%.0f RPM".printf (value);
        case "volt":
            return "%.3f V".printf (value);
        default:
            return "%.2f".printf (value);
        }
    }

    private void mark_dirty (bool next_dirty) {
        if (loading_ui) {
            return;
        }
        dirty = next_dirty;
    }

    private bool validate_form () {
        var candidate = collect_config_from_widgets ();
        string message;
        bool valid = candidate.validate (out message);

        if (candidate.display_name.strip () == "") {
            valid = false;
            message = _("Enter indicator name.");
        }

        if (candidate.sensor_id == "") {
            valid = false;
            message = _("select a sensor");
        }

        if (valid) {
            validation_label.set_label ("");
            validation_label.hide ();
        } else {
            set_validation_error (message);
        }

        save_button.set_sensitive (valid);
        return valid;
    }

    private void set_validation_error (string message) {
        validation_label.set_markup ("<span foreground='#cc3333'>" + GLib.Markup.escape_text (message) + "</span>");
        validation_label.show ();
    }

    private void set_validation_ok (string message) {
        validation_label.set_markup ("<span foreground='#2e8b57'>" + GLib.Markup.escape_text (message) + "</span>");
        validation_label.show ();
    }

    private InstanceConfig collect_config_from_widgets () {
        var out_cfg = config.copy ();

        out_cfg.display_name = name_entry.text;
        out_cfg.sensor_id = sensor_combo.get_active_id () ?? "";
        out_cfg.sensor_kind = resolve_sensor_kind (out_cfg.sensor_id, type_combo.get_active_id () ?? out_cfg.sensor_kind);
        out_cfg.warn = warn_spin.value;
        out_cfg.crit = crit_spin.value;
        out_cfg.warn_hysteresis = warn_hyst_spin.value;
        out_cfg.crit_hysteresis = crit_hyst_spin.value;
        out_cfg.interval_ms = (uint) interval_spin.get_value_as_int ();
        out_cfg.show_degree = show_degree_check.active;

        return out_cfg;
    }

    private string resolve_sensor_kind (string sensor_id, string fallback) {
        foreach (var sensor in cached_sensors) {
            if (sensor.id == sensor_id) {
                return sensor.kind;
            }
        }
        return fallback;
    }

    private bool request_close () {
        cancel_pending_sensor_reload ();

        if (!dirty) {
            this.hide ();
            return true;
        }

        var dialog = new Gtk.MessageDialog (
            this,
            Gtk.DialogFlags.MODAL,
            Gtk.MessageType.WARNING,
            Gtk.ButtonsType.NONE,
            _("Discard unsaved changes?")
        );
        dialog.secondary_text = _("You have unsaved changes in preferences.");
        dialog.add_button (_("Keep editing"), Gtk.ResponseType.CANCEL);
        dialog.add_button (_("Discard"), Gtk.ResponseType.OK);

        int response = dialog.run ();
        dialog.destroy ();

        if (response == Gtk.ResponseType.OK) {
            load_from_config ();
            this.hide ();
        }
        return true;
    }

    private void cancel_pending_sensor_reload () {
        if (sensors_reload_idle_id != 0) {
            Source.remove (sensors_reload_idle_id);
            sensors_reload_idle_id = 0;
        }
    }

    private void save_and_apply () {
        if (!validate_form ()) {
            return;
        }

        var updated = collect_config_from_widgets ();

        if (!on_apply (updated, true)) {
            set_validation_error (_("Unable to save settings."));
            return;
        }

        updated.autostart = autostart_check.active;
        bool autostart_ok;
        if (autostart_check.active) {
            autostart_ok = AutostartManager.enable (updated);
        } else {
            autostart_ok = AutostartManager.disable (updated.instance_id);
        }

        if (!autostart_ok) {
            set_validation_error (_("Unable to update autostart settings."));
            return;
        }

        config.apply_from (updated);
        mark_dirty (false);

        switch (mode) {
        case PreferencesMode.LIVE_INSTANCE:
            set_validation_ok (_("Saved and applied."));
            break;
        case PreferencesMode.CONFIG_ONLY:
            set_validation_ok (_("Saved and applied to running indicator when available."));
            break;
        default:
            set_validation_ok (_("Saved."));
            break;
        }

        this.hide ();
    }
}
