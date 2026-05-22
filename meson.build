project('sensindicator', ['c', 'vala'],
  version: '0.3.14',
  default_options: ['warning_level=2']
)

cc = meson.get_compiler('c')

gtk_dep = dependency('gtk+-3.0')
sensors_lib = cc.find_library('sensors', required: true)
math_lib = cc.find_library('m', required: true)
pangocairo_dep = dependency('pangocairo')

subdir('src')
subdir('data')
subdir('po')
