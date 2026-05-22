intl_conf = configuration_data()
intl_conf.set_quoted('I18N_DOMAIN', meson.project_name())
intl_conf.set_quoted('I18N_LOCALE_DIR', join_paths(get_option('prefix'), get_option('localedir')))

i18n_config = configure_file(
  input: 'i18n_config.vala.in',
  output: 'i18n_config.vala',
  configuration: intl_conf
)

srcs = [
  i18n_config,
  'i18n.vala',
  'main.vala',
  'cli_options.vala',
  'config.vala',
  'sensor_backend.vala',
  'instance_ipc.vala',
  'instance_info.vala',
  'instance_manager.vala',
  'manage_instances_application.vala',
  'manage_instances_window.vala',
  'autostart_manager.vala',
  'preferences_window.vala',
  'icon_renderer.vala',
  'sni_item.vala',
  'sni_dbusmenu.vala',
  'indicator_runtime.vala',
  'c/si-sensors.c',
  'c/sni-dbus-register.c',
]

executable('sensindicator',
  srcs,
  dependencies: [gtk_dep, sensors_lib, math_lib, pangocairo_dep],
  include_directories: include_directories('c'),
  c_args: [
    '-DGETTEXT_PACKAGE="sensindicator"',
  ],
  vala_args: [
    '--vapidir=' + meson.current_source_dir(),
    '--pkg=si-sensors',
    '--pkg=sni-dbus-register',
    '--pkg=gio-unix-2.0',
  ],
  install: true,
)
