public class SniItem : Object {
    private const string OBJECT_PATH = "/StatusNotifierItem";
    private const string SNI_IFACE = "org.kde.StatusNotifierItem";
    private const string WATCHER_BUS = "org.kde.StatusNotifierWatcher";
    private const string WATCHER_PATH = "/StatusNotifierWatcher";
    private const string WATCHER_IFACE = "org.kde.StatusNotifierWatcher";

    private const string INTROSPECTION_XML = """
<node>
  <interface name='org.kde.StatusNotifierItem'>
    <property name='Category' type='s' access='read'/>
    <property name='Id' type='s' access='read'/>
    <property name='Title' type='s' access='read'/>
    <property name='Status' type='s' access='read'/>
    <property name='WindowId' type='i' access='read'/>
    <property name='IconThemePath' type='s' access='read'/>
    <property name='Menu' type='o' access='read'/>
    <property name='ItemIsMenu' type='b' access='read'/>
    <property name='IconName' type='s' access='read'/>
    <property name='IconPixmap' type='a(iiay)' access='read'/>
    <property name='OverlayIconName' type='s' access='read'/>
    <property name='OverlayIconPixmap' type='a(iiay)' access='read'/>
    <property name='AttentionIconName' type='s' access='read'/>
    <property name='AttentionIconPixmap' type='a(iiay)' access='read'/>
    <property name='AttentionMovieName' type='s' access='read'/>
    <property name='ToolTip' type='(sa(iiay)ss)' access='read'/>
    <method name='ContextMenu'>
      <arg name='x' type='i' direction='in'/>
      <arg name='y' type='i' direction='in'/>
    </method>
    <method name='Activate'>
      <arg name='x' type='i' direction='in'/>
      <arg name='y' type='i' direction='in'/>
    </method>
    <method name='SecondaryActivate'>
      <arg name='x' type='i' direction='in'/>
      <arg name='y' type='i' direction='in'/>
    </method>
    <method name='Scroll'>
      <arg name='delta' type='i' direction='in'/>
      <arg name='orientation' type='s' direction='in'/>
    </method>
    <method name='ProvideXdgActivationToken'>
      <arg name='token' type='s' direction='in'/>
    </method>
    <signal name='NewTitle'/>
    <signal name='NewIcon'/>
    <signal name='NewAttentionIcon'/>
    <signal name='NewOverlayIcon'/>
    <signal name='NewToolTip'/>
    <signal name='NewStatus'>
      <arg type='s' name='status'/>
    </signal>
    <signal name='NewMenu'/>
  </interface>
</node>
""";

    private string item_id;
    private string menu_path;
    private string current_title = "";
    private string current_status = "Active";

    private uint8[] pixmap_data = new uint8[0];
    private int pixmap_w = 0;
    private int pixmap_h = 0;
    private bool has_pixmap = false;

    private string tt_title = "";
    private string tt_body = "";

    private GLib.DBusConnection? conn = null;
    private GLib.DBusNodeInfo? node_info = null;
    private uint reg_id = 0;
    private uint watcher_watch_id = 0;
    private bool watcher_ok = false;

    /* prevent GC of this instance while registered on the bus */
    private static GLib.GenericArray<unowned SniItem> instances = new GLib.GenericArray<unowned SniItem> ();

    public SniItem (string id, string menu_object_path) {
        this.item_id = id;
        this.menu_path = menu_object_path;
    }

    public void register (GLib.DBusConnection connection) {
        if (this.conn != null && this.conn != connection) {
            unregister ();
        }
        this.conn = connection;

        if (node_info == null) {
            try {
                node_info = new GLib.DBusNodeInfo.for_xml (INTROSPECTION_XML);
            } catch (GLib.Error e) {
                warning ("SNI introspection: %s", e.message);
                return;
            }
        }

        if (reg_id == 0) {
            var iface = node_info.lookup_interface (SNI_IFACE);
            try {
                reg_id = SniDbusRegister.register_object (
                    connection, OBJECT_PATH, iface,
                    on_method_call_static, on_get_property_static,
                    (void*) this
                );
                instances.add (this);
            } catch (GLib.Error e) {
                warning ("SNI register: %s", e.message);
                return;
            }
        }

        if (watcher_watch_id == 0) {
            watcher_watch_id = GLib.Bus.watch_name_on_connection (
                connection, WATCHER_BUS, GLib.BusNameWatcherFlags.NONE,
                on_watcher_up, on_watcher_down
            );
        }

        try_register_with_watcher ();
    }

    public void set_title (string title) {
        current_title = title;
        emit_signal ("NewTitle", null);
    }

    public void set_status (string s) {
        current_status = s;
        emit_signal ("NewStatus", new GLib.Variant ("(s)", s));
    }

    public void set_icon_pixmap (int w, int h, uint8[] argb) {
        pixmap_w = w;
        pixmap_h = h;
        has_pixmap = true;
        pixmap_data = new uint8[argb.length];
        GLib.Memory.copy (pixmap_data, argb, argb.length);
        emit_signal ("NewIcon", null);
    }

    public void set_tooltip (string title, string body) {
        tt_title = title;
        tt_body = body;
        emit_signal ("NewToolTip", null);
    }

    public void unregister () {
        if (watcher_watch_id != 0) {
            GLib.Bus.unwatch_name (watcher_watch_id);
            watcher_watch_id = 0;
        }
        if (reg_id != 0 && conn != null) {
            conn.unregister_object (reg_id);
            reg_id = 0;
        }
        for (int i = 0; i < instances.length; i++) {
            if (instances[i] == this) {
                instances.remove_index (i);
                break;
            }
        }
        watcher_ok = false;
        conn = null;
    }

    /* ── Static callbacks (C vtable requires static/no-target) ── */

    private static void on_method_call_static (
        GLib.DBusConnection connection, string sender,
        string object_path, string interface_name,
        string method_name, GLib.Variant parameters,
        GLib.DBusMethodInvocation invocation, void* user_data
    ) {
        /* all methods are no-ops */
        invocation.return_value (null);
    }

    private static GLib.Variant? on_get_property_static (
        GLib.DBusConnection connection, string sender,
        string object_path, string interface_name,
        string property_name, out GLib.Error error, void* user_data
    ) {
        error = null;
        SniItem self = (SniItem) user_data;
        return self.get_prop (property_name);
    }

    /* ── Property values ── */

    private GLib.Variant? get_prop (string name) {
        switch (name) {
        case "Category":            return new GLib.Variant.string ("ApplicationStatus");
        case "Id":                  return new GLib.Variant.string (item_id);
        case "Title":               return new GLib.Variant.string (current_title);
        case "Status":              return new GLib.Variant.string (current_status);
        case "WindowId":            return new GLib.Variant.int32 (0);
        case "IconThemePath":       return new GLib.Variant.string ("");
        case "Menu":                return new GLib.Variant.object_path (menu_path);
        case "ItemIsMenu":          return new GLib.Variant.boolean (true);
        case "IconName":            return new GLib.Variant.string ("");
        case "IconPixmap":          return mk_pixmap ();
        case "OverlayIconName":     return new GLib.Variant.string ("");
        case "OverlayIconPixmap":   return mk_empty_pixmap ();
        case "AttentionIconName":   return new GLib.Variant.string ("");
        case "AttentionIconPixmap": return mk_empty_pixmap ();
        case "AttentionMovieName":  return new GLib.Variant.string ("");
        case "ToolTip":             return mk_tooltip ();
        default:                    return null;
        }
    }

    /* ── Variant builders ── */

    private GLib.Variant mk_pixmap () {
        if (!has_pixmap) return mk_empty_pixmap ();
        GLib.Variant[] bv = new GLib.Variant[pixmap_data.length];
        for (int i = 0; i < pixmap_data.length; i++) {
            bv[i] = new GLib.Variant.byte (pixmap_data[i]);
        }
        var bytes = new GLib.Variant.array (new GLib.VariantType ("y"), bv);
        var entry = new GLib.Variant ("(ii@ay)", pixmap_w, pixmap_h, bytes);
        return new GLib.Variant.array (new GLib.VariantType ("(iiay)"), { entry });
    }

    private GLib.Variant mk_empty_pixmap () {
        return new GLib.Variant.parsed ("@a(iiay) []");
    }

    private GLib.Variant mk_tooltip () {
        return new GLib.Variant ("(s@a(iiay)ss)", "", mk_empty_pixmap (), tt_title, tt_body);
    }

    /* ── Signals ── */

    private void emit_signal (string name, GLib.Variant? body) {
        if (conn == null) return;
        try {
            conn.emit_signal (null, OBJECT_PATH, SNI_IFACE, name, body);
        } catch (GLib.Error e) {
            warning ("emit %s: %s", name, e.message);
        }
    }

    /* ── Watcher ── */

    private void on_watcher_up (GLib.DBusConnection c, string name, string owner) {
        watcher_ok = false;
        try_register_with_watcher ();
    }

    private void on_watcher_down (GLib.DBusConnection c, string name) {
        watcher_ok = false;
    }

    private void try_register_with_watcher () {
        if (conn == null || watcher_ok) return;
        var conn_local = conn;
        string? uname = conn_local.get_unique_name ();
        if (uname == null || uname == "") return;
        conn_local.call.begin (
            WATCHER_BUS, WATCHER_PATH, WATCHER_IFACE,
            "RegisterStatusNotifierItem",
            new GLib.Variant ("(s)", uname),
            null, GLib.DBusCallFlags.NONE, -1, null,
            (o, r) => {
                if (conn != conn_local) {
                    return;
                }
                try { conn_local.call.end (r); watcher_ok = true; }
                catch (GLib.Error e) { watcher_ok = false; }
            }
        );
    }
}
