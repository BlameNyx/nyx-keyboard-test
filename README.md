# Keyboard Test

A throwaway iPhone app that answers one question: after a signing service signs it, can a custom keyboard and its app still share data?

Its keys have the size and layout of the iPhone's own keyboard, in Hebrew and English, to try the feel in the same install.

The app writes a number to a shared App Group folder. The keyboard reads it and writes it back. Both show what the signing left them, so a "no" explains itself.

Apple only lets a keyboard write to that folder with Allow Full Access on. With it off, reading should still work.

Actions → Build → Run workflow leaves `KeyboardTest.ipa` in the `dev` release.
