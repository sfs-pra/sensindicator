#include "sni-dbus-register.h"

typedef struct {
    SniMethodCallFunc method_call_func;
    SniGetPropertyFunc get_property_func;
    gpointer user_data;
} SniVtableData;

static void on_method_call(
    GDBusConnection *connection,
    const gchar *sender,
    const gchar *object_path,
    const gchar *interface_name,
    const gchar *method_name,
    GVariant *parameters,
    GDBusMethodInvocation *invocation,
    gpointer user_data
) {
    SniVtableData *data = (SniVtableData *)user_data;
    if (data->method_call_func) {
        data->method_call_func(connection, sender, object_path,
            interface_name, method_name, parameters, invocation,
            data->user_data);
    } else {
        g_dbus_method_invocation_return_value(invocation, NULL);
    }
}

static GVariant* on_get_property(
    GDBusConnection *connection,
    const gchar *sender,
    const gchar *object_path,
    const gchar *interface_name,
    const gchar *property_name,
    GError **error,
    gpointer user_data
) {
    SniVtableData *data = (SniVtableData *)user_data;
    if (data->get_property_func) {
        return data->get_property_func(connection, sender, object_path,
            interface_name, property_name, error, data->user_data);
    }
    return NULL;
}

static void on_data_free(gpointer user_data) {
    g_free(user_data);
}

guint sni_dbus_register_object(
    GDBusConnection *connection,
    const gchar *object_path,
    GDBusInterfaceInfo *interface_info,
    SniMethodCallFunc method_call_func,
    SniGetPropertyFunc get_property_func,
    gpointer user_data,
    GError **error
) {
    SniVtableData *data = g_new0(SniVtableData, 1);
    data->method_call_func = method_call_func;
    data->get_property_func = get_property_func;
    data->user_data = user_data;

    static const GDBusInterfaceVTable vtable = {
        on_method_call,
        on_get_property,
        NULL,
        { NULL, NULL, NULL, NULL, NULL, NULL, NULL, NULL }
    };

    return g_dbus_connection_register_object(
        connection, object_path, interface_info,
        &vtable, data, on_data_free, error
    );
}
