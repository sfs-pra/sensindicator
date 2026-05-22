public class InstanceManager : Object {
    private SensorBackend? backend;

    public InstanceManager (SensorBackend? backend = null) {
        this.backend = backend;
        DirUtils.create_with_parents (instances_dir (), 0755);
    }

    public bool valid_instance_id (string instance_id) {
        if (instance_id == "") {
            return false;
        }
        for (int i = 0; i < instance_id.length; i++) {
            char c = instance_id[i];
            bool ok = (c >= 'a' && c <= 'z')
                || (c >= 'A' && c <= 'Z')
                || (c >= '0' && c <= '9')
                || c == '-'
                || c == '_';
            if (!ok) {
                return false;
            }
        }
        return true;
    }

    public bool instance_exists (string instance_id) {
        return FileUtils.test (config_path_for (instance_id), FileTest.EXISTS);
    }

    public InstanceConfig load_instance (string instance_id) throws Error {
        if (!instance_exists (instance_id)) {
            throw new IOError.NOT_FOUND ("Instance '%s' not found".printf (instance_id));
        }
        var cfg = InstanceConfig.load_from_path (config_path_for (instance_id), instance_id);
        if (cfg.load_error != "") {
            throw new IOError.INVALID_DATA ("Config '%s' is invalid: %s".printf (instance_id, cfg.load_error));
        }
        return cfg;
    }

    public InstanceConfig create_instance (string instance_id, string display_name, string kind = "temp") throws Error {
        if (!valid_instance_id (instance_id)) {
            throw new IOError.INVALID_ARGUMENT ("Invalid instance id: use letters, numbers, '-' or '_' only");
        }
        if (instance_exists (instance_id)) {
            throw new IOError.EXISTS ("Instance '%s' already exists".printf (instance_id));
        }

        var cfg = new InstanceConfig ();
        cfg.instance_id = instance_id;
        cfg.display_name = display_name != "" ? display_name : instance_id;
        cfg.sensor_kind = kind != "" ? kind : "temp";
        cfg.config_path = config_path_for (instance_id);
        if (!cfg.save ()) {
            throw new IOError.FAILED ("Unable to save instance '%s'".printf (instance_id));
        }
        return cfg;
    }

    public bool save_instance (InstanceConfig config) {
        if (config.config_path == "") {
            config.config_path = config_path_for (config.instance_id);
        }
        return config.save ();
    }

    public bool delete_instance (string instance_id) {
        bool ok = true;
        string cfg_path = config_path_for (instance_id);

        if (FileUtils.test (cfg_path, FileTest.EXISTS)) {
            ok = FileUtils.remove (cfg_path) == 0;
        }

        if (!AutostartManager.disable (instance_id)) {
            ok = false;
        }
        return ok;
    }

    public bool set_autostart (string instance_id, bool enabled) {
        if (enabled) {
            try {
                var cfg = load_instance (instance_id);
                return AutostartManager.enable (cfg);
            } catch (Error e) {
                warning ("Unable to enable autostart: %s", e.message);
                return false;
            }
        }
        return AutostartManager.disable (instance_id);
    }

    public bool autostart_enabled (string instance_id) {
        return AutostartManager.is_enabled (instance_id);
    }

    public InstanceInfo[] list_instances () {
        string[] ids = {};
        try {
            Dir dir = Dir.open (instances_dir (), 0);
            string? name;
            while ((name = dir.read_name ()) != null) {
                if (!name.has_suffix (".ini")) {
                    continue;
                }
                ids += name.substring (0, name.length - 4);
            }
        } catch (Error e) {
            warning ("Unable to scan instances: %s", e.message);
        }

        InstanceInfo[] out_list = new InstanceInfo[ids.length];
        int pos = 0;
        foreach (var instance_id in ids) {
            try {
                var cfg = load_instance (instance_id);
                out_list[pos++] = build_info_from_config (cfg);
            } catch (Error e) {
                warning ("Skipping invalid config %s: %s", instance_id, e.message);
            }
        }

        if (pos < out_list.length) {
            InstanceInfo[] trimmed = new InstanceInfo[pos];
            for (int i = 0; i < pos; i++) {
                trimmed[i] = out_list[i];
            }
            out_list = trimmed;
        }

        sort_instances (out_list);
        return out_list;
    }

    private InstanceInfo build_info_from_config (InstanceConfig cfg) {
        string sensor_label = resolve_sensor_label (cfg.sensor_id);
        return new InstanceInfo (
            cfg.instance_id,
            cfg.display_name,
            cfg.sensor_id,
            sensor_label,
            cfg.sensor_kind,
            cfg.autostart,
            cfg.config_path
        );
    }

    private string resolve_sensor_label (string sensor_id) {
        if (sensor_id == "") {
            return "n/a";
        }
        if (backend == null) {
            return compact_sensor_label (sensor_id);
        }

        var sensors = backend.list_sensors (null);
        foreach (var sensor in sensors) {
            if (sensor.id == sensor_id) {
                return sensor.name;
            }
        }

        return compact_sensor_label (sensor_id);
    }

    private string compact_sensor_label (string sensor_id) {
        string[] parts = sensor_id.split ("/");
        if (parts.length >= 3) {
            return parts[2];
        }
        return sensor_id;
    }

    private void sort_instances (InstanceInfo[] infos) {
        for (int i = 0; i < infos.length; i++) {
            int best = i;
            for (int j = i + 1; j < infos.length; j++) {
                string name_j = infos[j].display_name;
                string name_best = infos[best].display_name;
                int cmp = name_j.collate (name_best);
                if (cmp < 0 || (cmp == 0 && infos[j].instance_id.collate (infos[best].instance_id) < 0)) {
                    best = j;
                }
            }
            if (best != i) {
                var tmp = infos[i];
                infos[i] = infos[best];
                infos[best] = tmp;
            }
        }
    }

    private string instances_dir () {
        return Path.build_filename (Environment.get_user_config_dir (), "sensindicator", "instances");
    }

    private string config_path_for (string instance_id) {
        return InstanceConfig.config_path_for_instance (instance_id);
    }
}
