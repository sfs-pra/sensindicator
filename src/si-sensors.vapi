[CCode (cheader_filename = "si-sensors.h")]
namespace SiSensors {
    [CCode (cname = "SiStatus", cprefix = "SI_")]
    public enum Status {
        OK,
        ERR_INIT,
        ERR_INVALID_ID,
        ERR_NOT_FOUND,
        ERR_READ,
        ERR_NOMEM
    }

    [CCode (cname = "si_sensors_init")]
    public Status init ();

    [CCode (cname = "si_sensors_cleanup")]
    public void cleanup ();

    [CCode (cname = "si_sensors_scan")]
    public Status scan ();

    [CCode (cname = "si_sensors_count")]
    public ulong count ();

    [CCode (cname = "si_sensors_get_id")]
    public unowned string? get_id (ulong index);

    [CCode (cname = "si_sensors_get_name")]
    public unowned string? get_name (ulong index);

    [CCode (cname = "si_sensors_get_kind")]
    public unowned string? get_kind (ulong index);

    [CCode (cname = "si_sensor_read")]
    public Status read (string sensor_id, out double value);
}
