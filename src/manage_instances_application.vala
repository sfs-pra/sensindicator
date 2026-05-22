public class ManageInstancesApplication : Gtk.Application {
    private SensorBackend? backend;
    private InstanceManager? manager;
    private ManageInstancesWindow? window;

    public ManageInstancesApplication () {
        Object (
            application_id: "io.sensindicator.Manager",
            flags: ApplicationFlags.DEFAULT_FLAGS
        );
    }

    protected override void activate () {
        if (backend == null) {
            try {
                backend = new SensorBackend ();
            } catch (Error e) {
                stderr.printf (_("Failed to initialize sensor backend: %s\n"), e.message);
                this.quit ();
                return;
            }
        }

        if (manager == null) {
            manager = new InstanceManager (backend);
        }

        if (window == null) {
            window = new ManageInstancesWindow (manager, backend);
            window.set_application (this);
            window.destroy.connect ((widget) => {
                widget.set_sensitive (false);
                window = null;
                this.quit ();
            });
        }

        window.show_all ();
        window.present ();
    }
}
