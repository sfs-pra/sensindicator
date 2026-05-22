#ifndef SNI_DBUS_REGISTER_H
#define SNI_DBUS_REGISTER_H

#include <gio/gio.h>

typedef void (*SniMethodCallFunc)(
    GDBusConnection *connection,
    const gchar *sender,
    const gchar *object_path,
    const gchar *interface_name,
    const gchar *method_name,
    GVariant *parameters,
    GDBusMethodInvocation *invocation,
    gpointer user_data
);

typedef GVariant* (*SniGetPropertyFunc)(
    GDBusConnection *connection,
    const gchar *sender,
    const gchar *object_path,
    const gchar *interface_name,
    const gchar *property_name,
    GError **error,
    gpointer user_data
);

guint sni_dbus_register_object(
    GDBusConnection *connection,
    const gchar *object_path,
    GDBusInterfaceInfo *interface_info,
    SniMethodCallFunc method_call_func,
    SniGetPropertyFunc get_property_func,
    gpointer user_data,
    GError **error
);

#endif
