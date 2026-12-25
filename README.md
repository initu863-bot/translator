# Translator

A small personal macOS menu bar translator for Indonesian and English.

- `App/Sources/TranslatorCore`: rules for lookups, the clipboard, history and dictionary markup, with tests
- `App/Sources/Translator`: the app
- `App/build.sh`: builds and ad hoc signs `Translator.app`. GitHub Actions runs it.

It needs macOS 26 or later on Apple silicon. The Alegreya fonts are under the SIL Open Font License, included beside them.
