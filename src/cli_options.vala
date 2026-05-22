public class CliOptions : Object {
    public bool show_help { get; private set; default = false; }
    public bool list_sensors { get; private set; default = false; }
    public bool manage_instances { get; private set; default = false; }
    public string? kind_filter { get; private set; default = null; }
    public string instance_name { get; private set; default = "default"; }
    public string? sensor_id { get; private set; default = null; }
    public string? config_path { get; private set; default = null; }
    public bool verbose { get; private set; default = false; }

    public static CliOptions parse (string[] args) throws Error {
        var options = new CliOptions ();

        for (int i = 1; i < args.length; i++) {
            string arg = normalize_arg (args[i]);

            if (arg == "--") {
                break;
            }

            if (arg == "--list-sensors") {
                options.list_sensors = true;
                continue;
            }

            if (arg == "--manage-instances") {
                options.manage_instances = true;
                continue;
            }

            if (arg == "--verbose") {
                options.verbose = true;
                continue;
            }

            if (arg == "-h" || arg == "--help") {
                options.show_help = true;
                continue;
            }

            if (arg.has_prefix ("--kind")) {
                options.kind_filter = read_option_value (args, ref i, arg, "--kind", _("--kind requires a value"));
                continue;
            }

            if (arg.has_prefix ("--instance")) {
                options.instance_name = read_option_value (args, ref i, arg, "--instance", _("--instance requires a value"));
                continue;
            }

            if (arg.has_prefix ("--sensor")) {
                options.sensor_id = read_option_value (args, ref i, arg, "--sensor", _("--sensor requires a value"));
                continue;
            }

            if (arg.has_prefix ("--config")) {
                options.config_path = read_option_value (args, ref i, arg, "--config", _("--config requires a value"));
                continue;
            }

            if (arg.has_prefix ("--")) {
                throw new OptionError.BAD_VALUE (_("Unknown option: %s").printf (arg));
            }

            // Ignore non-option positional args for desktop launchers.
        }

        return options;
    }

    private static string read_option_value (
        string[] args,
        ref int index,
        string arg,
        string option_name,
        string missing_value_error
    ) throws Error {
        string prefix = "%s=".printf (option_name);
        if (arg.has_prefix (prefix)) {
            string inline_value = arg.substring (prefix.length);
            if (inline_value != "") {
                return normalize_arg (inline_value);
            }
        }

        index++;
        if (index >= args.length) {
            throw new OptionError.BAD_VALUE (missing_value_error);
        }

        return normalize_arg (args[index]);
    }

    public static void print_help () {
        print ("sensindicator 0.3.14\n");
        print (_("Usage:\n"));
        print ("  sensindicator --list-sensors [--kind temp|fan|volt] [--verbose]\n");
        print ("  sensindicator --manage-instances\n");
        print ("  sensindicator [--instance NAME] [--sensor ID] [--config PATH]\n");
    }

    private static string normalize_arg (string raw) {
        string out_arg = raw.strip ();
        out_arg = out_arg.replace ("–", "-");
        out_arg = out_arg.replace ("—", "-");
        out_arg = out_arg.replace ("−", "-");
        out_arg = out_arg.replace ("‑", "-");
        return out_arg;
    }
}
