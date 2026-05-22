#ifndef SI_SENSORS_H
#define SI_SENSORS_H

#include <stddef.h>

typedef enum {
  SI_OK = 0,
  SI_ERR_INIT = 1,
  SI_ERR_INVALID_ID = 2,
  SI_ERR_NOT_FOUND = 3,
  SI_ERR_READ = 4,
  SI_ERR_NOMEM = 5
} SiStatus;

SiStatus si_sensors_init(void);
void si_sensors_cleanup(void);

SiStatus si_sensors_scan(void);
size_t si_sensors_count(void);

const char *si_sensors_get_id(size_t index);
const char *si_sensors_get_name(size_t index);
const char *si_sensors_get_kind(size_t index);

SiStatus si_sensor_read(const char *sensor_id, double *out_value);

#endif
