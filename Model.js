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

// Adaptive icon kind: "headphone" for over-ear models (e.g. Nothing Headphone (1)),
// "ear" for in-ear stem earbuds (e.g. Nothing Ear (3), CMF Buds).
function deviceType(modelBase, deviceName, state) {
  var base = String(modelBase || "").toUpperCase()
  if (base === "B170") return "headphone"
  if (base !== "" && base !== "UNKNOWN") return "ear"

  if (state && state.connected === true) {
    if (typeof state.single === "number"
        && typeof state.left !== "number"
        && typeof state.right !== "number") {
      return "headphone"
    }
    if (typeof state.left === "number" || typeof state.right === "number") {
      return "ear"
    }
  }

  var name = String(deviceName || "")
  if (/headphone|earphone|over[- ]?ear/i.test(name)) return "headphone"
  if (/\bear\b|\bbuds?\b|ear\s*\(|stick/i.test(name)) return "ear"

  return "ear"
}
