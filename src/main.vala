private const int SIGNAL_INT = 2;
private const int SIGNAL_TERM = 15;

private void install_shutdown_signal_handlers (IndicatorRuntime runtime) {
    Unix.signal_add (SIGNAL_INT, () => {
        runtime.request_shutdown ();
        return Source.REMOVE;
    });

    Unix.signal_add (SIGNAL_TERM, () => {
        runtime.request_shutdown ();
        return Source.REMOVE;
    });
}

private int run_list_mode (CliOptions options) {
    SensorBackend backend;
    try {
        backend = new SensorBackend ();
    } catch (Error e) {
        stderr.printf (_("Failed to initialize sensor backend: %s\n"), e.message);
        return 1;
    }

    var sensors = backend.list_sensors (options.kind_filter);
    if (sensors.length == 0) {
        print (_("No sensors found\n"));
        return 0;
    }

    foreach (var sensor in sensors) {
        double value;
        string current = "n/a";
        if (backend.read_sensor (sensor.id, out value)) {
            switch (sensor.kind) {
            case "temp":
                current = "%.1f C".printf (value);
                break;
            case "fan":
                current = "%.0f RPM".printf (value);
                break;
            case "volt":
                current = "%.3f V".printf (value);
                break;
            default:
                current = "%.3f".printf (value);
                break;
            }
        }

        if (options.verbose) {
            print ("Name: %-30s Kind: %-5s Value: %-10s ID: %s\n", sensor.name, sensor.kind, current, sensor.id);
        } else {
            print ("%-30s %-5s %-10s %s\n", sensor.name, sensor.kind, current, sensor.id);
        }
    }

    return 0;
}

private int run_indicator_mode (string[] args, CliOptions options) {
    Gtk.init (ref args);

    if (InstanceIpcClient.is_running (options.instance_name)) {
        InstanceIpcClient.quit_instance (options.instance_name);
        for (int i = 0; i < 20; i++) {
            if (!InstanceIpcClient.is_running (options.instance_name)) {
                break;
            }
            Thread.usleep (100 * 1000);
        }
    }

    InstanceConfig config = InstanceConfig.load (options);

    SensorBackend backend;
    try {
        backend = new SensorBackend ();
    } catch (Error e) {
        stderr.printf (_("Failed to initialize sensor backend: %s\n"), e.message);
        return 1;
    }

    var runtime = new IndicatorRuntime (config, backend);
    runtime.start ();
    install_shutdown_signal_handlers (runtime);

    Gtk.main ();
    return 0;
}

private int run_manager_mode (string[] args) {
    var app = new ManageInstancesApplication ();
    string[] app_args = { args[0] };
    return app.run (app_args);
}

public static int main (string[] args) {
    init_i18n ();

    try {
        var options = CliOptions.parse (args);
        if (options.show_help) {
            CliOptions.print_help ();
            return 0;
        }
        if (options.list_sensors) {
            return run_list_mode (options);
        }
        if (options.manage_instances) {
            return run_manager_mode (args);
        }
        return run_indicator_mode (args, options);
    } catch (Error e) {
        stderr.printf ("%s\n", e.message);
        CliOptions.print_help ();
        return 2;
    }
}
