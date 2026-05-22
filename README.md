# sensindicator

Small GTK3 tray utility that reads sensor values from `libsensors` and publishes an AppIndicator/SNI icon for bars such as `sfwbar`.

## Features (v0.1)

- `--list-sensors` to inspect detected sensors
- per-instance config via `--instance <name>`
- optional `--sensor <sensor_id>` override
- icon state changes (`normal`, `warn`, `crit`, `missing`)
- multiple instances can run at the same time

## Screenshot
![Screenshot](screenshot/sensindicator.png)

## Build

```bash
meson setup build
meson compile -C build
```

## Usage

```bash
./build/src/sensindicator --list-sensors
./build/src/sensindicator --instance cpu
./build/src/sensindicator --instance ssd --sensor "libsensors/nvme-pci-0200/Composite/temp1_input"
```

Config files are stored in:

`~/.config/sensindicator/instances/<instance>.ini`
