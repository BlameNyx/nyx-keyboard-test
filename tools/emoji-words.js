// Writes Keyboard/EmojiWords.txt, the names and keywords that emoji search looks in.
// npm i cldr-annotations-full@49.1.0 cldr-annotations-derived-full@49.1.0, then: node tools/emoji-words.js
const fs = require('fs')
const load = lang => ({
  ...require(`cldr-annotations-derived-full/annotationsDerived/${lang}/annotations.json`).annotationsDerived.annotations,
  ...require(`cldr-annotations-full/annotations/${lang}/annotations.json`).annotations.annotations,
})
const words = [load('en'), load('he')]
const swift = fs.readFileSync('Keyboard/Emoji.swift', 'utf8')
const all = [...swift.matchAll(/split\("([^"]*)"\)/g)].flatMap(m => m[1].split(' '))
const lines = all.map(emoji => emoji + '\t' + words.map(lang => {
  const { tts = [], default: more = [] } = lang[emoji.replace(/\uFE0F/g, '')] ?? {}
  const name = tts[0] ?? '', seen = new Set([name, ...more].map(word => word.toLowerCase().replace(/[#|\t]/g, '')))
  return '#' + [...seen].join('|')
}).join('') + '#')
fs.writeFileSync('Keyboard/EmojiWords.txt', [
  '// Names and keywords from Unicode CLDR 49.1. Copyright © 1991-2026 Unicode, Inc. Unicode License v3, https://www.unicode.org/license.txt',
  ...lines].join('\n') + '\n')
