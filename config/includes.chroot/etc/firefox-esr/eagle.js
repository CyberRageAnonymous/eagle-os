// Eagle OS Firefox defaults.
// Debian's Firefox ESR reads the preference files in /etc/firefox-esr at
// startup.  Keep this file small and conservative: every entry below is a
// documented preference that either reduces background work, disables
// telemetry, or turns off cosmetic animation on low-end hardware.

// Start quickly and predictably.
pref("browser.shell.checkDefaultBrowser", false);
pref("browser.startup.homepage", "about:blank");
pref("browser.startup.page", 0);
pref("browser.newtabpage.enabled", false);
pref("browser.aboutwelcome.enabled", false);

// No telemetry, studies, sponsored tiles or Pocket.
pref("toolkit.telemetry.enabled", false);
pref("toolkit.telemetry.unified", false);
pref("toolkit.telemetry.archive.enabled", false);
pref("datareporting.healthreport.uploadEnabled", false);
pref("datareporting.policy.dataSubmissionEnabled", false);
pref("app.shield.optoutstudies.enabled", false);
pref("browser.discovery.enabled", false);
pref("browser.ping-centre.telemetry", false);
pref("browser.newtabpage.activity-stream.feeds.telemetry", false);
pref("browser.newtabpage.activity-stream.telemetry", false);
pref("browser.newtabpage.activity-stream.showSponsored", false);
pref("browser.newtabpage.activity-stream.showSponsoredTopSites", false);
pref("browser.newtabpage.activity-stream.feeds.section.topstories", false);
pref("browser.newtabpage.activity-stream.feeds.snippets", false);
pref("extensions.pocket.enabled", false);

// Less animation and fewer background writes on 2 GB machines.
pref("browser.tabs.animate", false);
pref("browser.fullscreen.animate", false);
pref("toolkit.cosmeticAnimations.enabled", false);
pref("ui.prefersReducedMotion", 1);
pref("browser.tabs.hoverPreview.enabled", false);
pref("browser.sessionstore.interval", 60000);
pref("browser.sessionstore.max_tabs_undo", 5);
pref("browser.cache.memory.capacity", 65536);

// Quieter address bar.
pref("browser.urlbar.suggest.searches", false);
pref("browser.urlbar.suggest.topsites", false);
pref("browser.search.suggest.enabled", false);

// Stricter tracking protection is a sensible default for this image.
pref("browser.contentblocking.category", "strict");
pref("privacy.trackingprotection.enabled", true);
