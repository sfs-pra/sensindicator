[CCode (cname = "sensindicator_tr")]
public string _ (string msgid) {
    return GLib.dgettext (I18N_DOMAIN, msgid);
}

public void init_i18n () {
    Intl.setlocale (LocaleCategory.ALL, "");
    Intl.bindtextdomain (I18N_DOMAIN, I18N_LOCALE_DIR);
    Intl.bind_textdomain_codeset (I18N_DOMAIN, "UTF-8");
    Intl.textdomain (I18N_DOMAIN);
}
