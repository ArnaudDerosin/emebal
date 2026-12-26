# Changelog

All notable changes to Emebal are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.2.3] - 2026-12-27

### Fixed

- Translate Screen Area with Claude shows the last piece of text (often a footer at the bottom of the area) as soon as Claude has written it, instead of up to several seconds later.

## [1.2.2] - 2026-12-26

### Fixed

- Translate Screen Area draws text of the same size at the same size: a card's title no longer comes out smaller than the titles next to it, and a title keeps its own size instead of taking the size of the text under it.

## [1.2.1] - 2026-12-26

### Fixed

- Translate Screen Area tells bold from regular text more reliably: a bold title with a g, p or y in it (like "Feature flags") stays bold, and a regular line without them (like "Turn it on for staff first") is no longer shown in bold.

## [1.2.0] - 2026-12-22

### Added

- **⇧⌘2 opens Translate Screen Area** from any app, next to macOS's screenshot shortcuts (⇧⌘3, ⇧⌘4, ⇧⌘5). Choose another combination, or none, with **Screen Area Shortcut** in the menu. It needs no permission.
- Translate Screen Area keeps the look of the text: bold stays bold, underlined stays underlined, and a title right above its text, like a card's title on a slide, keeps its own color and size instead of running into the text under it.

### Changed

- The menu shows the shortcuts next to their commands: ⌘C C for Translate Clipboard, and the Translate Screen Area shortcut.
- Translate Screen Area: pressing Esc on a translation now takes you back to selecting another area, like ✕, instead of closing everything. Press Esc again when you're done.
- In Compose, Tab in the Reply To box moves on to the draft instead of typing a tab, and Shift-Tab in the draft goes back to it.

### Fixed

- Translate Screen Area no longer brings the Compose window to the front when it was behind other windows, where it covered what you wanted to select.
- In Compose, the hint in an empty box disappears as soon as you type Japanese, instead of staying under the text until you press Return.

## [1.1.0] - 2026-12-18

### Added

- Translate Screen Area keeps icons inside the text, such as Notion's page icon before a link, and shows them in the translation, where Claude puts the words they belong to.
- Translate Screen Area keeps inline code as it is, such as `BottomTabNavigator.tsx` on GitHub, and shows it in the translation on the same background.
- Translate Screen Area keeps emoji, and the color of links and other colored words, in the translation.

### Changed

- Translate Screen Area no longer freezes the screen, so you can follow a meeting while you select and read: the translation shows what was in the area when you released, and stays that way. Click ✕ on it to select another area, or press Esc when you're done.

### Fixed

- Translate Screen Area keeps more lists and headings as they are: Markdown lists with "*", numbered lists, bullets and sub-bullets, and headings that mix Latin and Japanese. Part of a long translation is no longer left blank when Claude writes it over several lines.
- Translate Screen Area translates every word of a line that mixes languages, such as 日本語 in "English · 日本語", instead of leaving the line as it was.

## [1.0.1] - 2026-12-17

Emebal is now notarized by Apple: macOS opens it without a security warning, and updates keep its permissions.

### ⚠️ Updating from 1.0.0 or earlier: allow Emebal again

- **This version has a new signature, so ⌘C C won't work until you allow Emebal again, one last time.** After replacing the app, in **System Settings → Privacy & Security**, open **Accessibility**, remove Emebal with **−**, then add it again with **+**. Do the same in **Screen & System Audio Recording** if you use Translate Screen Area.

### Fixed

- Translate Screen Area keeps lists as lists: each bullet or numbered item is translated on its own and keeps its bullet or number, instead of running into the next item.

## [1.0.0] - 2026-12-16

Emebal 1.0: translate anything on your screen, even text you can't select.

![Translate Screen Area: select any part of the screen, a picture, a shared screen or a slide in a meeting, and read the translation in place](https://github.com/ArnaudDerosin/emebal/raw/main/.github/assets/screen-area.gif)

### Added

- **Translate Screen Area:** select an area of the screen and Emebal draws
  the translation over the text, in place, keeping tables and layout. It uses
  Apple (on your Mac, in about a second) or Claude (more natural, a few
  seconds, through your Claude Code), whichever is on in the menu; with both
  on, switch between them on the translation itself, as well as the
  language. Select one area after another, then press Esc when you're done.
  The text is read on your Mac. It needs the Screen Recording permission.

### Fixed

- Words written only in kanji, such as 湿度 and 私用, are no longer detected as
  Chinese when your Mac's languages include Japanese.

## [0.9.0] - 2026-12-12

### Added

- **Translate from other apps:** opening an `emebal://translate?text=…` link
  shows its text's translation, so scripts and editors such as Emacs can use
  Emebal without ⌘C C. Without `text`, Emebal translates the clipboard.
  Thanks to @KAMEDAkyosuke.

## [0.8.1] - 2026-12-04

### Fixed

- The statistics no longer count text already in the language it's
  translated into, like English into English.
- Languages used less than 1% of the time show "<1%" instead of "0%".
- Romaji reads split words correctly: "Ritorai shori" (not "Ri torai"), "sarete
  inai yō desu" (not "sarete i nai you desu").

## [0.8.0] - 2026-12-04

### Added

- **Check for updates:** Emebal checks GitHub once a day for a new version.
  When there is one, a window shows what's new, with **Download** (opens the
  release page), **Remind Me Later** and **Skip This Version**.
  **Check for Updates…** in the menu checks right away, including for a
  skipped version. Emebal only asks GitHub for the latest version: nothing
  about you or your text is sent.

### Changed

- **Clay color:** the Compose button, the switches, the Text Size choice and
  the statistics use the clay color of Emebal's icon. With your Mac's accent
  color set to Multicolor (the default), lists, text selection and focus
  rings are clay instead of blue.
- **Window headers:** Compose and the statistics have the same header as the
  translation panel, with a ✕ at the top right (or Esc) instead of the
  standard window buttons. All windows have the same margins.
- **Language:** the default language to translate into is your Mac's
  language, if Emebal supports it, instead of English. A language you already
  picked is kept.
- **Menu:** Translate Into is removed; change the language in the panel's
  header. Claude's model and Keep Claude Ready are under the Claude switch,
  and hidden when Claude is off. Text Size shows Small, Medium and Large at
  their own sizes.
- **Statistics:** languages are in clay, blue, terracotta and teal, easy to
  tell apart for color-blind readers. Small languages get a slice wide
  enough to see.

### Fixed

- The statistics no longer list a language twice. Simplified and Traditional
  Chinese have their own names, and variants such as English (US) and English
  are counted together.

## [0.7.0] - 2026-12-03

### Added

- **Reply To** in the Compose window: paste a message you received above
  your draft, type what you want to answer in any language, even as rough
  notes, and Claude writes the reply in the message's language, in a tone
  that fits it. For example, answer a Japanese Slack message from notes in
  English.
- **Tone** in the Compose window: Auto, Casual, Friendly, Polite or Formal.
  Auto follows the draft, as before. In Japanese, Polite uses standard
  です／ます and Formal full keigo. With Polish, the wording changes to match
  the tone and the form stays the same.

### Changed

- The Compose window is simpler: what you write is on the left, the result
  on the right, with its format, tone and language in small menus above it.
  Changing one of them writes the result again.
- Compose… in the menu has its own Emebal icon, in the style of Translate
  Clipboard's.
- The Japanese interface no longer puts a space between Japanese and English
  words or numbers (「Claudeを待機させておく」, 「約270 MB」), as Japanese is
  usually written.

### Fixed

- Romaji keeps code and file names as they're written, without a capital
  letter added ("sendEvent", "session.ts"), and reads counters and endings as
  one word: 二回 is "nikai", 42行目 is "42 gyōme", 追加した is "tsuika shita",
  いるので is "iru node".

## [0.6.0] - 2026-12-01

### Added

- **Compose…** in the menu: type rough notes, a list of ideas or a quick
  draft, press Compose (⌘↩), and Claude writes the finished text. Choose the
  format (Auto, Polish, Email, Message or Document) and the language to write
  in, for example a Japanese draft into an English email. Polish only improves
  the wording and keeps your text's form, so a list stays a list. Names,
  numbers and dates are kept, nothing is made up, and missing details become
  placeholders like [name]. The draft stays while Emebal runs, so closing the
  window loses nothing.
- **Statistics:** click the version number at the top of the menu to see your
  translations today, this week and this month, a chart by day, a heatmap of
  the year (and of earlier years), your most used languages, your streak,
  your busiest hour and how much text you've translated. Only the number of
  translations and their languages are saved, on this Mac. Your text is never
  saved, and you can clear the statistics at any time.

### Changed

- The Improve button under the original text is gone: Compose replaces it,
  with more options. To improve your own text, paste it into Compose and
  choose Polish.

### Fixed

- Opening Emebal while it's already running no longer starts a second copy.

## [0.5.0] - 2026-11-16

### Added

- Romaji for Japanese text: when you translate from Japanese, its reading in
  romaji appears under the text, like in Google Translate. For example,
  "東京に行きたいです" reads "Tōkyō ni ikitai desu". For a long text, drag
  the bar above the romaji to see more of it.

### Fixed

- Japanese text with many English words or English quotes, like a code
  comment quoting Apple's documentation or a commit message like "dSYM は
  beta lane で gym の直後に Sentry へ上げる", is now detected as Japanese
  instead of English.
- Words written only in kanji, like 燃料電池, are now detected as Japanese
  when your Mac is set to Japanese, instead of as Chinese.
- The panel no longer ends up partly below the screen or under the Dock when
  it grows after opening.

## [0.4.0] - 2026-10-29

### Added

- **Improve** button under the original text: Claude rewrites your own draft
  more clearly and naturally, in the same language, with code and URLs left as
  they are. It appears in a new row under the original, with Apple's and
  Claude's translations of it, so you can compare them card for card and copy
  the one you want. It uses your Claude plan only when you click it.

### Changed

- The cards side by side in the panel are now all the same height, with their
  Copy buttons aligned at the bottom.

## [0.3.0] - 2026-10-23

### Added

- **Keep Claude Ready** in the menu, off by default. It keeps Claude Code
  started and waiting, which brings Claude's first words from about 1.5 s
  down to about 0.9 s, and the whole translation about 0.8 s sooner. It uses
  about 270 MB of memory while it waits, and none of your Claude plan until
  you translate.

### Changed

- Claude's translation appears as it's written, word by word: the first words
  show in about 1.5 s, or about 0.9 s with Keep Claude Ready (see above).
  Before, nothing showed until the whole translation was done, about 3–4 s,
  more for long texts.
- Claude translations use about 90% fewer tokens of your Claude plan: Emebal
  no longer loads tools, MCP servers or skills it doesn't need to translate.
- Claude keeps the original's line breaks, without adding blank lines.
- One small progress indicator next to each column's title, from the start of
  the translation until it's complete, instead of a spinner in the text.

### Fixed

- A Claude translation that stops responding no longer stays on
  "Translating…": after 60 seconds without any answer, the column says so.
- The Claude usage placeholder no longer glides across the panel when the
  panel changes size.
- Emebal no longer quits when Claude Code exits before reading the text (for
  example an older version rejecting an option).

## [0.2.0] - 2026-10-22

### Added

- Text Size in the menu: Small, Medium or Large text in the translation panel.
- When Claude Code isn't installed or isn't signed in, the Claude column says
  so, with an Install Claude Code… or Open Terminal button.

### Changed

- Larger, easier-to-read text in the translation panel (the new Medium size).
- The shortcut is described as ⌘C C (hold ⌘ and press C twice), which is how
  it's used.
- The menu-bar menu stays open while you change settings, like the Wi-Fi and
  Sound menus, and groups them under Translation, Columns and Panel.
- The Claude plan usage now sits next to the Claude title instead of next to
  the Copy button. It shows right away when the panel opens (the usage from
  the past 5 minutes, or a placeholder until numbers arrive), updates before the
  translation is done with a smooth animation, and hides numbers from a window
  that has already reset.
- Languages are named in Emebal's language, followed by their own name: for
  example "Japanese (日本語)" when Emebal is in English.

### Fixed

- Apple's translation could stay on "Translating…" after changing the target
  language, especially when going back to a language used before.
- Picking the language that's already selected no longer translates the text
  again.
- The panel stays on screen when a long translation makes it grow: it no longer
  slides under the Dock or past the edges. With a single column it's also wider,
  so long translations don't make it as tall.
- Changing the language from the menu bar now translates the open panel's text
  again, as changing it from the panel does.

## [0.1.0] - 2026-10-21

The first release of Emebal: select text anywhere, hold ⌘ and press C twice
(⌘C C), and read it in your language.

### Added

- ⌘C C (hold ⌘, press C twice) in any app opens a floating panel with the
  translation.
- Apple's on-device translation and Claude's translation, side by side, each
  with a Copy button. Either can be turned off.
- Claude translations run through your own Claude Code: no credentials in
  Emebal, and usage counts toward your own Claude plan or API key.
- Claude plan usage under the Claude translation: session and weekly usage,
  and when the session resets.
- The original text in its own column, which can be hidden.
- Automatic source-language detection on your Mac, which ignores code, so
  technical messages full of identifiers are detected correctly.
- Target language picked from the panel header and remembered.
- A resizable panel that fits its content, opens near the cursor, and closes
  when you click outside it (or stays open, if you prefer).
- Translate Clipboard from the menu bar, without the shortcut.
- Open at Login.
- The interface in English and Japanese, following your Mac's language.
- `./scripts/build-app.sh --install` builds Emebal and installs it in
  Applications.

[Unreleased]: https://github.com/ArnaudDerosin/emebal/compare/v1.2.3...HEAD
[1.2.3]: https://github.com/ArnaudDerosin/emebal/releases/tag/v1.2.3
[1.2.2]: https://github.com/ArnaudDerosin/emebal/releases/tag/v1.2.2
[1.2.1]: https://github.com/ArnaudDerosin/emebal/releases/tag/v1.2.1
[1.2.0]: https://github.com/ArnaudDerosin/emebal/releases/tag/v1.2.0
[1.1.0]: https://github.com/ArnaudDerosin/emebal/releases/tag/v1.1.0
[1.0.1]: https://github.com/ArnaudDerosin/emebal/releases/tag/v1.0.1
[1.0.0]: https://github.com/ArnaudDerosin/emebal/releases/tag/v1.0.0
[0.9.0]: https://github.com/ArnaudDerosin/emebal/releases/tag/v0.9.0
[0.8.1]: https://github.com/ArnaudDerosin/emebal/releases/tag/v0.8.1
[0.8.0]: https://github.com/ArnaudDerosin/emebal/releases/tag/v0.8.0
[0.7.0]: https://github.com/ArnaudDerosin/emebal/releases/tag/v0.7.0
[0.6.0]: https://github.com/ArnaudDerosin/emebal/releases/tag/v0.6.0
[0.5.0]: https://github.com/ArnaudDerosin/emebal/releases/tag/v0.5.0
[0.4.0]: https://github.com/ArnaudDerosin/emebal/releases/tag/v0.4.0
[0.3.0]: https://github.com/ArnaudDerosin/emebal/releases/tag/v0.3.0
[0.2.0]: https://github.com/ArnaudDerosin/emebal/releases/tag/v0.2.0
[0.1.0]: https://github.com/ArnaudDerosin/emebal/releases/tag/v0.1.0
