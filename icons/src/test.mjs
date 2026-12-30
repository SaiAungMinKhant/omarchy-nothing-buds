// Every device resolves to art that exists. Run: node icons/src/test.mjs
import assert from "node:assert/strict"
import { existsSync, readFileSync } from "node:fs"

const root = new URL("../../", import.meta.url)
const read = f => readFileSync(new URL(f, root), "utf8")
const M = new Function(read("Model.js").replace(".pragma library", "")
  + "\nreturn { DEVICE_ART, DEVICE_BY_MODEL, deviceKind, deviceArt }")()
const glyphs = read("GlyphIcon.qml")

for (const [kind, art] of Object.entries(M.DEVICE_ART)) {
  assert(existsSync(new URL(`icons/${kind}-mask.png`, root)), `${kind} mask`)
  assert.equal(existsSync(new URL(`icons/${kind}-accent.png`, root)), art.accent, `${kind} accent`)
  assert(glyphs.includes(`"${art.glyph}": "M`), `${kind} glyph ${art.glyph}`)
}
// Every noise control and spatial icon the panel names exists.
const used = [...read("Panel.qml").matchAll(/"((?:anc|spatial)-[a-z-]+)"/g)].map(m => m[1])
assert.equal(used.length, 6)
for (const name of used) assert(glyphs.includes(`"${name}": "M`), `glyph ${name}`)
for (const [code, kind] of Object.entries(M.DEVICE_BY_MODEL)) assert(M.DEVICE_ART[kind], code)

const names = {
  "Nothing ear (1)": "ear", "Nothing Ear": "ear", "Nothing Ear (a)": "ear", "Nothing Ear (3a)": "ear",
  "Ear (stick)": "ear-stick", "Nothing Ear (open)": "ear-open",
  "CMF Buds": "cmf-buds", "CMF Buds Pro 2": "cmf-buds", "CMF Buds Neo": "cmf-buds",
  "CMF Clip Pro": "cmf-clip", "CMF Neckband Pro": "cmf-neckband",
  "Nothing Headphone (1)": "headphone", "Nothing Headphone (a)": "headphone-a",
  "CMF Headphone Pro": "cmf-headphone", "Earbuds": "ear", "": "ear"
}
for (const [name, kind] of Object.entries(names)) assert.equal(M.deviceKind("", name, null), kind, name)

assert.equal(M.deviceKind("B179", "Nothing Ear (open)", null), "cmf-buds", "the model code beats the name")
assert.equal(M.deviceKind("UNKNOWN", "CMF Headphone Pro", { single: 80 }), "cmf-headphone")
assert.equal(M.deviceKind("UNKNOWN", "renamed", { single: 80 }), "headphone", "a lone battery is over-ear")
assert.equal(M.deviceKind("UNKNOWN", "renamed", { left: 80, right: 80, single: null }), "ear")
console.log("device art: all passed")
