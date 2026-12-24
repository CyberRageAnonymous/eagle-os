(function () {
  "use strict";

  var liveRegion = document.getElementById("live-region");

  function announce(message) {
    if (!liveRegion) return;
    liveRegion.textContent = "";
    window.setTimeout(function () {
      liveRegion.textContent = message;
    }, 30);
  }

  function initHeader() {
    var header = document.querySelector("[data-header]");
    if (!header) return;
    var toggle = header.querySelector("[data-nav-toggle]");
    var nav = document.getElementById("site-nav");

    function setScrolled() {
      header.classList.toggle("is-scrolled", window.scrollY > 12);
    }
    setScrolled();
    window.addEventListener("scroll", setScrolled, { passive: true });

    if (!toggle || !nav) return;

    function setOpen(open, returnFocus) {
      header.classList.toggle("nav-open", open);
      toggle.setAttribute("aria-expanded", open ? "true" : "false");
      toggle.setAttribute("aria-label", open ? "Close menu" : "Open menu");
      if (!open && returnFocus) toggle.focus();
    }

    toggle.addEventListener("click", function () {
      var open = toggle.getAttribute("aria-expanded") !== "true";
      setOpen(open, false);
    });

    nav.addEventListener("click", function (event) {
      if (event.target.closest("a")) setOpen(false, false);
    });

    document.addEventListener("click", function (event) {
      if (toggle.getAttribute("aria-expanded") !== "true") return;
      if (!header.contains(event.target)) setOpen(false, false);
    });

    document.addEventListener("keydown", function (event) {
      if (event.key === "Escape" && toggle.getAttribute("aria-expanded") === "true") {
        setOpen(false, true);
      }
    });

    window.addEventListener("resize", function () {
      if (window.innerWidth > 920 && toggle.getAttribute("aria-expanded") === "true") {
        setOpen(false, false);
      }
    });
  }

  function initReveal() {
    var items = Array.prototype.slice.call(document.querySelectorAll("[data-reveal]"));
    if (!items.length) return;
    var reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (reduce || !("IntersectionObserver" in window)) {
      items.forEach(function (item) {
        item.classList.add("is-visible");
      });
      return;
    }
    var observer = new IntersectionObserver(
      function (entries) {
        entries.forEach(function (entry) {
          if (!entry.isIntersecting) return;
          entry.target.classList.add("is-visible");
          observer.unobserve(entry.target);
        });
      },
      { threshold: 0.12, rootMargin: "0px 0px -6% 0px" }
    );
    items.forEach(function (item) {
      observer.observe(item);
    });
  }

  function fallbackCopy(text) {
    var area = document.createElement("textarea");
    area.value = text;
    area.setAttribute("readonly", "");
    area.className = "sr-only";
    document.body.appendChild(area);
    area.select();
    var ok = false;
    try {
      ok = document.execCommand("copy");
    } catch (error) {
      ok = false;
    }
    document.body.removeChild(area);
    return ok;
  }

  function copyText(text) {
    if (navigator.clipboard && window.isSecureContext) {
      return navigator.clipboard.writeText(text).then(
        function () {
          return true;
        },
        function () {
          return fallbackCopy(text);
        }
      );
    }
    return Promise.resolve(fallbackCopy(text));
  }

  function initCopyButtons() {
    var buttons = document.querySelectorAll("[data-copy-target]");
    buttons.forEach(function (button) {
      var target = document.getElementById(button.getAttribute("data-copy-target"));
      if (!target) return;
      var label = button.querySelector(".copy-label");
      var timer = null;

      button.addEventListener("click", function () {
        var text = (target.textContent || "").trim();
        if (!text) return;
        copyText(text).then(function (ok) {
          if (label) label.textContent = ok ? "Copied" : "Copy failed";
          button.classList.toggle("is-copied", ok);
          announce(ok ? "Copied to clipboard" : "Copy failed. Select the text manually.");
          window.clearTimeout(timer);
          timer = window.setTimeout(function () {
            if (label) label.textContent = "Copy";
            button.classList.remove("is-copied");
          }, 1800);
        });
      });
    });
  }

  function initTabs() {
    var roots = document.querySelectorAll("[data-tabs]");
    roots.forEach(function (root) {
      var tabs = Array.prototype.slice.call(root.querySelectorAll('[role="tab"]'));
      var panels = Array.prototype.slice.call(root.querySelectorAll('[role="tabpanel"]'));
      if (!tabs.length || !panels.length) return;
      root.classList.add("is-enhanced");

      function activate(tab, moveFocus) {
        var panelId = tab.getAttribute("aria-controls");
        tabs.forEach(function (item) {
          var selected = item === tab;
          item.setAttribute("aria-selected", selected ? "true" : "false");
          item.setAttribute("tabindex", selected ? "0" : "-1");
        });
        panels.forEach(function (panel) {
          panel.hidden = panel.id !== panelId;
        });
        if (moveFocus) tab.focus();
      }

      tabs.forEach(function (tab, index) {
        tab.setAttribute("tabindex", tab.getAttribute("aria-selected") === "true" ? "0" : "-1");
        tab.addEventListener("click", function () {
          activate(tab, false);
        });
        tab.addEventListener("keydown", function (event) {
          var next = null;
          if (event.key === "ArrowDown" || event.key === "ArrowRight") next = tabs[(index + 1) % tabs.length];
          if (event.key === "ArrowUp" || event.key === "ArrowLeft") next = tabs[(index - 1 + tabs.length) % tabs.length];
          if (event.key === "Home") next = tabs[0];
          if (event.key === "End") next = tabs[tabs.length - 1];
          if (!next) return;
          event.preventDefault();
          activate(next, true);
        });
      });

      var initial = tabs.find(function (tab) {
        return tab.getAttribute("aria-selected") === "true";
      }) || tabs[0];
      activate(initial, false);
    });
  }

  function initLightbox() {
    var dialog = document.getElementById("lightbox");
    if (!dialog || typeof dialog.showModal !== "function") return;
    var links = Array.prototype.slice.call(document.querySelectorAll("[data-lightbox]"));
    if (!links.length) return;
    var image = dialog.querySelector("[data-lightbox-img]");
    var caption = dialog.querySelector("[data-lightbox-caption]");
    var closeButton = dialog.querySelector("[data-lightbox-close]");
    var prevButton = dialog.querySelector("[data-lightbox-prev]");
    var nextButton = dialog.querySelector("[data-lightbox-next]");
    var current = 0;

    function show(index) {
      current = (index + links.length) % links.length;
      var link = links[current];
      var full = link.getAttribute("data-full") || "";
      var thumb = link.querySelector("img");
      var title = link.getAttribute("data-title") || (thumb ? thumb.alt : "");
      if (!/^assets\/img\/wallpapers\/[a-z0-9-]+-full\.webp$/.test(full)) return false;
      if (image) {
        image.src = full;
        image.alt = thumb ? thumb.alt : title;
      }
      if (caption) caption.textContent = title;
      return true;
    }

    links.forEach(function (link, index) {
      link.addEventListener("click", function (event) {
        if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey || event.button !== 0) return;
        event.preventDefault();
        if (!show(index)) return;
        dialog.showModal();
        document.documentElement.classList.add("dialog-open");
      });
    });

    if (closeButton) {
      closeButton.addEventListener("click", function () {
        dialog.close();
      });
    }

    if (prevButton) {
      prevButton.addEventListener("click", function () {
        show(current - 1);
      });
    }
    if (nextButton) {
      nextButton.addEventListener("click", function () {
        show(current + 1);
      });
    }

    dialog.addEventListener("keydown", function (event) {
      if (event.key === "ArrowLeft") {
        event.preventDefault();
        show(current - 1);
      }
      if (event.key === "ArrowRight") {
        event.preventDefault();
        show(current + 1);
      }
    });

    dialog.addEventListener("click", function (event) {
      if (event.target === dialog) dialog.close();
    });

    dialog.addEventListener("close", function () {
      document.documentElement.classList.remove("dialog-open");
    });
  }

  function safeUrl(raw) {
    if (typeof raw !== "string" || raw.length > 500) return null;
    if (/[\\\u0000-\u001f\u007f\s]/.test(raw)) return null;
    if (raw.indexOf("/") === 0) {
      if (raw.indexOf("//") === 0) return null;
      try {
        var local = new URL(raw, window.location.href);
        return local.origin === window.location.origin ? local.href : null;
      } catch (error) {
        return null;
      }
    }
    try {
      var url = new URL(raw, window.location.href);
      if (url.protocol !== "https:") return null;
      if (url.username || url.password) return null;
      return url.href;
    } catch (error) {
      return null;
    }
  }

  function formatBytes(bytes) {
    var gib = bytes / 1073741824;
    return gib.toFixed(2) + " GiB (" + bytes.toLocaleString("en-US") + " bytes)";
  }

  function initReleaseManifest() {
    var nodes = document.querySelectorAll("[data-release-field], [data-release-link], [data-release-command]");
    if (!nodes.length) return;

    fetch("data/latest.json", { cache: "no-cache" })
      .then(function (response) {
        if (!response.ok) throw new Error("manifest unavailable");
        return response.json();
      })
      .then(function (data) {
        if (!data || typeof data !== "object" || data.schemaVersion !== 1) return;

        var fields = {};
        if (typeof data.version === "string" && /^[0-9A-Za-z][0-9A-Za-z .()-]{0,39}$/.test(data.version)) {
          fields.version = data.version;
        }
        if (typeof data.codename === "string" && /^[A-Za-z][A-Za-z0-9 -]{0,39}$/.test(data.codename)) {
          fields.codename = data.codename;
        }
        if (typeof data.filename === "string" && /^[A-Za-z0-9][A-Za-z0-9._-]{0,120}$/.test(data.filename)) {
          fields.filename = data.filename;
        }
        if (typeof data.sizeBytes === "number" && Number.isSafeInteger(data.sizeBytes) && data.sizeBytes > 0 && data.sizeBytes <= 200 * 1073741824) {
          fields.size = formatBytes(data.sizeBytes);
        }
        if (typeof data.publishedAt === "string") {
          var date = new Date(data.publishedAt);
          if (!Number.isNaN(date.getTime())) fields.published = date.toISOString().slice(0, 10);
        }

        Object.keys(fields).forEach(function (name) {
          document.querySelectorAll('[data-release-field="' + name + '"]').forEach(function (node) {
            node.textContent = fields[name];
          });
        });

        var sha = typeof data.sha256 === "string" && /^[0-9a-fA-F]{64}$/.test(data.sha256) ? data.sha256.toLowerCase() : null;
        if (sha) {
          document.querySelectorAll('[data-release-field="sha256"]').forEach(function (node) {
            node.textContent = sha;
          });
          document.querySelectorAll("[data-sha-copy]").forEach(function (node) {
            node.hidden = false;
          });
        }

        var runId = typeof data.runId === "string" && /^[0-9]{1,20}$/.test(data.runId) ? data.runId : null;
        var artifactId = typeof data.artifactId === "string" && /^[0-9]{1,20}$/.test(data.artifactId) ? data.artifactId : null;
        var downloadUrl = safeUrl(data.downloadUrl);
        if (!downloadUrl && runId && artifactId) {
          downloadUrl = "https://github.com/CyberRageAnonymous/eagle-os/actions/runs/" + runId + "/artifacts/" + artifactId;
        }
        if (!downloadUrl && runId) {
          downloadUrl = "https://github.com/CyberRageAnonymous/eagle-os/actions/runs/" + runId;
        }
        if (downloadUrl) {
          document.querySelectorAll('[data-release-link="download"]').forEach(function (node) {
            node.setAttribute("href", downloadUrl);
            node.removeAttribute("aria-disabled");
          });
        }

        var workflowUrl = safeUrl(data.workflowUrl);
        if (workflowUrl) {
          document.querySelectorAll('[data-release-link="workflow"]').forEach(function (node) {
            node.setAttribute("href", workflowUrl);
          });
        }

        if (runId) {
          document.querySelectorAll("[data-release-command]").forEach(function (node) {
            node.textContent = "gh run download " + runId + " -R CyberRageAnonymous/eagle-os -n iso";
          });
        }
      })
      .catch(function () {
        return;
      });
  }

  function initYear() {
    document.querySelectorAll("[data-current-year]").forEach(function (node) {
      node.textContent = String(new Date().getFullYear());
    });
  }

  initHeader();
  initReveal();
  initCopyButtons();
  initTabs();
  initLightbox();
  initReleaseManifest();
  initYear();
})();
