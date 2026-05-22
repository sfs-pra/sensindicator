install_data(
  'applications/sensindicator.desktop',
  install_dir: join_paths(get_option('datadir'), 'applications'),
)

install_data(
  'icons/hicolor/scalable/apps/sensindicator.svg',
  install_dir: join_paths(get_option('datadir'), 'icons', 'hicolor', 'scalable', 'apps'),
)

install_data(
  'sensindicator-autostart.sh',
  install_dir: get_option('bindir'),
  install_mode: 'rwxr-xr-x',
)

install_man('man/sensindicator.1')
install_man('man/ru/sensindicator.1', locale: 'ru')
