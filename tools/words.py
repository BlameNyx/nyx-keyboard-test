#!/usr/bin/env python3
"""Makes Keyboard/Words/en.words and he.words, which are committed: run it again only to change them.
pip install wordfreq==3.1.1 spylls, and unpack dictionary-en 4.0.0 from npm: tools/words.py <that folder>/index

A file is a list of words in the order of their codes. Each word: how many letters it shares with the one before it,
how many more follow, how common it is (Zipf scale x 25), what is special about it, and those letters as codes.
"""
import re, sys
from multiprocessing import Pool
from pathlib import Path
from spylls.hunspell import Dictionary
from wordfreq import get_frequency_dict, zipf_frequency

CODES = {'en': "abcdefghijklmnopqrstuvwxyz'", 'he': "אבגדהוזחטיךכלםמןנסעףפץצקרשת'\""}
SHAPE = {'en': r"[a-z]+('[a-z]+)*", 'he': "[א-ת]+(['\"][א-ת]+)*'?"}
CAPITAL, CAPITALS, SURE, NEVER = 1, 2, 4, 8 # the same numbers are in Lexicon.swift
SHOUTED = set('tv usa uk eu fbi cia nasa dvd gps pdf usb atm dna hiv nba nfl ceo html'.split())
# Typed as they are they stay, but the keyboard never comes up with them itself.
SLURS = re.compile(r'(nigg|fagg|kike|spic$|spics$|chink|tranny|trannies|retard|wetback|gook)')

dictionary = Dictionary.from_files(sys.argv[1])

def judge(word):
    """For English a spelling dictionary says what's right, and which words want a capital."""
    if dictionary.lookup(word): return SURE
    if word in SHOUTED: return SURE | CAPITALS
    if dictionary.lookup(word.capitalize()): return SURE | CAPITAL
    return 0 # also for what's only right in capitals: REALY is something, but nobody means it

def write(language):
    codes = {letter: i + 1 for i, letter in enumerate(CODES[language])}
    words = {}
    for raw in get_frequency_dict(language, 'best'):
        word = raw.replace('״', '"').replace('׳', "'").replace('’', "'")
        if re.fullmatch(SHAPE[language], word) and len(word) <= 24:
            words[word] = max(words.get(word, 0), zipf_frequency(raw, language))
    if language == 'en':
        for letter in 'bcdefghjklmnopqrstuvwxyz': words.pop(letter, None)
        with Pool() as pool: flags = dict(zip(words, pool.map(judge, words, 500)))
        flags['i'] = SURE | CAPITAL
        for word in words:
            if word.startswith("i'"): flags[word] = SURE | CAPITAL
            if SLURS.search(word): flags[word] |= NEVER
        kept = {w for w in words if words[w] >= 1.8 or flags[w] & SURE}
    else:
        flags = {w: SURE if words[w] >= 3 else 0 for w in words}
        kept = {w for w in words if words[w] >= 2}
    out, before = bytearray(), b''
    for code, word in sorted((bytes(codes[c] for c in w), w) for w in kept):
        shared = next((i for i, (a, b) in enumerate(zip(code, before)) if a != b), min(len(code), len(before)))
        out += bytes([shared, len(code) - shared, min(round(words[word] * 25), 255), flags[word]]) + code[shared:]
        before = code
    path = Path(__file__).parent.parent / f'Keyboard/Words/{language}.words'
    path.write_bytes(out)
    print(path.name, len(kept), 'words', len(out), 'bytes')

if __name__ == '__main__':
    for language in sys.argv[2:] or CODES: write(language)
