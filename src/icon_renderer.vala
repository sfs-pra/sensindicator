public class IconRenderer : Object {
    private const int ICON_SIZE = 24;
    private const int ICON_STYLE_REV = 9;
    private const double MARKER_HEIGHT = 4.0;
    private const int MAX_CACHE_FILES = 100;

    private struct IconCacheEntry {
        public string path;
        public int64 mtime;
    }

    public string theme_path { get; private set; }
    private double accent_r;
    private double accent_g;
    private double accent_b;

    public IconRenderer (string instance_id) {
        theme_path = Path.build_filename (
            Environment.get_user_cache_dir (),
            "sensindicator",
            "icons",
            sanitize_fragment (instance_id)
        );
        derive_instance_accent_color (instance_id, out accent_r, out accent_g, out accent_b);
        ensure_cache_dir ();
    }

    public string render_icon (SensorState state, string text, bool show_degree) {
        string normalized_text = sanitize_fragment (text.down ());
        if (normalized_text == "") {
            normalized_text = "na";
        }

        string icon_name = "sensindicator-r%d-%s-%s%s".printf (
            ICON_STYLE_REV,
            state_to_slug (state),
            normalized_text,
            show_degree ? "-deg" : ""
        );
        string icon_path = Path.build_filename (theme_path, "%s.png".printf (icon_name));

        if (!FileUtils.test (icon_path, FileTest.EXISTS)) {
            draw_icon (icon_path, state, text, show_degree);
            prune_cache_files ();
        }

        return icon_name;
    }

    public uint8[] render_icon_argb (SensorState state, string text, bool show_degree, out int out_width, out int out_height) {
        out_width = ICON_SIZE;
        out_height = ICON_SIZE;

        var surface = new Cairo.ImageSurface (Cairo.Format.ARGB32, ICON_SIZE, ICON_SIZE);
        var cr = new Cairo.Context (surface);

        draw_all (cr, state, text, show_degree);

        surface.flush ();
        unowned uint8[] raw = surface.get_data ();
        int stride = surface.get_stride ();
        int n_pixels = ICON_SIZE * ICON_SIZE;
        uint8[] argb_be = new uint8[n_pixels * 4];

        for (int y = 0; y < ICON_SIZE; y++) {
            int row_offset = y * stride;
            for (int x = 0; x < ICON_SIZE; x++) {
                int src = row_offset + x * 4;
                int dst = (y * ICON_SIZE + x) * 4;
                uint8 b_val = raw[src + 0];
                uint8 g_val = raw[src + 1];
                uint8 r_val = raw[src + 2];
                uint8 a_val = raw[src + 3];
                argb_be[dst + 0] = a_val;
                argb_be[dst + 1] = r_val;
                argb_be[dst + 2] = g_val;
                argb_be[dst + 3] = b_val;
            }
        }

        return argb_be;
    }

    /* ── Core draw ── */

    private void draw_all (Cairo.Context cr, SensorState state, string text, bool show_degree) {
        string display_text = text;
        if (display_text.length == 0) display_text = "NA";
        if (display_text.length > 3) display_text = display_text.substring (0, 3);

        draw_background (cr, state);
        draw_marker_gradient (cr);
        draw_marker_bar (cr);
        draw_border (cr);
        draw_text_shadow (cr, display_text);
        draw_text (cr, display_text);
        if (show_degree) {
            draw_degree_mark (cr, display_text);
        }
    }

    private void draw_icon (string file_path, SensorState state, string text, bool show_degree) {
        var surface = new Cairo.ImageSurface (Cairo.Format.ARGB32, ICON_SIZE, ICON_SIZE);
        var cr = new Cairo.Context (surface);
        draw_all (cr, state, text, show_degree);
        surface.write_to_png (file_path);
    }

    /* 1. Background — flat rectangle */
    private void draw_background (Cairo.Context cr, SensorState state) {
        double r, g, b;
        color_for_state (state, out r, out g, out b);
        cr.set_source_rgb (r, g, b);
        cr.rectangle (0, 0, ICON_SIZE, ICON_SIZE);
        cr.fill ();
    }

    /* 2. Thin border — prevents icon from blending into dark panels */
    private void draw_border (Cairo.Context cr) {
        cr.set_source_rgba (0.0, 0.0, 0.0, 0.15);
        cr.set_line_width (0.5);
        cr.rectangle (0.25, 0.25, ICON_SIZE - 0.5, ICON_SIZE - 0.5);
        cr.stroke ();
    }

    /* 3. Smooth gradient transition above marker (replaces hard shadow line) */
    private void draw_marker_gradient (Cairo.Context cr) {
        double bar_y = ICON_SIZE - MARKER_HEIGHT;
        double grad_h = 2.0;
        var gradient = new Cairo.Pattern.linear (0, bar_y - grad_h, 0, bar_y);
        gradient.add_color_stop_rgba (0.0, 0.0, 0.0, 0.0, 0.0);
        gradient.add_color_stop_rgba (1.0, 0.0, 0.0, 0.0, 0.2);
        cr.set_source (gradient);
        cr.rectangle (0, bar_y - grad_h, ICON_SIZE, grad_h);
        cr.fill ();
    }

    /* 4. Colored marker bar at bottom */
    private void draw_marker_bar (Cairo.Context cr) {
        double bar_y = ICON_SIZE - MARKER_HEIGHT;
        cr.set_source_rgb (accent_r, accent_g, accent_b);
        cr.rectangle (0, bar_y, ICON_SIZE, MARKER_HEIGHT);
        cr.fill ();
    }

    /* Font setup helper — adaptive size based on text length */
    private void setup_font (Cairo.Context cr, int text_len) {
        cr.select_font_face ("Monospace", Cairo.FontSlant.NORMAL, Cairo.FontWeight.BOLD);
        cr.set_font_size (text_len >= 3 ? 13.5 : 17.0);
    }

    private double text_baseline (int text_len) {
        return text_len >= 3 ? 17.0 : 18.5;
    }

    /* 5. Text shadow — subtle dark offset for readability */
    private void draw_text_shadow (Cairo.Context cr, string display_text) {
        cr.save ();
        setup_font (cr, display_text.length);

        Cairo.TextExtents extents;
        cr.text_extents (display_text, out extents);
        double x = (ICON_SIZE - extents.width) / 2.0 - extents.x_bearing;
        double y = text_baseline (display_text.length);

        cr.set_source_rgba (0.0, 0.0, 0.0, 0.3);
        cr.move_to (x + 0.6, y + 0.6);
        cr.show_text (display_text);
        cr.restore ();
    }

    /* 6. Text — centered horizontally, adaptive size */
    private void draw_text (Cairo.Context cr, string display_text) {
        setup_font (cr, display_text.length);

        Cairo.TextExtents extents;
        cr.text_extents (display_text, out extents);
        double x = (ICON_SIZE - extents.width) / 2.0 - extents.x_bearing;
        double y = text_baseline (display_text.length);

        cr.set_source_rgb (1.0, 1.0, 1.0);
        cr.move_to (x, y);
        cr.show_text (display_text);
    }

    /* 7. Degree mark — adaptive position based on text width */
    private void draw_degree_mark (Cairo.Context cr, string display_text) {
        if (display_text == "NA" || display_text == "HI") {
            return;
        }

        setup_font (cr, display_text.length);

        Cairo.TextExtents extents;
        cr.text_extents (display_text, out extents);
        double text_x = (ICON_SIZE - extents.width) / 2.0 - extents.x_bearing;
        double text_right = text_x + extents.width + extents.x_bearing;
        double y = text_baseline (display_text.length);

        double cx = double.min (text_right + 2.5, ICON_SIZE - 2.0);
        double cy = y + extents.y_bearing + 2.0;
        double radius = 1.8;

        cr.set_source_rgb (1.0, 1.0, 1.0);
        cr.new_sub_path ();
        cr.arc (cx, cy, radius, 0.0, 2.0 * Math.PI);
        cr.fill ();
    }

    /* ── Colors ── */

    private void color_for_state (SensorState state, out double r, out double g, out double b) {
        switch (state) {
        case SensorState.NORMAL:
            r = 0.08; g = 0.48; b = 0.32; break;
        case SensorState.WARN:
            r = 0.70; g = 0.48; b = 0.05; break;
        case SensorState.CRIT:
            r = 0.64; g = 0.16; b = 0.16; break;
        case SensorState.MISSING:
            r = 0.30; g = 0.32; b = 0.36; break;
        default:
            r = 0.30; g = 0.32; b = 0.36; break;
        }
    }

    private void derive_instance_accent_color (string instance_id, out double r, out double g, out double b) {
        string id = instance_id.down ();

        if (id.contains ("cpu")) {
            r = 0.20; g = 0.64; b = 0.95; return;
        }
        if (id.contains ("ssd") || id.contains ("nvme")) {
            r = 0.96; g = 0.71; b = 0.20; return;
        }
        if (id.contains ("gpu") || id.contains ("amdgpu") || id.contains ("nvidia") || id.contains ("radeon")) {
            r = 0.95; g = 0.36; b = 0.30; return;
        }

        uint h = 5381;
        for (int i = 0; i < id.length; i++) {
            h = ((h << 5) + h) + (uint) id[i];
        }

        switch (h % 6) {
        case 0: r = 0.25; g = 0.76; b = 0.62; break;
        case 1: r = 0.27; g = 0.64; b = 0.95; break;
        case 2: r = 0.95; g = 0.70; b = 0.22; break;
        case 3: r = 0.95; g = 0.42; b = 0.33; break;
        case 4: r = 0.64; g = 0.55; b = 0.93; break;
        default: r = 0.36; g = 0.78; b = 0.82; break;
        }
    }

    /* ── Utilities ── */

    private void ensure_cache_dir () {
        DirUtils.create_with_parents (theme_path, 0755);
    }

    private void prune_cache_files () {
        IconCacheEntry[] entries = {};
        try {
            var dir = File.new_for_path (theme_path);
            var enumerator = dir.enumerate_children (
                "standard::name,time::modified",
                FileQueryInfoFlags.NONE
            );

            FileInfo? info;
            while ((info = enumerator.next_file ()) != null) {
                string name = info.get_name ();
                if (!name.has_suffix (".png")) {
                    continue;
                }
                var e = IconCacheEntry ();
                e.path = Path.build_filename (theme_path, name);
                e.mtime = (int64) info.get_attribute_uint64 ("time::modified");
                entries += e;
            }
        } catch (Error e) {
            return;
        }

        if (entries.length <= MAX_CACHE_FILES) {
            return;
        }

        for (int i = 0; i < entries.length; i++) {
            int best = i;
            for (int j = i + 1; j < entries.length; j++) {
                if (entries[j].mtime > entries[best].mtime) {
                    best = j;
                }
            }
            if (best != i) {
                var tmp = entries[i];
                entries[i] = entries[best];
                entries[best] = tmp;
            }
        }

        for (int i = MAX_CACHE_FILES; i < entries.length; i++) {
            FileUtils.remove (entries[i].path);
        }
    }

    private string sanitize_fragment (string input) {
        StringBuilder sb = new StringBuilder ();
        for (int i = 0; i < input.length; i++) {
            char c = input[i];
            if ((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '_') {
                sb.append_c (c);
            } else {
                sb.append_c ('_');
            }
        }
        return sb.str;
    }

    private string state_to_slug (SensorState state) {
        switch (state) {
        case SensorState.NORMAL:  return "normal";
        case SensorState.WARN:    return "warn";
        case SensorState.CRIT:    return "crit";
        case SensorState.MISSING: return "missing";
        default:                  return "missing";
        }
    }
}
