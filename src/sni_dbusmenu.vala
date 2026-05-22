public delegate void SniMenuItemActivated (string action_id);

public class SniDbusmenu : Object {
    private const string INTERFACE_NAME = "com.canonical.dbusmenu";
    private const string INTROSPECTION_XML = """
<node>
  <interface name='com.canonical.dbusmenu'>
    <method name='GetLayout'>
      <arg name='parentId' type='i' direction='in'/>
      <arg name='recursionDepth' type='i' direction='in'/>
      <arg name='propertyNames' type='as' direction='in'/>
      <arg name='revision' type='u' direction='out'/>
      <arg name='layout' type='(ia{sv}av)' direction='out'/>
    </method>
    <method name='GetGroupProperties'>
      <arg name='ids' type='ai' direction='in'/>
      <arg name='propertyNames' type='as' direction='in'/>
      <arg name='properties' type='a(ia{sv})' direction='out'/>
    </method>
    <method name='GetProperty'>
      <arg name='id' type='i' direction='in'/>
      <arg name='name' type='s' direction='in'/>
      <arg name='value' type='v' direction='out'/>
    </method>
    <method name='Event'>
      <arg name='id' type='i' direction='in'/>
      <arg name='eventId' type='s' direction='in'/>
      <arg name='data' type='v' direction='in'/>
      <arg name='timestamp' type='u' direction='in'/>
    </method>
    <method name='EventGroup'>
      <arg name='events' type='a(isvu)' direction='in'/>
      <arg name='errors' type='ai' direction='out'/>
    </method>
    <method name='AboutToShow'>
      <arg name='id' type='i' direction='in'/>
      <arg name='needsUpdate' type='b' direction='out'/>
    </method>
    <method name='AboutToShowGroup'>
      <arg name='ids' type='ai' direction='in'/>
      <arg name='updatesNeeded' type='ai' direction='out'/>
      <arg name='idErrors' type='ai' direction='out'/>
    </method>
    <signal name='ItemsPropertiesUpdated'>
      <arg name='updatedProps' type='a(ia{sv})'/>
      <arg name='removedProps' type='a(ias)'/>
    </signal>
    <signal name='LayoutUpdated'>
      <arg name='revision' type='u'/>
      <arg name='parent' type='i'/>
    </signal>
    <property name='Version' type='u' access='read'/>
    <property name='TextDirection' type='s' access='read'/>
    <property name='Status' type='s' access='read'/>
    <property name='IconThemePath' type='as' access='read'/>
  </interface>
</node>
""";

    public struct MenuItem {
        public int id;
        public string action_id;
        public string label;
        public bool enabled;
        public bool visible;
        public string icon_name;
        public bool separator;
    }

    private string object_path;
    private unowned SniMenuItemActivated callback;
    private GLib.GenericArray<MenuItem?> items = new GLib.GenericArray<MenuItem?> ();
    private int next_id = 1;
    private int next_info_index = 0;
    private uint revision = 1;
    private GLib.DBusConnection? connection = null;
    private GLib.DBusNodeInfo? node_info = null;
    private uint registration_id = 0;

    private static GLib.GenericArray<unowned SniDbusmenu> instances = new GLib.GenericArray<unowned SniDbusmenu> ();

    public SniDbusmenu (string object_path, SniMenuItemActivated callback) {
        this.object_path = object_path;
        this.callback = callback;
    }

    public void register (GLib.DBusConnection connection) {
        unregister ();
        this.connection = connection;

        if (node_info == null) {
            try {
                node_info = new GLib.DBusNodeInfo.for_xml (INTROSPECTION_XML);
            } catch (GLib.Error e) {
                warning ("dbusmenu introspection: %s", e.message);
                return;
            }
        }

        var iface = node_info.lookup_interface (INTERFACE_NAME);
        try {
            registration_id = SniDbusRegister.register_object (
                connection, object_path, iface,
                on_method_call_static, on_get_property_static,
                (void*) this
            );
            instances.add (this);
        } catch (GLib.Error e) {
            warning ("dbusmenu register at %s: %s", object_path, e.message);
            this.connection = null;
            registration_id = 0;
        }
    }

    public void unregister () {
        if (registration_id != 0 && connection != null) {
            connection.unregister_object (registration_id);
        }
        registration_id = 0;
        for (int i = 0; i < instances.length; i++) {
            if (instances[i] == this) {
                instances.remove_index (i);
                break;
            }
        }
        connection = null;
    }

    public void begin_update () {
        items = new GLib.GenericArray<MenuItem?> ();
        next_id = 1;
        next_info_index = 0;
    }

    public void add_info_item (string label) {
        MenuItem item = MenuItem ();
        item.id = next_id++;
        if (next_info_index == 0) {
            item.action_id = "sensor-info";
        } else if (next_info_index == 1) {
            item.action_id = "value-info";
        } else {
            item.action_id = "info-%d".printf (next_info_index + 1);
        }
        next_info_index++;
        item.label = label;
        item.enabled = false;
        item.visible = true;
        item.icon_name = "";
        item.separator = false;
        items.add (item);
    }

    public void add_separator () {
        MenuItem item = MenuItem ();
        item.id = next_id++;
        item.action_id = "separator-%d".printf (item.id);
        item.label = "";
        item.enabled = false;
        item.visible = true;
        item.icon_name = "";
        item.separator = true;
        items.add (item);
    }

    public void add_action_item (string action_id, string label, string icon_name) {
        MenuItem item = MenuItem ();
        item.id = next_id++;
        item.action_id = action_id;
        item.label = label;
        item.enabled = true;
        item.visible = true;
        item.icon_name = icon_name;
        item.separator = false;
        items.add (item);
    }

    public void end_update () {
        revision++;
        emit_layout_updated ();
    }

    public void update_item_label (string action_id, string new_label) {
        for (int i = 0; i < items.length; i++) {
            MenuItem? it = items[i];
            if (it != null && it.action_id == action_id) {
                if (it.label == new_label) {
                    return;
                }
                it.label = new_label;
                items[i] = it;
                emit_item_property_updated (it.id, new_label);
                return;
            }
        }
    }

    /* ── Static callbacks for C vtable ── */

    private static void on_method_call_static (
        GLib.DBusConnection connection, string sender,
        string object_path, string interface_name,
        string method_name, GLib.Variant parameters,
        GLib.DBusMethodInvocation invocation, void* user_data
    ) {
        SniDbusmenu self = (SniDbusmenu) user_data;
        self.handle_method (method_name, parameters, invocation);
    }

    private static GLib.Variant? on_get_property_static (
        GLib.DBusConnection connection, string sender,
        string object_path, string interface_name,
        string property_name, out GLib.Error error, void* user_data
    ) {
        error = null;
        switch (property_name) {
        case "Version":
            return new GLib.Variant.uint32 (4);
        case "TextDirection":
            return new GLib.Variant.string ("ltr");
        case "Status":
            return new GLib.Variant.string ("normal");
        case "IconThemePath":
            return new GLib.Variant.parsed ("@as []");
        default:
            return null;
        }
    }

    /* ── Method dispatch ── */

    private void handle_method (string method_name, GLib.Variant parameters, GLib.DBusMethodInvocation invocation) {
        switch (method_name) {
        case "GetLayout":
            handle_get_layout (parameters, invocation);
            break;
        case "GetGroupProperties":
            handle_get_group_properties (parameters, invocation);
            break;
        case "GetProperty":
            handle_get_property_method (parameters, invocation);
            break;
        case "Event":
            handle_event_method (parameters, invocation);
            break;
        case "EventGroup":
            handle_event_group (parameters, invocation);
            break;
        case "AboutToShow":
            invocation.return_value (new GLib.Variant ("(b)", false));
            break;
        case "AboutToShowGroup":
            invocation.return_value (new GLib.Variant ("(@ai@ai)",
                new GLib.Variant.parsed ("@ai []"),
                new GLib.Variant.parsed ("@ai []")));
            break;
        default:
            invocation.return_dbus_error (
                "org.freedesktop.DBus.Error.UnknownMethod",
                "Unknown method " + method_name);
            break;
        }
    }

    private void handle_get_layout (GLib.Variant parameters, GLib.DBusMethodInvocation invocation) {
        int parent_id;
        int recursion_depth;
        parameters.get_child (0, "i", out parent_id);
        parameters.get_child (1, "i", out recursion_depth);

        GLib.Variant layout;
        if (parent_id != 0) {
            MenuItem? item = find_item_by_id (parent_id);
            if (item == null) {
                invocation.return_dbus_error (
                    "org.freedesktop.DBus.Error.InvalidArgs",
                    "Unknown parent id %d".printf (parent_id));
                return;
            }
            layout = build_node_variant (item, recursion_depth);
        } else {
            MenuItem root = make_root_item ();
            layout = build_node_variant (root, recursion_depth);
        }
        invocation.return_value (new GLib.Variant ("(u@(ia{sv}av))", revision, layout));
    }

    private void handle_get_group_properties (GLib.Variant parameters, GLib.DBusMethodInvocation invocation) {
        GLib.Variant ids_variant = parameters.get_child_value (0);
        var builder = new GLib.VariantBuilder (new GLib.VariantType ("a(ia{sv})"));

        if (ids_variant.n_children () == 0) {
            for (int i = 0; i < items.length; i++) {
                MenuItem? item = items[i];
                if (item != null) {
                    builder.add ("(i@a{sv})", item.id, build_properties_variant (item));
                }
            }
        } else {
            for (size_t i = 0; i < ids_variant.n_children (); i++) {
                int id = (int) ids_variant.get_child_value (i).get_int32 ();
                MenuItem? item = find_item_by_id (id);
                if (item != null) {
                    builder.add ("(i@a{sv})", item.id, build_properties_variant (item));
                }
            }
        }
        invocation.return_value (new GLib.Variant ("(@a(ia{sv}))", builder.end ()));
    }

    private void handle_get_property_method (GLib.Variant parameters, GLib.DBusMethodInvocation invocation) {
        int id;
        string name;
        parameters.get_child (0, "i", out id);
        parameters.get_child (1, "s", out name);

        MenuItem? item = find_item_by_id (id);
        if (item == null) {
            invocation.return_dbus_error (
                "org.freedesktop.DBus.Error.InvalidArgs",
                "Unknown menu item id %d".printf (id));
            return;
        }
        GLib.Variant? val = get_single_property (item, name);
        if (val == null) {
            invocation.return_dbus_error (
                "org.freedesktop.DBus.Error.InvalidArgs",
                "Unknown property " + name);
            return;
        }
        invocation.return_value (new GLib.Variant ("(v)", val));
    }

    private void handle_event_method (GLib.Variant parameters, GLib.DBusMethodInvocation invocation) {
        int id;
        string event_id;
        parameters.get_child (0, "i", out id);
        parameters.get_child (1, "s", out event_id);
        dispatch_event (id, event_id);
        invocation.return_value (null);
    }

    private void handle_event_group (GLib.Variant parameters, GLib.DBusMethodInvocation invocation) {
        GLib.Variant events_variant = parameters.get_child_value (0);
        for (size_t i = 0; i < events_variant.n_children (); i++) {
            GLib.Variant ev = events_variant.get_child_value (i);
            int id = (int) ev.get_child_value (0).get_int32 ();
            string event_id = ev.get_child_value (1).get_string ();
            dispatch_event (id, event_id);
        }
        invocation.return_value (new GLib.Variant ("(@ai)", new GLib.Variant.parsed ("@ai []")));
    }

    /* ── Internals ── */

    private void dispatch_event (int id, string event_id) {
        if (event_id != "clicked") return;
        MenuItem? item = find_item_by_id (id);
        if (item == null || !item.enabled || item.separator) return;
        callback (item.action_id);
    }

    private MenuItem? find_item_by_id (int id) {
        for (int i = 0; i < items.length; i++) {
            MenuItem? it = items[i];
            if (it != null && it.id == id) return it;
        }
        return null;
    }

    private MenuItem make_root_item () {
        MenuItem root = MenuItem ();
        root.id = 0;
        root.action_id = "root";
        root.label = "";
        root.enabled = false;
        root.visible = true;
        root.icon_name = "";
        root.separator = false;
        return root;
    }

    private GLib.Variant? get_single_property (MenuItem item, string name) {
        switch (name) {
        case "type":
            return new GLib.Variant.string (item.separator ? "separator" : "");
        case "label":
            return new GLib.Variant.string (item.label);
        case "enabled":
            return new GLib.Variant.boolean (item.enabled);
        case "visible":
            return new GLib.Variant.boolean (item.visible);
        case "icon-name":
            return new GLib.Variant.string (item.icon_name);
        case "children-display":
            return new GLib.Variant.string (item.id == 0 ? "submenu" : "");
        default:
            return null;
        }
    }

    private GLib.Variant build_properties_variant (MenuItem item) {
        var b = new GLib.VariantBuilder (new GLib.VariantType ("a{sv}"));
        if (item.separator) {
            b.add ("{sv}", "type", new GLib.Variant.string ("separator"));
        } else {
            b.add ("{sv}", "label", new GLib.Variant.string (item.label));
            b.add ("{sv}", "enabled", new GLib.Variant.boolean (item.enabled));
            b.add ("{sv}", "visible", new GLib.Variant.boolean (item.visible));
            if (item.icon_name != "") {
                b.add ("{sv}", "icon-name", new GLib.Variant.string (item.icon_name));
            }
            if (item.id == 0) {
                b.add ("{sv}", "children-display", new GLib.Variant.string ("submenu"));
            }
        }
        return b.end ();
    }

    private GLib.Variant build_node_variant (MenuItem item, int recursion_depth) {
        var children = new GLib.VariantBuilder (new GLib.VariantType ("av"));
        if (item.id == 0 && recursion_depth != 0) {
            for (int i = 0; i < items.length; i++) {
                MenuItem? child = items[i];
                if (child != null) {
                    int d = recursion_depth > 0 ? recursion_depth - 1 : recursion_depth;
                    children.add ("v", build_node_variant (child, d));
                }
            }
        }
        var props = build_properties_variant (item);
        return new GLib.Variant ("(i@a{sv}av)", item.id, props, children);
    }

    /* ── Signals ── */

    private void emit_layout_updated () {
        if (connection == null || registration_id == 0) return;
        try {
            connection.emit_signal (null, object_path, INTERFACE_NAME,
                "LayoutUpdated", new GLib.Variant ("(ui)", revision, 0));
        } catch (GLib.Error e) {
            warning ("emit LayoutUpdated: %s", e.message);
        }
    }

    private void emit_item_property_updated (int id, string label) {
        if (connection == null || registration_id == 0) return;
        var ub = new GLib.VariantBuilder (new GLib.VariantType ("a(ia{sv})"));
        var pb = new GLib.VariantBuilder (new GLib.VariantType ("a{sv}"));
        pb.add ("{sv}", "label", new GLib.Variant.string (label));
        ub.add ("(i@a{sv})", id, pb.end ());
        var rb = new GLib.VariantBuilder (new GLib.VariantType ("a(ias)"));
        try {
            connection.emit_signal (null, object_path, INTERFACE_NAME,
                "ItemsPropertiesUpdated",
                new GLib.Variant ("(@a(ia{sv})@a(ias))", ub.end (), rb.end ()));
        } catch (GLib.Error e) {
            warning ("emit ItemsPropertiesUpdated: %s", e.message);
        }
    }
}
