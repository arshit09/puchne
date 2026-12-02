/**
 * ============================================================
 *  Puchne — Welcome Page
 * ============================================================
 *
 *  Opened once, on a fresh install (see onInstalled in
 *  scripts/background.js). It gets a new user to a first answer
 *  in two clicks:
 *
 *    1. Pick tools, then one "Allow" for all of them. This page
 *       is an extension page, so it can call
 *       chrome.permissions.request itself, and servicesPatterns
 *       folds every pick into a single Chrome prompt.
 *    2. "Try it" sends a ready-made prompt. If access is still
 *       missing, the same click asks for it first.
 *
 *  Then it shows how to keep Puchne close: pinning, the two
 *  shortcuts and the right-click menu.
 *
 *  Chip picks write enabledServices straight away when that
 *  needs no new access: turning a tool off, or on again when it
 *  is already allowed. Turning on a tool that isn't allowed yet
 *  waits for the grant; handleAccessGranted then enables it.
 * ============================================================
 */

// Same list as the worker's getSettings defaults, for a profile whose
// settings haven't been written yet.
const DEFAULT_SERVICE_IDS = ["chatgpt", "claude", "gemini", "deepseek"];

const chipsEl = document.getElementById("serviceChips");
const stepAccess = document.getElementById("stepAccess");
const stepTry = document.getElementById("stepTry");
const allowBtn = document.getElementById("allowBtn");
const accessStatus = document.getElementById("accessStatus");
const tryText = document.getElementById("tryText");
const promptEl = document.getElementById("tryPrompt");
const tryBtn = document.getElementById("tryBtn");
const tryStatus = document.getElementById("tryStatus");
const pinStatus = document.getElementById("pinStatus");

let services = [];            // every tool Puchne knows, built-in and custom
let selected = new Set();     // ids picked on this page
let grantedIds = new Set();   // ids Chrome has allowed
let gridView = true;
let busy = false;             // a permission prompt or a send is in flight

document.addEventListener("DOMContentLoaded", async () => {
  const stored = await chrome.storage.sync.get("settings");
  const settings = stored.settings || {};
  applyTheme(document.documentElement, settings.theme);
  watchSystemTheme(() => {
    if (document.documentElement.dataset.themePref !== "system") return;
    applyTheme(document.documentElement, "system");
    renderChips(); // ChatGPT and Grok swap to their light artwork
  });
  gridView = settings.gridView !== false;

  services = await fetchServices();
  const enabled = settings.enabledServices || DEFAULT_SERVICE_IDS;
  selected = new Set(enabled.filter((id) => byId(id)));
  await refreshGranted();

  render();
  showShortcuts();
  watchPinned();
  document.body.classList.add("ready");
});

// Access can change elsewhere while this page is open: the settings page,
// the access window, or chrome://extensions.
chrome.permissions.onAdded.addListener(() => refreshGranted().then(render));
chrome.permissions.onRemoved.addListener(() => refreshGranted().then(render));

function fetchServices() {
  return new Promise((resolve) => {
    chrome.runtime.sendMessage({ action: "getServices" }, (res) => {
      if (chrome.runtime.lastError) { resolve([]); return; }
      resolve(res?.services || []);
    });
  });
}

function byId(id) {
  return services.find((s) => s.id === id);
}

async function refreshGranted() {
  const origins = await readGrantedOrigins();
  grantedIds = new Set(services.filter((s) => isServiceGranted(s, origins)).map((s) => s.id));
}

/** Picked tools that still need Chrome's permission, in display order. */
function neededIds() {
  return services.filter((s) => selected.has(s.id) && !grantedIds.has(s.id)).map((s) => s.id);
}

// ── Rendering ────────────────────────────────────────────────

function render() {
  renderChips();
  renderAccess();
  renderTry();
}

function renderChips() {
  const isDark = document.documentElement.dataset.theme === "dark";
  chipsEl.innerHTML = "";

  services.forEach((service) => {
    const icon = (isDark && service.iconPathDark) ? service.iconPathDark : service.iconPath;
    const chip = document.createElement("button");
    chip.type = "button";
    chip.className = "chip";
    chip.classList.toggle("is-granted", grantedIds.has(service.id));
    chip.setAttribute("aria-pressed", String(selected.has(service.id)));
    chip.innerHTML = `<img src="../${icon}" alt="" /><span class="chip-name"></span><span class="granted">✓ allowed</span>`;
    chip.querySelector(".chip-name").textContent = service.name;
    chip.addEventListener("click", () => toggleService(service.id));
    chipsEl.appendChild(chip);
  });
}

function renderAccess() {
  const needed = neededIds();
  const allSet = selected.size > 0 && needed.length === 0;
  stepAccess.classList.toggle("done", allSet);
  allowBtn.classList.toggle("hidden", allSet);
  allowBtn.disabled = busy || selected.size === 0;

  if (selected.size === 0) {
    allowBtn.textContent = "Allow";
    setStatus(accessStatus, "Pick at least one tool.");
  } else if (allSet) {
    setStatus(accessStatus, "✓ All set. Puchne can use the tools you picked.", "ok");
  } else {
    allowBtn.textContent = needed.length === 1
      ? `Allow ${byId(needed[0]).name}`
      : `Allow these ${needed.length} tools`;
    if (!accessStatus.classList.contains("error")) setStatus(accessStatus, "");
  }
}

function renderTry() {
  const needed = neededIds();
  tryBtn.disabled = busy || selected.size === 0 || !promptEl.value.trim();

  const where = gridView
    ? "the answers open side by side in one tab"
    : "each tool opens in its own tab";
  tryText.textContent = needed.length > 0
    ? `It goes to every tool you picked, and ${where}. Chrome will ask for access first.`
    : `It goes to every tool you picked, and ${where}.`;
}

function setStatus(el, text, kind) {
  el.textContent = text;
  el.classList.toggle("ok", kind === "ok");
  el.classList.toggle("error", kind === "error");
}

// ── Picking tools ────────────────────────────────────────────

function toggleService(id) {
  if (busy) return;
  if (selected.has(id)) {
    selected.delete(id);
    updateEnabled((enabled) => enabled.delete(id));
  } else {
    selected.add(id);
    // An allowed tool can go straight back on; one that isn't allowed is
    // enabled by handleAccessGranted once Chrome says yes.
    if (grantedIds.has(id)) updateEnabled((enabled) => enabled.add(id));
  }
  setStatus(accessStatus, "");
  render();
}

// Read-modify-write of the synced settings, one at a time, so quick clicks
// on several chips can't overwrite each other.
let settingsWrite = Promise.resolve();

function updateEnabled(change) {
  settingsWrite = settingsWrite
    .then(async () => {
      const stored = await chrome.storage.sync.get("settings");
      const settings = stored.settings || {};
      const enabled = new Set(settings.enabledServices || DEFAULT_SERVICE_IDS);
      change(enabled);
      await chrome.storage.sync.set({ settings: { ...settings, enabledServices: [...enabled] } });
    })
    .catch((err) => console.warn("[Puchne] Saving the picked tools failed:", err));
  return settingsWrite;
}

// ── Access ───────────────────────────────────────────────────

allowBtn.addEventListener("click", () => {
  const ids = neededIds();
  if (ids.length === 0) return;
  requestAccess(ids, () => {});
});

/**
 * Asks Chrome for every site the given tools need, in one prompt, then tells
 * the worker so it registers the content scripts and enables the tools.
 *
 * Must be called straight from a click handler: chrome.permissions.request
 * only works inside a live user gesture, so nothing may be awaited first.
 * @param {string[]} ids
 * @param {() => void} onGranted
 */
function requestAccess(ids, onGranted) {
  const origins = servicesPatterns(ids.map(byId).filter(Boolean));
  if (origins.length === 0) return;

  busy = true;
  setStatus(accessStatus, "");
  render();

  chrome.permissions.request({ origins }, (granted) => {
    const error = chrome.runtime.lastError;
    if (error || !granted) {
      busy = false;
      setStatus(
        accessStatus,
        error ? error.message : "Access wasn't allowed, so Puchne can't use those tools yet.",
        "error"
      );
      render();
      return;
    }

    chrome.runtime.sendMessage({ action: "accessGranted", serviceIds: ids }, () => {
      void chrome.runtime.lastError;
      ids.forEach((id) => grantedIds.add(id));
      busy = false;
      render();
      onGranted();
    });
  });
}

// ── First send ───────────────────────────────────────────────

promptEl.addEventListener("input", renderTry);

tryBtn.addEventListener("click", () => {
  const query = promptEl.value.trim();
  if (!query || selected.size === 0) return;

  const ids = services.filter((s) => selected.has(s.id)).map((s) => s.id);
  const needed = neededIds();
  if (needed.length > 0) {
    // Same click: the permission prompt first, then the send.
    requestAccess(needed, () => send(query, ids));
    return;
  }
  send(query, ids);
});

function send(query, ids) {
  busy = true;
  renderTry();

  chrome.runtime.sendMessage({ action: "multicast", query, ids }, (res) => {
    busy = false;
    renderTry();
    if (chrome.runtime.lastError || !res?.ok) {
      setStatus(tryStatus, "That didn't go through. Try again, or use the toolbar icon.", "error");
      return;
    }
    stepTry.classList.add("done");
    setStatus(
      tryStatus,
      gridView ? "✓ Sent. Your answers are opening in a new tab." : "✓ Sent. Each tool is opening in its own tab.",
      "ok"
    );
  });
}

// ── Keeping it close ─────────────────────────────────────────

/** Shows the shortcuts actually set, which differ if the user changed them. */
async function showShortcuts() {
  let commands = [];
  try {
    commands = await chrome.commands.getAll();
  } catch {
    return; // keep the defaults written in the page
  }
  const openKey = commands.find((c) => c.name === "_execute_action")?.shortcut;
  const askKey = commands.find((c) => c.name === "ask-selection")?.shortcut;

  // A shortcut another extension already holds comes back empty.
  if (openKey) {
    document.getElementById("openKey").textContent = openKey;
  } else {
    document.getElementById("openTip").textContent =
      "Click Puchne's toolbar icon, or set a shortcut for it under Change shortcuts.";
  }
  if (askKey) {
    document.getElementById("askKey").textContent = askKey;
  } else {
    document.getElementById("askTip").innerHTML =
      "Select text, right-click and choose <strong>Ask Puchne</strong>. A shortcut for it can be set under Change shortcuts.";
  }
}

/** Ticks the pin tip once Puchne is on the toolbar. */
function watchPinned() {
  if (!chrome.action?.getUserSettings) return; // Chrome < 91

  const show = (userSettings) => {
    pinStatus.classList.toggle("hidden", !userSettings?.isOnToolbar);
  };
  const check = () => chrome.action.getUserSettings().then(show, () => {});

  check();
  // Chrome 130+ reports the change; older versions are re-checked when the
  // user comes back to the page.
  chrome.action.onUserSettingsChanged?.addListener(show);
  window.addEventListener("focus", check);
}

document.getElementById("shortcutsBtn").addEventListener("click", () => {
  // chrome:// pages can't be linked to from a page, only opened as a tab.
  chrome.tabs.create({ url: "chrome://extensions/shortcuts" });
});

document.getElementById("settingsBtn").addEventListener("click", () => {
  chrome.runtime.sendMessage({ action: "openOptions" }, () => void chrome.runtime.lastError);
});
