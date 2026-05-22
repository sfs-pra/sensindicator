public delegate void ReloadConfigHandler ();
public delegate void QuitRequestedHandler ();

public class InstanceIpcNaming : Object {
    public static string interface_name () {
        return "io.sensindicator.Instance1";
    }

    public static string object_path () {
        return "/io/sensindicator/Instance";
    }

    public static string bus_name_for (string instance_id) {
        return "io.sensindicator.Instance.%s".printf (sanitize_instance_id (instance_id));
    }

    private static string sanitize_instance_id (string input) {
        StringBuilder sb = new StringBuilder ();
        for (int i = 0; i < input.length; i++) {
            char c = input[i];
            bool ok = (c >= 'a' && c <= 'z')
                || (c >= 'A' && c <= 'Z')
                || (c >= '0' && c <= '9')
                || c == '_';

            if (ok) {
                sb.append_c (c);
            } else {
                sb.append_c ('_');
            }
        }

        string out_id = sb.str;
        if (out_id == "") {
            out_id = "i_default";
        }

        char first = out_id[0];
        if (!((first >= 'a' && first <= 'z') || (first >= 'A' && first <= 'Z'))) {
            out_id = "i_%s".printf (out_id);
        }

        return out_id;
    }
}

[DBus (name = "io.sensindicator.Instance1")]
public interface InstanceIpcControl : Object {
    public abstract void reload_config () throws Error;
    public abstract void quit () throws Error;
}

public class InstanceIpcEndpoint : Object, InstanceIpcControl {
    private ReloadConfigHandler reload_handler;
    private QuitRequestedHandler quit_handler;

    public InstanceIpcEndpoint (owned ReloadConfigHandler reload_handler, owned QuitRequestedHandler quit_handler) {
        this.reload_handler = (owned) reload_handler;
        this.quit_handler = (owned) quit_handler;
    }

    public void reload_config () throws Error {
        reload_handler ();
    }

    public void quit () throws Error {
        quit_handler ();
    }
}

public class InstanceIpcServer : Object {
    private string instance_id;
    private ReloadConfigHandler reload_handler;
    private QuitRequestedHandler quit_handler;
    private uint owner_id = 0;
    private uint registration_id = 0;
    private DBusConnection? connection;

    public InstanceIpcServer (string instance_id, owned ReloadConfigHandler reload_handler, owned QuitRequestedHandler quit_handler) {
        this.instance_id = instance_id;
        this.reload_handler = (owned) reload_handler;
        this.quit_handler = (owned) quit_handler;
    }

    public void start () {
        if (owner_id != 0) {
            return;
        }

        string bus_name = InstanceIpcNaming.bus_name_for (instance_id);
        owner_id = Bus.own_name (
            BusType.SESSION,
            bus_name,
            BusNameOwnerFlags.NONE,
            (conn, name) => {
                connection = conn;
                try {
                    var endpoint = new InstanceIpcEndpoint (
                        () => { reload_handler (); },
                        () => { quit_handler (); }
                    );
                    registration_id = conn.register_object<InstanceIpcControl> (InstanceIpcNaming.object_path (), endpoint);
                } catch (Error e) {
                    warning ("Unable to register IPC object for %s: %s", instance_id, e.message);
                }
            },
            null,
            (conn, name) => {
                if (registration_id != 0 && connection != null) {
                    connection.unregister_object (registration_id);
                    registration_id = 0;
                }
                connection = null;
            }
        );
    }

    public void stop () {
        if (registration_id != 0 && connection != null) {
            connection.unregister_object (registration_id);
            registration_id = 0;
        }

        if (owner_id != 0) {
            Bus.unown_name (owner_id);
            owner_id = 0;
        }
    }
}

public class InstanceIpcClient : Object {
    public static bool is_running (string instance_id) {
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

    public static bool reload_instance (string instance_id) {
        string bus_name = InstanceIpcNaming.bus_name_for (instance_id);
        try {
            var proxy = Bus.get_proxy_sync<InstanceIpcControl> (
                BusType.SESSION,
                bus_name,
                InstanceIpcNaming.object_path ()
            );
            proxy.reload_config ();
            return true;
        } catch (Error e) {
            return false;
        }
    }

    public static bool quit_instance (string instance_id) {
        string bus_name = InstanceIpcNaming.bus_name_for (instance_id);
        try {
            var proxy = Bus.get_proxy_sync<InstanceIpcControl> (
                BusType.SESSION,
                bus_name,
                InstanceIpcNaming.object_path ()
            );
            proxy.quit ();
            return true;
        } catch (Error e) {
            return false;
        }
    }
}
