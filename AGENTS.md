# AGENTS.md

GTK3 tray utility (`sensindicator`) that reads `libsensors` values and publishes a
StatusNotifierItem icon. Written in **Vala** (~3.9k LOC) with a thin C glue layer.
Built with **Meson + Ninja**. No tests, no linter, no formatter — verification is
"does it compile" plus manual run.

## Build & run

The `build/` directory is already configured; reuse it.

```bash
meson compile -C build                          # incremental
./build/src/sensindicator --list-sensors        # sanity check, no GUI needed
./build/src/sensindicator --instance cpu        # indicator mode (needs tray host)
./build/src/sensindicator --manage-instances    # GTK manager window
```

Reconfigure from scratch only if `meson.build` or deps changed:

```bash
rm -rf build && meson setup build && meson compile -C build
```

Release/packaging path uses a separate dir (`PKGBUILD` → `build-pkg` with
`--prefix=/usr --buildtype=release --wrap-mode=nodownload`). Don't conflate the
two; the dev `build/` is debug.

System deps (Arch names from `PKGBUILD`): `gtk3`, `lm_sensors`,
makedepends `meson`, `ninja`, `vala`, `pkgconf`. Meson pulls `gtk+-3.0`,
`pangocairo`, `-lsensors`, `-lm`.

## Architecture (only what's not obvious from filenames)

- `src/main.vala` dispatches **three modes** via `CliOptions`: `--list-sensors`,
  `--manage-instances`, or default per-instance indicator. Each has its own
  `run_*_mode` function — touch the right one.
- **C glue lives in `src/c/`** with VAPI bindings at `src/*.vapi`:
  - `c/si-sensors.{c,h}` + `si-sensors.vapi` → `SiSensors` namespace, wraps
    libsensors. `sensor_backend.vala` is the Vala-facing facade.
  - `c/sni-dbus-register.{c,h}` + `sni-dbus-register.vapi` → extra D-Bus helper.
- **SNI/dbusmenu are hand-rolled** in `sni_item.vala` / `sni_dbusmenu.vala` with
  inline introspection XML, not `libappindicator`. Bus names follow
  `io.sensindicator.Instance.<sanitized_id>`, object path `/StatusNotifierItem`.
- **Per-instance singleton via D-Bus**: `instance_ipc.vala` defines
  `io.sensindicator.Instance1`. Launching `--instance foo` when one is running
  asks the old process to quit and waits up to ~2s before taking over (see
  `run_indicator_mode` in `main.vala`). Keep this contract intact when changing
  startup.
- **Config**: GLib `KeyFile` INI at `~/.config/sensindicator/instances/<name>.ini`.
  Schema and defaults are in `config.vala` (`InstanceConfig`). `interval_ms` is
  clamped to a 250 ms floor — preserve that.
- **Autostart** is a shell script (`data/sensindicator-autostart.sh`), not Vala.
  It greps `autostart=true` from each `*.ini`, sorts by `name=`, and launches
  with `sensindicator --instance <id>` + 0.3s gap. Match this format if you
  change config keys.

## Build-system gotchas

- `src/i18n_config.vala.in` is processed by `configure_file` into
  `build/src/i18n_config.vala`. **Don't edit the generated file**; edit the `.in`.
- Adding a new `.vala` source → add it to the `srcs` list in `src/meson.build`.
- Adding a new C source under `src/c/` → add its path to `srcs` too (the C dir is
  on the include path via `include_directories('c')`).
- Adding a new `.vapi` → drop it in `src/` (the `--vapidir` is `src/`) and add
  `--pkg=<name>` to `vala_args` in `src/meson.build`.
- Adding user-facing strings in a new file → add the file to `po/POTFILES.in`,
  otherwise `_(...)` calls won't be extracted. Translations use the glib gettext
  preset; the only existing locale is `ru`.

## Conventions

- Vala style: 4-space indent, space-before-paren on calls (`foo (bar)`), GObject
  classes with `construct` properties (e.g. `SensorInfo`). Match it.
- All user-facing strings go through `_(...)` (defined in `src/i18n.vala`).
- D-Bus IDs must be sanitized to `[A-Za-z_][A-Za-z0-9_]*` — see
  `InstanceIpcNaming.sanitize_instance_id`. Reuse that helper rather than
  re-implementing.
- Sensor kinds in use: `temp`, `fan`, `volt` (see `kind_rank` /
  `run_list_mode` formatting). Stay consistent if you add more.

## Verification

No automated tests. Before claiming done:

1. `meson compile -C build` exits 0 with no new warnings.
2. `./build/src/sensindicator --list-sensors` runs (works without a display).
3. If you touched indicator/GUI code and a tray host is reachable, launch
   `--instance <name>` and confirm the icon appears and `--manage-instances`
   still opens.
4. If you touched translatable strings, re-check `po/POTFILES.in` covers every
   file containing `_(...)`.

## Repo state

- Git: `master` branch with **no commits yet**. Don't assume any history.
- `build/` is intentionally untracked (has its own `.gitignore`). Never commit it.
- No `AGENTS.md`/`CLAUDE.md`/`.cursorrules`/`opencode.json` existed before this
  file — there is no prior guidance to reconcile with.
