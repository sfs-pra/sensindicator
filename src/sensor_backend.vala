public class SensorInfo : Object {
    public string id { get; construct; }
    public string name { get; construct; }
    public string kind { get; construct; }

    public SensorInfo (string id, string name, string kind) {
        Object (id: id, name: name, kind: kind);
    }
}

public class SensorBackend : Object {
    public bool initialized { get; private set; default = false; }

    public SensorBackend () throws Error {
        var status = SiSensors.init ();
        if (status != SiSensors.Status.OK) {
            throw new IOError.FAILED ("Could not initialize libsensors backend");
        }
        initialized = true;
    }

    ~SensorBackend () {
        if (initialized) {
            SiSensors.cleanup ();
        }
    }

    public SensorInfo[] list_sensors (string? kind_filter = null) {
        SensorInfo[] out_list = {};
        var status = SiSensors.scan ();
        if (status != SiSensors.Status.OK) {
            warning ("Unable to scan sensors");
            return out_list;
        }

        ulong n = SiSensors.count ();
        int filtered_count = 0;
        for (ulong i = 0; i < n; i++) {
            string? id = SiSensors.get_id (i);
            string? name = SiSensors.get_name (i);
            string? kind = SiSensors.get_kind (i);
            if (id == null || name == null || kind == null) {
                continue;
            }
            if (kind_filter != null && kind != kind_filter) {
                continue;
            }
            filtered_count++;
        }

        if (filtered_count == 0) {
            return out_list;
        }

        out_list = new SensorInfo[filtered_count];
        int pos = 0;

        for (ulong i = 0; i < n; i++) {
            string? id = SiSensors.get_id (i);
            string? name = SiSensors.get_name (i);
            string? kind = SiSensors.get_kind (i);
            if (id == null || name == null || kind == null) {
                continue;
            }
            if (kind_filter != null && kind != kind_filter) {
                continue;
            }
            out_list[pos++] = new SensorInfo (id, name, kind);
        }

        sort_sensors (out_list);
        return out_list;
    }

    private static int kind_rank (string kind) {
        switch (kind) {
        case "temp":
            return 0;
        case "fan":
            return 1;
        case "volt":
            return 2;
        default:
            return 3;
        }
    }

    private static void sort_sensors (SensorInfo[] sensors) {
        for (int i = 0; i < sensors.length; i++) {
            int best = i;
            for (int j = i + 1; j < sensors.length; j++) {
                int rank_j = kind_rank (sensors[j].kind);
                int rank_best = kind_rank (sensors[best].kind);

                if (rank_j < rank_best) {
                    best = j;
                    continue;
                }
                if (rank_j == rank_best && sensors[j].name.collate (sensors[best].name) < 0) {
                    best = j;
                }
            }

            if (best != i) {
                var tmp = sensors[i];
                sensors[i] = sensors[best];
                sensors[best] = tmp;
            }
        }
    }

    public bool read_sensor (string sensor_id, out double value) {
        value = 0.0;
        var status = SiSensors.read (sensor_id, out value);
        return status == SiSensors.Status.OK;
    }
}
