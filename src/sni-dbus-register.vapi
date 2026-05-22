[CCode (cheader_filename = "sni-dbus-register.h")]
namespace SniDbusRegister {
    [CCode (cname = "SniMethodCallFunc", has_target = false)]
    public delegate void MethodCallFunc (
        GLib.DBusConnection connection,
        string sender,
        string object_path,
        string interface_name,
        string method_name,
        GLib.Variant parameters,
        GLib.DBusMethodInvocation invocation,
        void* user_data
    );

    [CCode (cname = "SniGetPropertyFunc", has_target = false)]
    public delegate GLib.Variant? GetPropertyFunc (
        GLib.DBusConnection connection,
        string sender,
        string object_path,
        string interface_name,
        string property_name,
        out GLib.Error error,
        void* user_data
    );

    [CCode (cname = "sni_dbus_register_object")]
    public uint register_object (
        GLib.DBusConnection connection,
        string object_path,
        GLib.DBusInterfaceInfo interface_info,
        MethodCallFunc? method_call_func,
        GetPropertyFunc? get_property_func,
        void* user_data
    ) throws GLib.Error;
}
