# sensindicator

Небольшая GTK3-утилита для системного трея. Читает значения с датчиков через
`libsensors` и публикует иконку через протокол StatusNotifierItem (SNI),
подходящий, например, для `sfwbar`, `waybar`, `taffybar`, KDE и GNOME с
расширением AppIndicator.

## Возможности (v0.3.14)

- `--list-sensors` — вывести обнаруженные датчики
- отдельная конфигурация для каждого экземпляра через `--instance <имя>`
- переопределение датчика через `--sensor <sensor_id>`
- состояния иконки: `normal`, `warn`, `crit`, `missing`
- одновременный запуск нескольких экземпляров с разными датчиками
- GTK-окно управления экземплярами: `--manage-instances`
- автозапуск отмеченных экземпляров через скрипт `sensindicator-autostart.sh`

## Screenshot
![Screenshot](screenshot/sensindicator.png)

## Сборка

```bash
meson setup build
meson compile -C build
```

Зависимости для сборки: `meson`, `ninja`, `vala`, `pkgconf`.
Зависимости времени выполнения: `gtk3`, `lm_sensors`.

## Запуск

```bash
./build/src/sensindicator --list-sensors
./build/src/sensindicator --instance cpu
./build/src/sensindicator --instance ssd --sensor "libsensors/nvme-pci-0200/Composite/temp1_input"
./build/src/sensindicator --manage-instances
```

## Конфигурация

Файлы конфигурации хранятся в:

`~/.config/sensindicator/instances/<имя>.ini`

Минимальный интервал опроса — 250 мс. Порог `warn` должен быть меньше `crit`.
Полное описание ключей — в `sensindicator(1)`.

## Документация

- `man sensindicator` — справочная страница (русская версия доступна при
  установленной локали `ru`)
- `sensindicator --help` — краткая справка по командной строке
