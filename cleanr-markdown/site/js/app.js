import { cleanMarkdown, TRANSFORMS } from "./cleaner.js";

const SAMPLE = [
  "<!-- catatan lama -->",
  "",
  "Judul Lama",
  "==========",
  "",
  "* butir pertama",
  "+ butir kedua",
  "- butir ketiga",
  "",
  "[tautan kosong]() dan ![gambar](gambar.png)",
  "",
  "Kode tidak boleh rusak:",
  "",
  "```js",
  "const nilai  =  1;",
  "```",
  "",
  "Baris dengan spasi ganda di akhir   ",
  "Indentasi\tlewat tab",
  ""
].join("\n");

const store = {
  get(key, fallback) {
    try {
      const raw = localStorage.getItem("be-cleanr-markdown." + key);
      return raw === null ? fallback : JSON.parse(raw);
    } catch {
      return fallback;
    }
  },
  set(key, value) {
    try {
      localStorage.setItem("be-cleanr-markdown." + key, JSON.stringify(value));
    } catch {
      return;
    }
  }
};

const THEME_KEY = "be-cleanr-markdown.theme";
const THEME_MODES = ["light", "dark", "system"];
const darkQuery = window.matchMedia("(prefers-color-scheme: dark)");
const lightQuery = window.matchMedia("(prefers-color-scheme: light)");

function readThemeMode() {
  try {
    const stored = window.localStorage.getItem(THEME_KEY);
    return THEME_MODES.includes(stored) ? stored : "system";
  } catch {
    return "system";
  }
}

function saveThemeMode(mode) {
  try {
    window.localStorage.setItem(THEME_KEY, mode);
  } catch {
    return;
  }
}

function resolveTheme(mode) {
  if (mode === "dark" || mode === "light") {
    return mode;
  }
  return darkQuery.matches && !lightQuery.matches ? "dark" : "light";
}

function applyTheme() {
  const mode = state.themeMode;
  document.documentElement.dataset.theme = resolveTheme(mode);
  document.documentElement.dataset.themeMode = mode;
  document.querySelectorAll("[data-theme-choice]").forEach((node) => {
    node.setAttribute("aria-pressed", node.dataset.themeChoice === mode ? "true" : "false");
  });
}

function watchSystemTheme() {
  const onChange = () => {
    if (state.themeMode === "system") {
      applyTheme();
    }
  };
  darkQuery.addEventListener("change", onChange);
  lightQuery.addEventListener("change", onChange);
}

const state = {
  lang: store.get("lang", null) || (navigator.language || "id").slice(0, 2),
  texts: {},
  timer: null,
  themeMode: readThemeMode()
};

const elements = {
  input: document.getElementById("input-text"),
  output: document.getElementById("output-text"),
  inputCount: document.getElementById("input-count"),
  outputCount: document.getElementById("output-count"),
  optionsList: document.getElementById("options-list"),
  clean: document.getElementById("clean-button"),
  copy: document.getElementById("copy-button"),
  download: document.getElementById("download-button"),
  sample: document.getElementById("sample-button"),
  clear: document.getElementById("clear-button"),
  status: document.getElementById("status"),
  statInput: document.getElementById("stat-input"),
  statOutput: document.getElementById("stat-output"),
  statRemoved: document.getElementById("stat-removed")
};

function translate(key) {
  const path = key.split(".");
  let node = state.texts[state.lang];
  for (const part of path) {
    if (!node) {
      return key;
    }
    node = node[part];
  }
  return typeof node === "string" ? node : key;
}

function applyLanguage() {
  document.documentElement.lang = state.lang;
  document.querySelectorAll("[data-i18n]").forEach((node) => {
    node.textContent = translate(node.dataset.i18n);
  });
  document.querySelectorAll("[data-i18n-placeholder]").forEach((node) => {
    node.setAttribute("placeholder", translate(node.dataset.i18nPlaceholder));
  });
  document.querySelectorAll("[data-lang]").forEach((node) => {
    node.setAttribute("aria-pressed", node.dataset.lang === state.lang ? "true" : "false");
  });
  document.querySelectorAll("[data-i18n-title]").forEach((node) => {
    node.setAttribute("title", translate(node.dataset.i18nTitle));
  });
  document.querySelectorAll("[data-i18n-label]").forEach((node) => {
    node.setAttribute("aria-label", translate(node.dataset.i18nLabel));
  });
  document.querySelectorAll("[data-i18n-aria]").forEach((node) => {
    node.setAttribute("aria-label", translate(node.dataset.i18nAria));
  });
}

async function loadLanguage(lang) {
  if (!state.texts[lang]) {
    const response = await fetch("i18n/" + lang + ".json");
    state.texts[lang] = await response.json();
  }
  state.lang = lang;
  store.set("lang", lang);
  applyLanguage();
}

function buildOptions() {
  const fragment = document.createDocumentFragment();
  for (const transform of TRANSFORMS) {
    const item = document.createElement("li");
    const label = document.createElement("label");
    label.className = "option";

    const check = document.createElement("input");
    check.type = "checkbox";
    check.className = "option-check";
    check.dataset.option = transform.key;
    check.checked = true;
    check.addEventListener("change", scheduleClean);

    const box = document.createElement("span");
    box.className = "option-box";
    box.setAttribute("aria-hidden", "true");

    const text = document.createElement("span");
    text.className = "option-text";
    text.dataset.i18n = "options." + transform.id;

    label.append(check, box, text);
    item.append(label);
    fragment.append(item);
  }
  elements.optionsList.append(fragment);
}

function readOptions() {
  const options = {};
  for (const check of elements.optionsList.querySelectorAll(".option-check")) {
    options[check.dataset.option] = check.checked;
  }
  return options;
}

function runClean() {
  const source = elements.input.value;
  const result = cleanMarkdown(source, readOptions());
  elements.output.value = result.text;
  elements.inputCount.textContent = String(source.length);
  elements.outputCount.textContent = String(result.text.length);
  elements.statInput.textContent = String(source.length);
  elements.statOutput.textContent = String(result.text.length);
  elements.statRemoved.textContent = String(result.removed);
}

function scheduleClean() {
  if (state.timer !== null) {
    clearTimeout(state.timer);
  }
  state.timer = setTimeout(() => {
    state.timer = null;
    runClean();
  }, 250);
}

function showStatus(message, isError) {
  elements.status.textContent = message;
  elements.status.classList.toggle("error", Boolean(isError));
}

async function copyOutput() {
  const value = elements.output.value;
  if (value === "") {
    showStatus(translate("actions.nothingToCopy"), false);
    return;
  }
  try {
    await navigator.clipboard.writeText(value);
    showStatus(translate("actions.copied"), false);
    return;
  } catch {
    elements.output.focus();
    elements.output.select();
  }
  let copied = false;
  try {
    copied = document.execCommand("copy");
  } catch {
    copied = false;
  }
  showStatus(copied ? translate("actions.copied") : translate("actions.copyFailed"), !copied);
}

function downloadOutput() {
  const value = elements.output.value;
  const blob = new Blob([value], { type: "text/markdown;charset=utf-8" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = "cleaned.md";
  document.body.append(link);
  link.click();
  link.remove();
  URL.revokeObjectURL(url);
  showStatus(translate("actions.downloaded"), false);
}

function fillSample() {
  elements.input.value = SAMPLE;
  runClean();
  showStatus(translate("actions.sampleLoaded"), false);
}

function clearAll() {
  elements.input.value = "";
  elements.output.value = "";
  elements.input.focus();
  runClean();
  showStatus(translate("actions.cleared"), false);
}

function bindEvents() {
  elements.input.addEventListener("input", scheduleClean);
  elements.clean.addEventListener("click", () => {
    runClean();
    showStatus(translate("actions.cleaned"), false);
  });
  elements.copy.addEventListener("click", copyOutput);
  elements.download.addEventListener("click", downloadOutput);
  elements.sample.addEventListener("click", fillSample);
  elements.clear.addEventListener("click", clearAll);
  document.querySelectorAll("[data-lang]").forEach((node) => {
    node.addEventListener("click", () => {
      loadLanguage(node.dataset.lang);
    });
  });
  document.querySelectorAll("[data-theme-choice]").forEach((node) => {
    node.addEventListener("click", () => {
      state.themeMode = node.dataset.themeChoice;
      saveThemeMode(state.themeMode);
      applyTheme();
    });
  });
}

async function start() {
  buildOptions();
  bindEvents();
  applyTheme();
  watchSystemTheme();
  const requested = new URLSearchParams(window.location.search).get("lang");
  if (requested === "en" || requested === "id") {
    state.lang = requested;
  }
  await loadLanguage(state.lang === "en" ? "en" : "id");
  runClean();
}

start();
