.pragma library

// earctl reads report the long serde name; the setter takes the short form.
var LEVELS = {
  "off":                            { mode: "off",    strength: "",         label: "ANC off" },
  "transparency":                   { mode: "trans",  strength: "",         label: "Transparency" },
  "noise_cancellation_low":         { mode: "anc",    strength: "nc-low",   label: "ANC low" },
  "noise_cancellation_mid":         { mode: "anc",    strength: "nc-mid",   label: "ANC mid" },
  "noise_cancellation_high":        { mode: "anc",    strength: "nc-high",  label: "ANC high" },
  "noise_cancellation_adaptive":    { mode: "anc",    strength: "adaptive", label: "ANC adaptive" }
}

function level(anc) {
  return LEVELS[String(anc || "")] || { mode: "", strength: "", label: "Unknown" }
}

// Setter form back to the reported name, for showing a pending choice.
function longOf(short) {
  for (var k in LEVELS) if (k === short || LEVELS[k].strength === short) return k
  return ""
}

function modeOf(anc)     { return level(anc).mode }
function strengthOf(anc) { return level(anc).strength }
function labelOf(anc)    { return level(anc).label }

// Bar glyph: three distinct silhouettes so the mode reads without colour.
function glyph(connected, anc) {
  if (!connected) return "󰋋"
  var m = modeOf(anc)
  if (m === "trans") return "󰟅"   // ear-hearing: ambient passes through
  if (m === "anc") return "󰟇"     // ear-hearing-off: outside noise blocked
  return "󰋋"                      // headphones: no processing
}

// Lowest of the two buds, or the one over-ear battery; the case is often absent.
function lowestBattery(state) {
  if (!state || state.connected !== true) return -1
  var vals = []
  if (typeof state.left === "number") vals.push(state.left)
  if (typeof state.right === "number") vals.push(state.right)
  if (typeof state.single === "number") vals.push(state.single)
  return vals.length > 0 ? Math.min.apply(null, vals) : -1
}

function batteryText(value) {
  return typeof value === "number" ? value + "%" : "—"
}

function summary(state) {
  if (!state || state.connected !== true) return "Disconnected"
  var parts = [labelOf(state.anc)]
  var low = lowestBattery(state)
  if (low >= 0) parts.push(low + "%")
  if (state.charging === true) parts.push("charging")
  return parts.join(" · ")
}

// Art per silhouette. The panel draws icons/<kind>-mask.png plus, for devices
// with red on them, icons/<kind>-accent.png; the bar draws `glyph`, a
// PhosphorIcon key.
var DEVICE_ART = {
  "ear":           { glyph: "device-ear",            accent: true },
  "ear-stick":     { glyph: "device-ear-stick",      accent: true },
  "ear-open":      { glyph: "device-ear-open",       accent: true },
  "cmf-buds":      { glyph: "device-cmf-buds",       accent: false },
  "cmf-clip":      { glyph: "device-cmf-clip",       accent: false },
  "cmf-neckband":  { glyph: "device-cmf-neckband",   accent: false },
  "headphone":     { glyph: "device-headphone",      accent: true },
  "headphone-a":   { glyph: "device-headphone",      accent: true },
  "cmf-headphone": { glyph: "device-cmf-headphone",  accent: false }
}

// Codes earctl does not resolve yet are here too, from BudsLink's device list.
var DEVICE_BY_MODEL = {
  "B181": "ear",            // Ear (1)
  "B155": "ear",            // Ear (2)
  "B171": "ear",            // Ear
  "B162": "ear",            // Ear (a)
  "B183": "ear",            // Ear (a)
  "B173": "ear",            // Ear (3)
  "B190": "ear",            // Ear (3a)
  "B157": "ear-stick",      // Ear (stick)
  "B174": "ear-open",       // Ear (open)
  "B163": "cmf-buds",       // CMF Buds Pro
  "B168": "cmf-buds",       // CMF Buds
  "B172": "cmf-buds",       // CMF Buds Pro 2
  "B187": "cmf-buds",       // CMF Buds Pro 2
  "B179": "cmf-buds",       // CMF Buds 2
  "B184": "cmf-buds",       // CMF Buds 2 Plus
  "B185": "cmf-buds",       // CMF Buds 2a
  "B193": "cmf-buds",       // CMF Buds Neo
  "B164": "cmf-neckband",   // CMF Neckband Pro
  "B170": "headphone",      // Headphone (1)
  "B186": "headphone-a",    // Headphone (a)
  "B198": "headphone-a",    // Headphone (a)
  "B175": "cmf-headphone"   // CMF Headphone Pro
}

// First match wins, so the narrower names come first.
var DEVICE_BY_NAME = [
  [/headphone \(a\)/i,              "headphone-a"],
  [/cmf headphone|headphone pro/i,  "cmf-headphone"],
  [/headphone/i,                    "headphone"],
  [/neckband/i,                     "cmf-neckband"],
  [/\bclip\b/i,                     "cmf-clip"],
  [/ear \(?stick/i,                 "ear-stick"],
  [/ear \(?open/i,                  "ear-open"],
  [/\bcmf\b|\bbuds\b/i,            "cmf-buds"],
  [/\bear\b/i,                      "ear"]
]

// Key into DEVICE_ART. The model code is only known while connected, so the
// Bluetooth name decides the rest of the time. A lone battery means over-ear.
function deviceKind(modelBase, name, state) {
  var kind = DEVICE_BY_MODEL[String(modelBase || "").toUpperCase()]
  if (kind) return kind
  for (var i = 0; i < DEVICE_BY_NAME.length; i++)
    if (DEVICE_BY_NAME[i][0].test(String(name || ""))) return DEVICE_BY_NAME[i][1]
  return state && typeof state.single === "number" ? "headphone" : "ear"
}

function deviceArt(kind) { return DEVICE_ART[kind] || DEVICE_ART["ear"] }
