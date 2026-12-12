(function () {
  "use strict";

  /* html.js class is set by a blocking head script so .js .reveal can hide before paint. */

  var DAY_S = 360;
  var REDUCE_MQ = "(prefers-reduced-motion: reduce)";
  var NAV_MQ = "(max-width: 900px)";

  function prefersReducedMotion() {
    return window.matchMedia(REDUCE_MQ).matches;
  }

  /* —— photoperiod readout (6-min sim day) —— */
  /* Visual tick every 1s; AT announces only on phase change (not every %). */
  function tickPhotoperiod() {
    var el = document.getElementById("photoperiod");
    if (!el) return;
    var live = document.getElementById("photoperiod-live");
    var t = (Date.now() / 1000) % DAY_S;
    var daylight = 0.5 + 0.5 * Math.sin((t / DAY_S) * Math.PI * 2 - Math.PI / 2);
    var pct = Math.round(daylight * 100);
    var phase;
    if (daylight < 0.18) phase = "night";
    else if (daylight < 0.38) phase = t < DAY_S / 2 ? "dawn" : "dusk";
    else phase = "day";
    var label = phase + " · " + pct + "% daylight";
    el.textContent = label;
    el.dataset.phase = phase;
    if (live && live.dataset.phase !== phase) {
      live.dataset.phase = phase;
      live.textContent = "Photoperiod: " + phase;
    }
  }

  /* —— mobile nav —— */
  function initNav() {
    var toggle = document.querySelector(".nav-toggle");
    var panel = document.getElementById("site-nav-panel");
    if (!toggle || !panel) return;

    var mq = window.matchMedia(NAV_MQ);

    function isOpen() {
      return panel.classList.contains("is-open");
    }

    function setOpen(open) {
      panel.classList.toggle("is-open", open);
      toggle.setAttribute("aria-expanded", open ? "true" : "false");
      /* Keep closed mobile panel out of the tab order (CSS max-height alone does not). */
      if (mq.matches && !open) {
        panel.setAttribute("inert", "");
      } else {
        panel.removeAttribute("inert");
      }
    }

    function syncForViewport() {
      if (!mq.matches) {
        panel.classList.remove("is-open");
        toggle.setAttribute("aria-expanded", "false");
        panel.removeAttribute("inert");
      } else if (!isOpen()) {
        panel.setAttribute("inert", "");
      }
    }

    toggle.addEventListener("click", function () {
      setOpen(!isOpen());
    });

    panel.querySelectorAll("a").forEach(function (link) {
      link.addEventListener("click", function () {
        setOpen(false);
      });
    });

    document.addEventListener("keydown", function (e) {
      if (e.key === "Escape" && isOpen()) {
        setOpen(false);
        toggle.focus();
      }
    });

    document.addEventListener("click", function (e) {
      if (!mq.matches || !isOpen()) return;
      if (panel.contains(e.target) || toggle.contains(e.target)) return;
      setOpen(false);
    });

    if (typeof mq.addEventListener === "function") {
      mq.addEventListener("change", syncForViewport);
    } else if (typeof mq.addListener === "function") {
      mq.addListener(syncForViewport);
    }
    syncForViewport();
  }

  /* —— scroll spy —— */
  function initScrollSpy() {
    var links = document.querySelectorAll(".site-links a[href^='#']");
    if (!links.length) return;
    var sections = [];
    links.forEach(function (link) {
      var id = link.getAttribute("href").slice(1);
      var sec = document.getElementById(id);
      if (sec) sections.push({ id: id, el: sec, link: link });
    });

    function update() {
      var y = window.scrollY + 120;
      var current = sections[0];
      sections.forEach(function (s) {
        if (s.el.offsetTop <= y) current = s;
      });
      sections.forEach(function (s) {
        s.link.classList.toggle("is-active", s === current);
      });
    }

    window.addEventListener("scroll", update, { passive: true });
    update();
  }

  /* —— reveal on scroll —— */
  function initReveal() {
    var nodes = document.querySelectorAll(".reveal");
    if (!nodes.length) return;
    /* Without is-visible, .reveal stays opacity:0 — must unhide for reduced-motion. */
    if (prefersReducedMotion()) {
      nodes.forEach(function (n) { n.classList.add("is-visible"); });
      return;
    }
    if (!("IntersectionObserver" in window)) {
      nodes.forEach(function (n) { n.classList.add("is-visible"); });
      return;
    }
    var io = new IntersectionObserver(
      function (entries) {
        entries.forEach(function (e) {
          if (e.isIntersecting) {
            e.target.classList.add("is-visible");
            io.unobserve(e.target);
          }
        });
      },
      { rootMargin: "0px 0px -8% 0px", threshold: 0.08 }
    );
    nodes.forEach(function (n) { io.observe(n); });
  }

  /* —— back to top —— */
  function initBackTop() {
    var btn = document.getElementById("back-top");
    if (!btn) return;
    window.addEventListener(
      "scroll",
      function () {
        btn.classList.toggle("is-shown", window.scrollY > 480);
      },
      { passive: true }
    );
    btn.addEventListener("click", function () {
      window.scrollTo({
        top: 0,
        behavior: prefersReducedMotion() ? "auto" : "smooth"
      });
    });
  }

  tickPhotoperiod();
  setInterval(tickPhotoperiod, 1000);
  initNav();
  initScrollSpy();
  initReveal();
  initBackTop();
})();
