#include "si-sensors.h"

#include <sensors/sensors.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
  char *id;
  char *name;
  char *kind;
} SiSensorInfo;

static SiSensorInfo *g_items = NULL;
static size_t g_len = 0;
static int g_initialized = 0;

static void free_items(void) {
  size_t i;

  for (i = 0; i < g_len; i++) {
    free(g_items[i].id);
    free(g_items[i].name);
    free(g_items[i].kind);
  }

  free(g_items);
  g_items = NULL;
  g_len = 0;
}

static char *dupstr(const char *s) {
  size_t len;
  char *out;

  if (s == NULL) {
    out = malloc(1);
    if (out != NULL) {
      out[0] = '\0';
    }
    return out;
  }

  len = strlen(s);
  out = malloc(len + 1);
  if (out == NULL) {
    return NULL;
  }
  memcpy(out, s, len + 1);
  return out;
}

static char *sanitize_component(const char *in) {
  size_t i;
  size_t len;
  char *out;

  if (in == NULL) {
    return dupstr("unknown");
  }

  len = strlen(in);
  out = malloc(len + 1);
  if (out == NULL) {
    return NULL;
  }

  for (i = 0; i < len; i++) {
    char c = in[i];
    if (c == '/' || c == '\\' || c == '\n' || c == '\r' || c == '\t') {
      out[i] = '_';
    } else {
      out[i] = c;
    }
  }

  out[len] = '\0';
  return out;
}

static const char *kind_for_feature(int feature_type) {
  switch (feature_type) {
    case SENSORS_FEATURE_TEMP:
      return "temp";
    case SENSORS_FEATURE_FAN:
      return "fan";
    case SENSORS_FEATURE_IN:
      return "volt";
    default:
      return NULL;
  }
}

static int input_subfeature_type_for_feature(int feature_type) {
  switch (feature_type) {
    case SENSORS_FEATURE_TEMP:
      return SENSORS_SUBFEATURE_TEMP_INPUT;
    case SENSORS_FEATURE_FAN:
      return SENSORS_SUBFEATURE_FAN_INPUT;
    case SENSORS_FEATURE_IN:
      return SENSORS_SUBFEATURE_IN_INPUT;
    default:
      return -1;
  }
}

static char *build_sensor_id(const char *chip, const char *feature_name, const char *subfeature_name) {
  char *chip_s;
  char *feature_s;
  char *subf_s;
  char *id;
  int needed;

  chip_s = sanitize_component(chip);
  feature_s = sanitize_component(feature_name);
  subf_s = sanitize_component(subfeature_name);
  if (chip_s == NULL || feature_s == NULL || subf_s == NULL) {
    free(chip_s);
    free(feature_s);
    free(subf_s);
    return NULL;
  }

  needed = snprintf(NULL, 0, "libsensors/%s/%s/%s", chip_s, feature_s, subf_s);
  if (needed < 0) {
    free(chip_s);
    free(feature_s);
    free(subf_s);
    return NULL;
  }

  id = malloc((size_t) needed + 1);
  if (id == NULL) {
    free(chip_s);
    free(feature_s);
    free(subf_s);
    return NULL;
  }

  snprintf(id, (size_t) needed + 1, "libsensors/%s/%s/%s", chip_s, feature_s, subf_s);
  free(chip_s);
  free(feature_s);
  free(subf_s);
  return id;
}

static char *build_display_name(const char *label, const char *chip) {
  int needed;
  char *name;

  needed = snprintf(NULL, 0, "%s [%s]", label ? label : "unknown", chip ? chip : "unknown");
  if (needed < 0) {
    return NULL;
  }

  name = malloc((size_t) needed + 1);
  if (name == NULL) {
    return NULL;
  }
  snprintf(name, (size_t) needed + 1, "%s [%s]", label ? label : "unknown", chip ? chip : "unknown");
  return name;
}

static SiStatus append_item(const char *id, const char *name, const char *kind) {
  SiSensorInfo *tmp;
  char *id_c;
  char *name_c;
  char *kind_c;

  id_c = dupstr(id);
  name_c = dupstr(name);
  kind_c = dupstr(kind);
  if (id_c == NULL || name_c == NULL || kind_c == NULL) {
    free(id_c);
    free(name_c);
    free(kind_c);
    return SI_ERR_NOMEM;
  }

  tmp = realloc(g_items, sizeof(SiSensorInfo) * (g_len + 1));
  if (tmp == NULL) {
    free(id_c);
    free(name_c);
    free(kind_c);
    return SI_ERR_NOMEM;
  }

  g_items = tmp;
  g_items[g_len].id = id_c;
  g_items[g_len].name = name_c;
  g_items[g_len].kind = kind_c;
  g_len++;
  return SI_OK;
}

SiStatus si_sensors_init(void) {
  int rc;

  if (g_initialized) {
    return SI_OK;
  }

  rc = sensors_init(NULL);
  if (rc != 0) {
    return SI_ERR_INIT;
  }

  g_initialized = 1;
  return SI_OK;
}

void si_sensors_cleanup(void) {
  free_items();

  if (g_initialized) {
    sensors_cleanup();
    g_initialized = 0;
  }
}

SiStatus si_sensors_scan(void) {
  int chip_nr = 0;
  const sensors_chip_name *chip;

  if (!g_initialized) {
    return SI_ERR_INIT;
  }

  free_items();

  while ((chip = sensors_get_detected_chips(NULL, &chip_nr)) != NULL) {
    int feat_nr = 0;
    const sensors_feature *feature;
    char chip_name[256];

    if (sensors_snprintf_chip_name(chip_name, sizeof(chip_name), chip) < 0) {
      continue;
    }

    while ((feature = sensors_get_features(chip, &feat_nr)) != NULL) {
      const char *kind;
      int input_type;
      const sensors_subfeature *subf;
      char *label;
      char *display_name;
      char *sensor_id;
      const char *subf_name;
      SiStatus s;

      kind = kind_for_feature(feature->type);
      if (kind == NULL) {
        continue;
      }

      input_type = input_subfeature_type_for_feature(feature->type);
      if (input_type < 0) {
        continue;
      }

      subf = sensors_get_subfeature(chip, feature, input_type);
      if (subf == NULL) {
        continue;
      }

      subf_name = subf->name;
      if (subf_name == NULL) {
        continue;
      }

      label = sensors_get_label(chip, feature);
      display_name = build_display_name(label ? label : feature->name, chip_name);
      sensor_id = build_sensor_id(chip_name, feature->name, subf_name);
      free(label);

      if (display_name == NULL || sensor_id == NULL) {
        free(display_name);
        free(sensor_id);
        return SI_ERR_NOMEM;
      }

      s = append_item(sensor_id, display_name, kind);
      free(display_name);
      free(sensor_id);
      if (s != SI_OK) {
        return s;
      }
    }
  }

  return SI_OK;
}

size_t si_sensors_count(void) {
  return g_len;
}

const char *si_sensors_get_id(size_t index) {
  if (index >= g_len) {
    return NULL;
  }
  return g_items[index].id;
}

const char *si_sensors_get_name(size_t index) {
  if (index >= g_len) {
    return NULL;
  }
  return g_items[index].name;
}

const char *si_sensors_get_kind(size_t index) {
  if (index >= g_len) {
    return NULL;
  }
  return g_items[index].kind;
}

static SiStatus read_from_scan(const char *sensor_id, double *out_value) {
  int chip_nr = 0;
  const sensors_chip_name *chip;

  while ((chip = sensors_get_detected_chips(NULL, &chip_nr)) != NULL) {
    int feat_nr = 0;
    const sensors_feature *feature;
    char chip_name[256];

    if (sensors_snprintf_chip_name(chip_name, sizeof(chip_name), chip) < 0) {
      continue;
    }

    while ((feature = sensors_get_features(chip, &feat_nr)) != NULL) {
      int input_type;
      const sensors_subfeature *subf;
      const char *kind;
      const char *subf_name;
      char *candidate;
      int rc;

      kind = kind_for_feature(feature->type);
      if (kind == NULL) {
        continue;
      }

      input_type = input_subfeature_type_for_feature(feature->type);
      if (input_type < 0) {
        continue;
      }

      subf = sensors_get_subfeature(chip, feature, input_type);
      if (subf == NULL) {
        continue;
      }

      subf_name = subf->name;
      if (subf_name == NULL) {
        continue;
      }

      candidate = build_sensor_id(chip_name, feature->name, subf_name);
      if (candidate == NULL) {
        return SI_ERR_NOMEM;
      }

      if (strcmp(candidate, sensor_id) == 0) {
        free(candidate);
        rc = sensors_get_value(chip, subf->number, out_value);
        if (rc != 0) {
          return SI_ERR_READ;
        }
        return SI_OK;
      }
      free(candidate);
    }
  }

  return SI_ERR_NOT_FOUND;
}

SiStatus si_sensor_read(const char *sensor_id, double *out_value) {
  if (!g_initialized) {
    return SI_ERR_INIT;
  }
  if (sensor_id == NULL || out_value == NULL) {
    return SI_ERR_INVALID_ID;
  }
  return read_from_scan(sensor_id, out_value);
}
