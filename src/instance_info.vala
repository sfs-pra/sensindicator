public class InstanceInfo : Object {
    public string instance_id { get; construct; }
    public string display_name { get; construct; }
    public string sensor_id { get; construct; }
    public string sensor_label { get; construct; }
    public string sensor_kind { get; construct; }
    public bool autostart_enabled { get; construct; }
    public string config_path { get; construct; }

    public InstanceInfo (
        string instance_id,
        string display_name,
        string sensor_id,
        string sensor_label,
        string sensor_kind,
        bool autostart_enabled,
        string config_path
    ) {
        Object (
            instance_id: instance_id,
            display_name: display_name,
            sensor_id: sensor_id,
            sensor_label: sensor_label,
            sensor_kind: sensor_kind,
            autostart_enabled: autostart_enabled,
            config_path: config_path
        );
    }
}
