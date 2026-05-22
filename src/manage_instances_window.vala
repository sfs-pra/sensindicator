public class ManageInstancesWindow : Gtk.Window {
    private InstanceManager manager;
    private SensorBackend backend;

    private Gtk.ListStore store;
    private Gtk.TreeView tree;
    private Gtk.TreeSelection selection;
    private InstanceInfo[] cached_infos = {};
    private FileMonitor? instances_monitor;
    private FileMonitor? autostart_monitor;
    private uint reload_timeout_id = 0;
    private uint status_timer_id = 0;
    private bool has_temporary_status = false;

    private Gtk.Button edit_button;
    private Gtk.Button delete_button;
    private Gtk.Button start_button;

    private Gtk.Label status_label;
    private Gtk.Label empty_state_label;

    public ManageInstancesWindow (InstanceManager manager, SensorBackend backend) {
        this.manager = manager;
        this.backend = backend;

        this.title = _("Manage Indicators");
        this.default_width = 622;
        this.default_height = 340;
        this.set_border_width (10);
        this.icon_name = "sensindicator";

        build_ui ();
        reload_instances ();
        setup_monitors ();

        this.delete_event.connect ((event) => {
            this.on_window_delete_event (event);
            return false;
        });
    }

    private void build_ui () {
        var root = new Gtk.Box (Gtk.Orientation.VERTICAL, 10);
        this.add (root);

        var title = new Gtk.Label (_("Manage Indicators"));
        title.xalign = 0.0f;
        title.get_style_context ().add_class ("title");
        root.pack_start (title, false, false, 0);

        var subtitle = new Gtk.Label (_("Tray icon order follows alphabetical name sort."));
        subtitle.xalign = 0.0f;
        subtitle.wrap = true;
        subtitle.get_style_context ().add_class ("dim-label");
        root.pack_start (subtitle, false, false, 0);

        store = new Gtk.ListStore (6, typeof (string), typeof (string), typeof (string), typeof (string), typeof (string), typeof (string));
        tree = new Gtk.TreeView.with_model (store);
        tree.headers_visible = true;
        tree.set_grid_lines (Gtk.TreeViewGridLines.HORIZONTAL);
        tree.tooltip_text = _("Double-click to edit. Tray icon order follows alphabetical name sort.");

        add_text_column (_("Name"), 0, true, 80, 0.0f);
        add_text_column (_("Sensor"), 2, true, 200, 0.0f);
        add_text_column (_("Kind"), 3, false, 60, 0.5f);
        add_status_column (_("Status"), 5, 70);
        add_toggle_column (_("Autostart"), 4, 80);

        selection = tree.get_selection ();
        selection.mode = Gtk.SelectionMode.SINGLE;
        selection.changed.connect ((sel) => {
            if (sel != null) {
                update_button_state ();
            }
        });

        /* Double-click opens Edit */
        tree.row_activated.connect ((path, column) => {
            on_edit_instance ();
        });

        var scrolled = new Gtk.ScrolledWindow (null, null);
        scrolled.add (tree);
        scrolled.set_policy (Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.AUTOMATIC);
        root.pack_start (scrolled, true, true, 0);

        empty_state_label = new Gtk.Label (_("No indicators yet. Create your first one."));
        empty_state_label.xalign = 0.0f;
        empty_state_label.set_no_show_all (true);
        empty_state_label.hide ();
        root.pack_start (empty_state_label, false, false, 0);

        status_label = new Gtk.Label ("");
        status_label.xalign = 0.0f;
        root.pack_start (status_label, false, false, 0);

        var buttons = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
        var actions_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
        actions_box.halign = Gtk.Align.START;

        var new_button = new Gtk.Button.with_label (_("New"));
        new_button.set_image (new Gtk.Image.from_icon_name ("list-add", Gtk.IconSize.BUTTON));
        new_button.set_always_show_image (true);
        new_button.tooltip_text = _("Create a new indicator config.");
        new_button.clicked.connect ((button) => {
            if (button != null) {
                on_new_instance ();
            }
        });
        actions_box.pack_start (new_button, false, false, 0);

        edit_button = new Gtk.Button.with_label (_("Edit"));
        edit_button.set_image (new Gtk.Image.from_icon_name ("document-edit", Gtk.IconSize.BUTTON));
        edit_button.set_always_show_image (true);
        edit_button.tooltip_text = _("Edit selected indicator settings.");
        edit_button.clicked.connect ((button) => {
            if (button != null) {
                on_edit_instance ();
            }
        });
        actions_box.pack_start (edit_button, false, false, 0);

        delete_button = new Gtk.Button.with_label (_("Delete"));
        delete_button.set_image (new Gtk.Image.from_icon_name ("edit-delete", Gtk.IconSize.BUTTON));
        delete_button.set_always_show_image (true);
        delete_button.tooltip_text = _("Delete selected indicator config and autostart entry.");
        delete_button.clicked.connect ((button) => {
            if (button != null) {
                on_delete_instance ();
            }
        });
        actions_box.pack_start (delete_button, false, false, 0);

        var action_separator = new Gtk.Separator (Gtk.Orientation.VERTICAL);
        action_separator.margin_start = 4;
        action_separator.margin_end = 4;
        actions_box.pack_start (action_separator, false, false, 0);

        start_button = new Gtk.Button.with_label (_("Launch"));
        start_button.set_image (new Gtk.Image.from_icon_name ("media-playback-start", Gtk.IconSize.BUTTON));
        start_button.set_always_show_image (true);
        start_button.tooltip_text = _("Start selected indicator now.");
        start_button.clicked.connect ((button) => {
            if (button != null) {
                on_start_instance ();
            }
        });
        actions_box.pack_start (start_button, false, false, 0);

        /* Autostart button removed — toggle is now inline in the table */

        var close_button = new Gtk.Button.with_label (_("Quit"));
        close_button.set_image (new Gtk.Image.from_icon_name ("application-exit", Gtk.IconSize.BUTTON));
        close_button.set_always_show_image (true);
        close_button.clicked.connect ((button) => {
            if (button != null) {
                on_close_clicked ();
            }
        });
        var spacer = new Gtk.Label ("");
        spacer.hexpand = true;

        buttons.pack_start (actions_box, false, false, 0);
        buttons.pack_start (spacer, true, true, 0);
        buttons.pack_end (close_button, false, false, 0);

        root.pack_end (buttons, false, false, 0);
        update_button_state ();
    }

    private void add_text_column (string title, int index, bool expand, int min_width, float xalign) {
        var renderer = new Gtk.CellRendererText ();
        renderer.xalign = xalign;
        var column = new Gtk.TreeViewColumn.with_attributes (title, renderer, "text", index);
        column.resizable = true;
        column.expand = expand;
        column.min_width = min_width;
        column.alignment = xalign;
        tree.append_column (column);
    }

    private void add_status_column (string title, int index, int min_width) {
        var renderer = new Gtk.CellRendererText ();
        renderer.xalign = 0.5f;
        var column = new Gtk.TreeViewColumn ();
        column.set_title (title);
        column.pack_start (renderer, true);
        column.set_cell_data_func (renderer, (col, cell, model, iter) => {
            string? val = null;
            model.get (iter, index, out val);
            var text_cell = (Gtk.CellRendererText) cell;
            if (val == "running") {
                text_cell.markup = "<span foreground='#2e8b57'>●</span>";
            } else {
                text_cell.markup = "<span foreground='#999999'>○</span>";
            }
        });
        column.min_width = min_width;
        column.alignment = 0.5f;
        tree.append_column (column);
    }

    private void add_toggle_column (string title, int index, int min_width) {
        var renderer = new Gtk.CellRendererToggle ();
        renderer.toggled.connect ((toggle, path_str) => {
            on_autostart_toggled (path_str);
        });
        var column = new Gtk.TreeViewColumn ();
        column.set_title (title);
        column.pack_start (renderer, false);
        column.set_cell_data_func (renderer, (col, cell, model, iter) => {
            string? val = null;
            model.get (iter, index, out val);
            ((Gtk.CellRendererToggle) cell).active = (val == _("On"));
        });
        column.min_width = min_width;
        column.alignment = 0.5f;
        tree.append_column (column);
    }

    private void set_temporary_status (string message, uint timeout_ms = 3000) {
        status_label.set_label (message);
        has_temporary_status = true;

        if (status_timer_id != 0) {
            Source.remove (status_timer_id);
        }

        status_timer_id = Timeout.add (timeout_ms, () => {
            status_timer_id = 0;
            has_temporary_status = false;
            update_default_status ();
            return false;
        });
    }

    private void update_default_status () {
        status_label.set_label (
            _("%u indicator(s)").printf (cached_infos.length)
        );
    }

    private void on_autostart_toggled (string path_str) {
        Gtk.TreeIter iter;
        if (!store.get_iter_from_string (out iter, path_str)) {
            return;
        }
        string? instance_id = null;
        store.get (iter, 1, out instance_id);
        if (instance_id == null) {
            return;
        }

        InstanceInfo? info = null;
        foreach (var i in cached_infos) {
            if (i.instance_id == instance_id) {
                info = i;
                break;
            }
        }
        if (info == null) {
            return;
        }

        bool target = !info.autostart_enabled;
        if (!manager.set_autostart (info.instance_id, target)) {
            show_error (_("Unable to update autostart for '%s'").printf (info.instance_id));
            return;
        }

        reload_instances ();
        set_temporary_status (
            _("%s autostart for '%s'").printf (target ? _("Enabled") : _("Disabled"), info.instance_id)
        );
    }

    private void setup_monitors () {
        try {
            var instances_dir = File.new_for_path (
                Path.build_filename (Environment.get_user_config_dir (), "sensindicator", "instances")
            );
            instances_monitor = instances_dir.monitor_directory (FileMonitorFlags.NONE);
            instances_monitor.changed.connect ((file, other_file, event_type) => {
                if (event_type == FileMonitorEvent.CREATED
                    || event_type == FileMonitorEvent.DELETED
                    || event_type == FileMonitorEvent.CHANGES_DONE_HINT
                    || event_type == FileMonitorEvent.MOVED_IN
                    || event_type == FileMonitorEvent.MOVED_OUT) {
                    on_instances_dir_changed (file);
                    on_instances_dir_changed (other_file);
                }
            });
        } catch (Error e) {
            warning ("Unable to monitor instances directory: %s", e.message);
        }

        try {
            var autostart_dir = File.new_for_path (
                Path.build_filename (Environment.get_user_config_dir (), "autostart")
            );
            autostart_monitor = autostart_dir.monitor_directory (FileMonitorFlags.NONE);
            autostart_monitor.changed.connect ((file, other_file, event_type) => {
                if (event_type == FileMonitorEvent.CREATED
                    || event_type == FileMonitorEvent.DELETED
                    || event_type == FileMonitorEvent.CHANGES_DONE_HINT
                    || event_type == FileMonitorEvent.MOVED_IN
                    || event_type == FileMonitorEvent.MOVED_OUT) {
                    on_autostart_dir_changed (file);
                    on_autostart_dir_changed (other_file);
                }
            });
        } catch (Error e) {
            warning ("Unable to monitor autostart directory: %s", e.message);
        }
    }

    private void teardown_monitors () {
        if (instances_monitor != null) {
            instances_monitor.cancel ();
            instances_monitor = null;
        }

        if (autostart_monitor != null) {
            autostart_monitor.cancel ();
            autostart_monitor = null;
        }

        if (reload_timeout_id != 0) {
            Source.remove (reload_timeout_id);
            reload_timeout_id = 0;
        }

        if (status_timer_id != 0) {
            Source.remove (status_timer_id);
            status_timer_id = 0;
        }
    }

    private void schedule_reload () {
        if (reload_timeout_id != 0) {
            return;
        }

        reload_timeout_id = Timeout.add (200, () => {
            reload_timeout_id = 0;
            reload_instances ();
            return false;
        });
    }

    private void on_instances_dir_changed (File? file) {
        if (!is_instance_config_file (file)) {
            return;
        }
        schedule_reload ();
    }

    private void on_autostart_dir_changed (File? file) {
        if (!is_autostart_file (file)) {
            return;
        }
        schedule_reload ();
    }

    private bool is_instance_config_file (File? file) {
        if (file == null) {
            return false;
        }
        string? path = file.get_path ();
        return path != null && path.has_suffix (".ini");
    }

    private bool is_autostart_file (File? file) {
        if (file == null) {
            return false;
        }
        string? basename = file.get_basename ();
        return basename != null
            && basename.has_prefix ("sensindicator-")
            && basename.has_suffix (".desktop");
    }

    private void reload_instances () {
        string? selected_id = selected_instance_id ();

        cached_infos = manager.list_instances ();
        store.clear ();

        Gtk.TreeIter iter;
        foreach (var info in cached_infos) {
            store.append (out iter);
            string running = is_instance_running (info.instance_id) ? "running" : "stopped";
            store.set (
                iter,
                0, info.display_name,
                1, info.instance_id,
                2, info.sensor_label,
                3, translate_kind (info.sensor_kind),
                4, info.autostart_enabled ? _("On") : _("Off"),
                5, running
            );
        }

        if (selected_id != null) {
            reselect_by_instance_id (selected_id);
        }

        if (!has_temporary_status) {
            update_default_status ();
        }
        if (cached_infos.length == 0) {
            empty_state_label.show ();
        } else {
            empty_state_label.hide ();
        }
        update_button_state ();
    }

    private void reselect_by_instance_id (string instance_id) {
        Gtk.TreeIter iter;
        if (!store.get_iter_first (out iter)) {
            return;
        }

        do {
            string? row_id = null;
            store.get (iter, 1, out row_id);
            if (row_id == instance_id) {
                selection.select_iter (iter);
                return;
            }
        } while (store.iter_next (ref iter));
    }

    private string? selected_instance_id () {
        Gtk.TreeModel? model;
        Gtk.TreeIter iter;
        if (!selection.get_selected (out model, out iter)) {
            return null;
        }
        string? instance_id = null;
        model.get (iter, 1, out instance_id);
        return instance_id;
    }

    private InstanceInfo? get_selected_info () {
        string? id = selected_instance_id ();
        if (id == null) {
            return null;
        }
        foreach (var info in cached_infos) {
            if (info.instance_id == id) {
                return info;
            }
        }
        return null;
    }

    private void update_button_state () {
        var selected = get_selected_info ();
        bool has_selection = selected != null;
        edit_button.set_sensitive (has_selection);
        delete_button.set_sensitive (has_selection);
        start_button.set_sensitive (has_selection);

    }

    private void on_new_instance () {
        string provisional_id = next_instance_id_for_name (_("New indicator"));
        var cfg = new InstanceConfig ();
        cfg.instance_id = provisional_id;
        cfg.display_name = "";
        cfg.sensor_kind = "temp";
        cfg.config_path = InstanceConfig.config_path_for_instance (provisional_id);

        var prefs = new PreferencesWindow (cfg, backend, PreferencesMode.CONFIG_ONLY, (updated, save_requested) => {
            string display_name = updated.display_name.strip ();
            if (display_name == "") {
                show_error (_("Enter indicator name."));
                return false;
            }

            string final_id = next_instance_id_for_name (display_name);
            updated.instance_id = final_id;
            updated.display_name = display_name;
            updated.config_path = InstanceConfig.config_path_for_instance (final_id);

            if (!save_requested) {
                return true;
            }

            if (!manager.save_instance (updated)) {
                show_error (_("Unable to save indicator '%s'").printf (display_name));
                return false;
            }
            reload_instances ();
            set_temporary_status (_("Created indicator '%s'").printf (display_name));
            return true;
        });
        prefs.set_transient_for (this);
        prefs.show_for_instance ();
    }

    private void on_edit_instance () {
        var info = get_selected_info ();
        if (info == null) {
            return;
        }

        try {
            var cfg = manager.load_instance (info.instance_id);
            var prefs = new PreferencesWindow (cfg, backend, PreferencesMode.CONFIG_ONLY, (updated, save_requested) => {
                if (!manager.save_instance (updated)) {
                    show_error (_("Unable to save indicator '%s'").printf (updated.instance_id));
                    return false;
                }
                bool applied = InstanceIpcClient.reload_instance (updated.instance_id);
                reload_instances ();
                if (!save_requested) {
                    set_temporary_status (_("Saved '%s'. Running indicator not found.").printf (updated.instance_id));
                    return true;
                }
                if (applied) {
                    set_temporary_status (_("Saved and applied to indicator '%s'").printf (updated.instance_id));
                } else {
                    set_temporary_status (_("Saved '%s'. Running indicator not found.").printf (updated.instance_id));
                }
                return true;
            });
            prefs.set_transient_for (this);
            prefs.show_for_instance ();
        } catch (Error e) {
            show_error (e.message);
        }
    }

    private void on_delete_instance () {
        var info = get_selected_info ();
        if (info == null) {
            return;
        }

        var dialog = new Gtk.MessageDialog (
            this,
            Gtk.DialogFlags.MODAL,
            Gtk.MessageType.WARNING,
            Gtk.ButtonsType.NONE,
            _("Delete indicator '%s'?").printf (info.display_name)
        );
        dialog.secondary_text = _("Config and autostart entry will be removed. Running indicator process will not be terminated.");
        dialog.add_button (_("Cancel"), Gtk.ResponseType.CANCEL);
        dialog.add_button (_("Delete"), Gtk.ResponseType.OK);
        int response = dialog.run ();
        dialog.destroy ();

        if (response != Gtk.ResponseType.OK) {
            return;
        }

        if (!manager.delete_instance (info.instance_id)) {
            show_error (_("Unable to delete indicator '%s'").printf (info.instance_id));
            return;
        }

        reload_instances ();
        set_temporary_status (_("Deleted indicator '%s'").printf (info.instance_id));
    }

    private void on_start_instance () {
        var info = get_selected_info ();
        if (info == null) {
            return;
        }

        try {
            Process.spawn_command_line_async ("sensindicator --instance %s".printf (info.instance_id));
            set_temporary_status (_("Started indicator '%s'").printf (info.instance_id));
            /* Refresh status after process has time to register on D-Bus */
            Timeout.add (1000, () => {
                reload_instances ();
                return false;
            });
        } catch (Error e) {
            show_error (_("Unable to start indicator: %s").printf (e.message));
        }
    }



    private string translate_kind (string kind) {
        switch (kind) {
        case "temp": return _("temp");
        case "fan":  return _("fan");
        case "volt": return _("volt");
        default:     return kind;
        }
    }

    private bool is_instance_running (string instance_id) {
        string bus_name = InstanceIpcNaming.bus_name_for (instance_id);
        try {
            var connection = Bus.get_sync (BusType.SESSION);
            var result = connection.call_sync (
                "org.freedesktop.DBus",
                "/org/freedesktop/DBus",
                "org.freedesktop.DBus",
                "NameHasOwner",
                new GLib.Variant ("(s)", bus_name),
                new GLib.VariantType ("(b)"),
                DBusCallFlags.NONE,
                500,
                null
            );
            bool has_owner;
            result.get ("(b)", out has_owner);
            return has_owner;
        } catch (Error e) {
            return false;
        }
    }

    private void show_error (string message) {
        var dialog = new Gtk.MessageDialog (
            this,
            Gtk.DialogFlags.MODAL,
            Gtk.MessageType.ERROR,
            Gtk.ButtonsType.CLOSE,
            "%s".printf (message)
        );
        dialog.run ();
        dialog.destroy ();
    }

    private void on_close_clicked () {
        teardown_monitors ();
        this.destroy ();
    }

    private bool on_window_delete_event (Gdk.EventAny _event) {
        teardown_monitors ();
        return false;
    }

    private string next_instance_id_for_name (string name) {
        string base_id = slugify_name (name);
        string candidate = base_id;
        int suffix = 2;
        while (manager.instance_exists (candidate)) {
            candidate = "%s-%d".printf (base_id, suffix);
            suffix++;
        }
        return candidate;
    }

    private string slugify_name (string name) {
        StringBuilder out_id = new StringBuilder ();
        bool prev_dash = false;

        for (int i = 0; i < name.length; i++) {
            char c = name[i];
            bool is_alpha = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
            bool is_digit = c >= '0' && c <= '9';

            if (is_alpha || is_digit) {
                char lower = c;
                if (c >= 'A' && c <= 'Z') {
                    lower = (char) (c - 'A' + 'a');
                }
                out_id.append_c (lower);
                prev_dash = false;
                continue;
            }

            if (!prev_dash && out_id.len > 0) {
                out_id.append_c ('-');
                prev_dash = true;
            }
        }

        string raw = out_id.str;
        if (raw.has_suffix ("-")) {
            raw = raw.substring (0, raw.length - 1);
        }
        if (raw == "") {
            return "indicator";
        }
        return raw;
    }
}
