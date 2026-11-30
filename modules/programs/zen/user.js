// Yggdrasil profile defaults. Zen reads user.js over prefs.js at startup.
user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);
user_pref("ui.systemUsesDarkTheme", @systemDark@);
user_pref("zen.view.window.scheme", @scheme@);
user_pref("browser.theme.content-theme", @scheme@);
user_pref("browser.theme.toolbar-theme", @scheme@);
user_pref("layout.css.prefers-color-scheme.content-override", @scheme@);
