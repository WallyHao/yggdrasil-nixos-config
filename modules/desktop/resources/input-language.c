/* Adapted from Sylphy's event-driven Fcitx observer at
 * 9cba023d90c4485b33a91e2d12724b6920580580. */
#define _GNU_SOURCE
#include <gio/gio.h>
#include <glib-unix.h>
#include <jansson.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/prctl.h>
#include <unistd.h>

/* Yggdrasil owns the session's StatusNotifierWatcher so the shell can run
 * without a desktop tray host. The registry below is the tray content that
 * `tray-tui` and any other StatusNotifierHost consumes, so it must answer
 * RegisteredStatusNotifierItems and broadcast every add/remove. */
typedef struct {
    char *bus;
    char *path;
} ItemEntry;

static GDBusConnection *bus;
static GPtrArray *items;
static char *item_bus, *item_path, *last;
static guint item_signal;
static const char *watcher = "org.kde.StatusNotifierWatcher";
static const char *item_interface = "org.kde.StatusNotifierItem";
static void emit(const char *language)
{
    if (!g_strcmp0(last, language)) return;
    g_free(last); last = g_strdup(language);
    const char *style = !strcmp(language, "中") ? "chinese" : !strcmp(language, "EN") ? "english" : "unavailable";
    json_t *record = json_pack("{s:s,s:s,s:s}", "text", !strcmp(style, "unavailable") ? "?" : language,
        "class", style, "tooltip", !strcmp(style, "chinese") ? "Chinese input" : !strcmp(style, "english") ? "English input" : "Input language unavailable");
    json_dumpf(record, stdout, JSON_COMPACT); putchar('\n'); fflush(stdout); json_decref(record);
}
static GVariant *call(const char *name, const char *path, const char *interface, const char *method, GVariant *arguments)
{
    return g_dbus_connection_call_sync(bus, name, path, interface, method, arguments, NULL,
        G_DBUS_CALL_FLAGS_NO_AUTO_START, 1000, NULL, NULL);
}
static char *property(const char *name, const char *path, const char *key)
{
    GVariant *reply = call(name, path, "org.freedesktop.DBus.Properties", "Get",
        g_variant_new("(ss)", item_interface, key));
    if (!reply) return g_strdup("");
    GVariant *value;
    g_variant_get(reply, "(v)", &value);
    char *text = g_strdup(g_variant_is_of_type(value, G_VARIANT_TYPE_STRING) ? g_variant_get_string(value, NULL) : "");
    g_variant_unref(value); g_variant_unref(reply);
    return text;
}
static void entry_free(ItemEntry *entry)
{
    if (!entry) return;
    g_free(entry->bus); g_free(entry->path); g_free(entry);
}
/* Registry strings are "bus/objectpath"; a bare bus name means the item lives
 * at /StatusNotifierItem, which is what fcitx and most toolkits send. */
static ItemEntry *entry_new(const char *argument, const char *sender)
{
    ItemEntry *entry = g_new0(ItemEntry, 1);
    if (argument[0] == '/') {
        entry->bus = g_strdup(sender); entry->path = g_strdup(argument);
    } else {
        entry->bus = g_strdup(argument); entry->path = g_strdup("/StatusNotifierItem");
    }
    return entry;
}
/* Registry strings arrive as "bus/objectpath"; used for property enumeration
 * and for StatusNotifierItemRegistered signals so both paths deduplicate. */
static ItemEntry *entry_from_name(const char *name)
{
    ItemEntry *entry = g_new0(ItemEntry, 1);
    const char *slash = strchr(name, '/');
    entry->bus = slash ? g_strndup(name, slash - name) : g_strdup(name);
    entry->path = g_strdup(slash ? slash : "/StatusNotifierItem");
    return entry;
}
static char *entry_name(const ItemEntry *entry) { return g_strconcat(entry->bus, entry->path, NULL); }
static void emit_item_signal(const char *signal, const char *entry)
{
    g_dbus_connection_emit_signal(bus, NULL, "/StatusNotifierWatcher", watcher, signal,
        g_variant_new("(s)", entry), NULL);
}
static void refresh(void)
{
    if (item_bus) {
        g_autofree char *icon = property(item_bus, item_path, "IconName");
        if (strstr(icon, "rime_latin") || strstr(icon, "input-keyboard")) { emit("EN"); return; }
        if (!strcmp(icon, "fcitx-rime") || !strcmp(icon, "fcitx_rime")) { emit("中"); return; }
    }
    GVariant *reply = call("org.fcitx.Fcitx5", "/controller", "org.fcitx.Fcitx.Controller1", "CurrentInputMethod", NULL);
    if (!reply) { emit("unavailable"); return; }
    const char *method; g_variant_get(reply, "(&s)", &method);
    emit(!strcmp(method, "keyboard-us") ? "EN" : "unavailable");
    g_variant_unref(reply);
}
static void changed(GDBusConnection *connection, const gchar *sender, const gchar *path,
        const gchar *interface, const gchar *signal, GVariant *arguments, gpointer data)
{
    (void)connection; (void)sender; (void)path; (void)interface; (void)signal; (void)arguments; (void)data;
    refresh();
}
static void track(const ItemEntry *entry)
{
    g_autofree char *id = property(entry->bus, entry->path, "Id");
    if (strcmp(id, "Fcitx")) return;
    if (item_signal) g_dbus_connection_signal_unsubscribe(bus, item_signal);
    g_free(item_bus); item_bus = g_strdup(entry->bus);
    g_free(item_path); item_path = g_strdup(entry->path);
    item_signal = g_dbus_connection_signal_subscribe(bus, entry->bus, item_interface, "NewIcon",
        entry->path, NULL, G_DBUS_SIGNAL_FLAGS_NONE, changed, NULL, NULL);
    refresh();
}
static gboolean register_item(gpointer data)
{
    ItemEntry *entry = data;
    for (guint i = 0; i < items->len; i++) {
        ItemEntry *known = items->pdata[i];
        if (!strcmp(known->bus, entry->bus) && !strcmp(known->path, entry->path)) {
            entry_free(entry); return G_SOURCE_REMOVE;
        }
    }
    g_ptr_array_add(items, entry);
    g_autofree char *name = entry_name(entry);
    emit_item_signal("StatusNotifierItemRegistered", name);
    track(entry);
    return G_SOURCE_REMOVE;
}
static void unregister_bus(const char *name)
{
    for (guint i = 0; i < items->len; ) {
        ItemEntry *entry = items->pdata[i];
        if (strcmp(entry->bus, name)) { i++; continue; }
        g_autofree char *full = entry_name(entry);
        emit_item_signal("StatusNotifierItemUnregistered", full);
        if (item_bus && !strcmp(item_bus, entry->bus)) {
            g_clear_pointer(&item_bus, g_free);
            g_clear_pointer(&item_path, g_free);
            if (item_signal) { g_dbus_connection_signal_unsubscribe(bus, item_signal); item_signal = 0; }
            refresh();
        }
        /* remove_index frees the entry through the array's free func. */
        g_ptr_array_remove_index(items, i);
    }
}
static gboolean register_host(gpointer data)
{
    (void)data;
    g_dbus_connection_emit_signal(bus, NULL, "/StatusNotifierWatcher", watcher,
        "StatusNotifierHostRegistered", NULL, NULL);
    return G_SOURCE_REMOVE;
}
static void method_call(GDBusConnection *connection, const gchar *sender, const gchar *path,
        const gchar *interface, const gchar *method, GVariant *args, GDBusMethodInvocation *invocation, gpointer data)
{
    (void)connection; (void)path; (void)interface; (void)data;
    if (!strcmp(method, "RegisterStatusNotifierItem")) {
        const char *argument; g_variant_get(args, "(&s)", &argument);
        /* Reply before querying the registering process to avoid a D-Bus deadlock. */
        g_idle_add(register_item, entry_new(argument, sender));
    } else if (!strcmp(method, "RegisterStatusNotifierHost")) {
        g_idle_add(register_host, NULL);
    }
    g_dbus_method_invocation_return_value(invocation, NULL);
}
static GVariant *get_property(GDBusConnection *connection, const gchar *sender, const gchar *path,
        const gchar *interface, const gchar *key, GError **error, gpointer data)
{
    (void)connection; (void)sender; (void)path; (void)interface; (void)error; (void)data;
    if (!strcmp(key, "ProtocolVersion")) return g_variant_new_int32(0);
    if (!strcmp(key, "IsStatusNotifierHostRegistered")) return g_variant_new_boolean(TRUE);
    if (!strcmp(key, "RegisteredStatusNotifierItems")) {
        GVariantBuilder builder;
        g_variant_builder_init(&builder, G_VARIANT_TYPE("as"));
        for (guint i = 0; i < items->len; i++) {
            g_autofree char *name = entry_name(items->pdata[i]);
            g_variant_builder_add(&builder, "s", name);
        }
        return g_variant_builder_end(&builder);
    }
    return g_variant_new_strv(NULL, 0);
}
/* Keeps the indicator alive if another process replaces us as the watcher. */
static void registered(GDBusConnection *connection, const gchar *sender, const gchar *path,
        const gchar *interface, const gchar *signal, GVariant *args, gpointer data)
{
    (void)connection; (void)sender; (void)path; (void)interface; (void)signal; (void)data;
    const char *argument; g_variant_get(args, "(&s)", &argument);
    g_idle_add(register_item, entry_from_name(argument));
}
static void owner_changed(GDBusConnection *connection, const gchar *sender, const gchar *path,
        const gchar *interface, const gchar *signal, GVariant *args, gpointer data)
{
    (void)connection; (void)sender; (void)path; (void)interface; (void)signal; (void)data;
    const char *name, *old_owner, *new_owner;
    g_variant_get(args, "(&s&s&s)", &name, &old_owner, &new_owner);
    if (!*new_owner) unregister_bus(name);
    if (!strcmp(name, "org.fcitx.Fcitx5")) refresh();
}
static gboolean quit(gpointer data) { g_main_loop_quit(data); return G_SOURCE_REMOVE; }
int main(void)
{
    pid_t parent = getppid();
    if (prctl(PR_SET_PDEATHSIG, SIGTERM)) return 3;
    if (getppid() != parent) return 0;
    bus = g_bus_get_sync(G_BUS_TYPE_SESSION, NULL, NULL);
    if (!bus) { emit("unavailable"); return 3; }
    items = g_ptr_array_new_with_free_func((GDestroyNotify)entry_free);
    const char *xml = "<node><interface name='org.kde.StatusNotifierWatcher'>"
        "<method name='RegisterStatusNotifierItem'><arg type='s' direction='in'/></method>"
        "<method name='RegisterStatusNotifierHost'><arg type='s' direction='in'/></method>"
        "<property name='RegisteredStatusNotifierItems' type='as' access='read'/>"
        "<property name='IsStatusNotifierHostRegistered' type='b' access='read'/>"
        "<property name='ProtocolVersion' type='i' access='read'/>"
        "<signal name='StatusNotifierItemRegistered'><arg type='s'/></signal>"
        "<signal name='StatusNotifierItemUnregistered'><arg type='s'/></signal>"
        "<signal name='StatusNotifierHostRegistered'/></interface></node>";
    GDBusNodeInfo *info = g_dbus_node_info_new_for_xml(xml, NULL);
    const GDBusInterfaceVTable table = {.method_call = method_call, .get_property = get_property};
    g_dbus_connection_register_object(bus, "/StatusNotifierWatcher", info->interfaces[0], &table, NULL, NULL, NULL);
    /* ALLOW_REPLACEMENT lets a real tray host (waybar's tray module) take over
     * later without editing this program again. */
    g_bus_own_name_on_connection(bus, watcher, G_BUS_NAME_OWNER_FLAGS_ALLOW_REPLACEMENT, NULL, NULL, NULL, NULL);
    g_dbus_connection_signal_subscribe(bus, watcher, watcher, "StatusNotifierItemRegistered",
        "/StatusNotifierWatcher", NULL, G_DBUS_SIGNAL_FLAGS_NONE, registered, NULL, NULL);
    g_dbus_connection_signal_subscribe(bus, "org.freedesktop.DBus", "org.freedesktop.DBus", "NameOwnerChanged",
        "/org/freedesktop/DBus", NULL, G_DBUS_SIGNAL_FLAGS_NONE, owner_changed, NULL, NULL);
    GMainLoop *loop = g_main_loop_new(NULL, FALSE);
    g_unix_signal_add(SIGTERM, quit, loop);
    refresh(); g_main_loop_run(loop);
    g_main_loop_unref(loop); g_dbus_node_info_unref(info); g_object_unref(bus);
    g_ptr_array_unref(items);
    g_free(item_bus); g_free(item_path); g_free(last); return 0;
}
