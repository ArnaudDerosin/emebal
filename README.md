<p align="center">
  <img src=".github/assets/banner.png" alt="Emebal: Select. ⌘C ⌘C. Understood." width="100%">
</p>

<p align="center">
  <strong>Select any text, hold ⌘ and press C twice, and read it in your language.</strong>
</p>

<p align="center">
  <a href="https://github.com/ArnaudDerosin/emebal/releases/latest"><img src="https://img.shields.io/github/v/release/ArnaudDerosin/emebal?color=8C4F2B" alt="Latest release"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-000000?logo=apple&logoColor=white" alt="macOS 15+">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-B5713F" alt="MIT License"></a>
  <img src="https://img.shields.io/badge/status-stable-D9BF94" alt="Status: stable">
</p>

<p align="center">
  <strong>English</strong> · <a href="README.ja.md">日本語</a>
</p>

<p align="center">
  <a href="#in-action">In action</a> ·
  <a href="#features">Features</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#getting-started">Getting started</a> ·
  <a href="#why-emebal">Why “Emebal”?</a>
</p>

---

Emebal is a minimal, fast translator that lives in your Mac's menu bar. Select
text in any app, hold **⌘** and press **C** twice (**⌘C C**): a clean panel
opens right where you are, with an **instant** translation from Apple and a **natural** one from
Claude, side by side.

No window to switch to, no pasting into a website. Select, press, read. Even
a Japanese code review full of English is detected as Japanese, and function
names and file paths stay as they are.

<p align="center">
  <img src=".github/assets/screenshot.png" alt="Emebal translating a Japanese code-review comment into English: the original text, Apple's translation and Claude's translation side by side" width="800">
</p>

## In action

Select text in any app, hold ⌘ and press C twice. Everything happens in one
small panel, right where you're working.

<table>
  <tr>
    <td width="50%" valign="top">
      <img src=".github/assets/side-by-side.gif" alt="A casual Japanese message translated into English: Apple's translation appears at once, then Claude's" /><br />
      <b>Translate side by side</b><br />
      Apple's on-device translation appears at once, and Claude's natural one streams in next to it, in the original tone.
    </td>
    <td width="50%" valign="top">
      <img src=".github/assets/both-directions.gif" alt="An English code review translated into Japanese: Apple's literal translation next to Claude's natural one" /><br />
      <b>Any direction</b><br />
      Translate into the language you read best. Where a word-for-word translation stumbles, Claude writes it the way a colleague would.
    </td>
  </tr>
  <tr>
    <td colspan="2" valign="top">
      <img src=".github/assets/screen-area.gif" alt="Translate Screen Area: choosing it in the menu, selecting part of the screen, then Apple's translation drawn over the text in place, Claude's, and the original again" /><br />
      <b>Translate any part of the screen</b><br />
      Choose Translate Screen Area… in the menu and drag over any text, even text you can't select. The translation is drawn in place, over the original, keeping the layout. Switch between Apple and Claude, or show the original, from the bar under it.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <img src=".github/assets/compose-tone.gif" alt="Compose turning the same rough draft into a casual message, then a formal one" /><br />
      <b>One draft, any tone</b><br />
      Choose Compose… in the menu, jot down a rough draft and pick a tone, from Casual to Formal. Switch tones and Claude rewrites it on the spot.
    </td>
    <td width="50%" valign="top">
      <img src=".github/assets/compose-reply.gif" alt="Compose replying to a Japanese message from notes written in English: Claude writes a polite reply in Japanese" /><br />
      <b>Reply in their language</b><br />
      Paste the message you got and type your answer in your own language. Claude replies in theirs, in a tone that fits.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <img src=".github/assets/stats.png" alt="The statistics window: translations today, this week and in all, activity, the past year, languages and fun facts" /><br />
      <b>Your statistics</b><br />
      Click the version number in the menu to see how much you translate, and in which languages. Only the number of translations and their languages are kept, on your Mac, never your text.
    </td>
    <td width="50%" valign="top">
      <img src=".github/assets/settings.png" alt="Emebal's menu: the Original, Apple Translation and Claude switches, Claude's model and Keep Claude Ready under Claude, text size and more" /><br />
      <b>Make it yours</b><br />
      Pick the columns to show, the Claude model and the text size, all from the menu bar.
    </td>
  </tr>
</table>

## Features

- **Instant.** Apple's on-device translation appears right away, offline and
  free.
- **Natural.** Claude's translation follows: fluent, in the original tone, with
  code, file paths and URLs left untouched.
- **Fast.** Claude's translation appears as it's written, with the first words
  in about 1.5 s. Turn on **Keep Claude Ready** and they appear in about 0.7 s
  (it keeps Claude Code started, using about 270 MB of memory).
- **Compose.** Choose **Compose…** in the menu, type rough notes, a list of
  ideas or a quick draft, and press **Compose** (⌘↩): Claude writes the
  finished text. Pick the format (Auto, Email, Message, Document) and the
  language to write in, for example a Japanese draft into an English email.
  Or choose Polish to only improve the wording and keep your text's form.
  Choose a tone (Casual, Friendly, Polite, Formal), or leave it on Auto to
  follow the draft.
- **Reply.** In Compose, paste a message in the box above your draft: type
  what you want to answer, in any language, and Claude writes the reply in the message's language, in a tone that fits
  it. For example, answer a Japanese Slack message from notes in English.
  Names, numbers and dates are kept, and nothing is made up: missing details
  become placeholders like [name].
- **Translate Screen Area.** Press ⇧⌘2 in any app, or choose
  **Translate Screen Area…** in the menu, and drag over any part of the screen, even text you can't select, such as
  an image or a table in a shared screen: the translation is drawn over the
  text, in place, keeping the layout. It uses Apple or Claude, whichever is
  on in the menu (with both on, switch on the translation itself). The screen
  never freezes, so you can follow a meeting: the translation shows what was
  in the area when you released, and stays that way. Click ✕ on it or press
  Esc to select another area, and press Esc again when you're done. Change
  or turn off the shortcut with **Screen Area Shortcut** in the menu.
- **Romaji.** Japanese originals show their reading in romaji underneath,
  like Google Translate ("Tōkyō ni ikitai desu"), worked out on your Mac.
- **Out of the way.** A quiet panel near the cursor that closes when you click
  elsewhere. No Dock icon, no main window.
- **Automatic.** The source language is detected on your Mac, even in technical
  messages full of code: Japanese stays Japanese.
- **Yours to adjust.** The target language, your Mac's to start with, in the
  panel; text size, the columns to show (original, Apple, Claude) and the
  Claude model in a simple menu.
- **Your Claude usage at a glance.** Session and weekly usage, and when the
  session resets.
- **Statistics.** Click the version number at the top of the menu to see
  your translations: totals, a chart by day, a year of activity, your
  languages, your streak and more. Only the number of translations and their
  languages are saved, on this Mac. Your text is never saved.
- **In English and Japanese**, following your Mac's language. Also: Translate
  Clipboard from the menu bar, and Open at Login.

## How it works

| | Apple Translation | Claude |
|---|---|---|
| Speed | Instant | First words in about 1.5 s (0.7 s with Keep Claude Ready) |
| Runs | On your Mac, offline | Through your own Claude Code |
| Cost | Free | Counts toward your own Claude account |
| Style | More literal | Natural, keeps the tone, leaves code untouched |

- **Apple Translation** is built into macOS, on-device and free. Languages may
  need to be downloaded once in System Settings.
- **Claude** translations run [Claude Code](https://claude.com/claude-code),
  Anthropic's `claude` command-line tool, installed on your Mac (not the Claude
  desktop app). Emebal never sees your credentials: Claude Code uses your own
  sign-in, and usage counts toward your own Claude plan. Claude keeps the
  original tone and leaves code, identifiers, file paths and URLs as they are,
  which makes it handy for code reviews and technical discussions.

## Getting started

### Requirements

- macOS 15 or later
- Xcode 16 or later (Swift 6), to build from source
- For Claude translations (optional): [Claude Code](https://claude.com/claude-code),
  the `claude` command-line tool (not the Claude desktop app), installed and
  signed in to your Claude account (see below)

### Set up Claude (optional)

Apple Translation works out of the box. For Claude translations, install
[Claude Code](https://claude.com/claude-code) and sign in once with your Claude
account. No API key needed.

<details>
<summary>Show setup steps</summary>

<br>

1. Install Claude Code:

   ```sh
   curl -fsSL https://claude.ai/install.sh | bash
   ```

   Other ways to install (Homebrew, npm) are in the
   [Claude Code docs](https://code.claude.com/docs/en/setup).

2. Run `claude` in a terminal and sign in with your Claude account. (If you
   pay per use through the Anthropic Console instead of a subscription, an API
   key works too.)

3. Check that it works:

   ```sh
   claude -p "Say hello"
   ```

That's all: Emebal finds `claude` on its own and uses your sign-in. It never
sees your credentials, and usage counts toward your own Claude plan. If Claude
Code is missing or signed out, the Claude column says so, with a button to fix
it, and Apple's translation keeps working. You can also turn Claude off in the
menu.

</details>

### Install

**Download:** get `Emebal-x.y.z.zip` from the
[latest release](https://github.com/ArnaudDerosin/emebal/releases/latest),
unzip it and move **Emebal** to Applications. Emebal is notarized by Apple, so
macOS opens it without a security warning. Updates keep its permissions, except
when coming from 1.0.0 or earlier: one last time, in
**System Settings → Privacy & Security**, under **Accessibility** and
**Screen & System Audio Recording**, remove Emebal with **−** and allow it
again.

**Updates:** once a day, Emebal asks GitHub whether a newer release is out
and, if so, shows what's new, with **Download**, **Remind Me Later** and
**Skip This Version**. A skipped version isn't offered again, unless you
choose **Check for Updates…** in the menu. Only a request for the latest
release goes to GitHub, nothing about you or your text.

**Or build from source:**

```sh
git clone https://github.com/ArnaudDerosin/emebal.git
cd emebal
./scripts/build-app.sh --install
```

This builds Emebal, moves it to `/Applications` and opens it. Emebal lives in
the menu bar (the speech-bubble icon), not in the Dock. To have it start
automatically, turn on **Open at Login** in its menu.

To update, pull the latest changes and run the same command again. Then, in
**System Settings → Privacy & Security → Accessibility**, remove Emebal with
**−** and allow it again: each build from source has a new signature, so macOS
doesn't apply the old permission to it, even though the switch still shows on.

To work on the code, open the folder in Xcode (`open Package.swift`) or run
`swift build`. `./scripts/build-app.sh` without `--install` only builds
`build/Emebal.app`.

### Uninstall

1. In the menu-bar icon's menu, turn off **Open at Login** if it is on, then
   choose **Quit Emebal**.
2. Drag **Emebal** from Applications to the Trash.
3. Optionally, remove what it leaves behind:
   - Emebal in **System Settings → Privacy & Security → Accessibility**
     and in **Screen & System Audio Recording** (select it and click **−**)
   - its preferences:
     `defaults delete io.github.arnaudderosin.emebal`
   - its statistics: the folder `~/Library/Application Support/Emebal`

### Allow Accessibility

On first use, macOS asks you to allow Emebal in
**System Settings → Privacy & Security → Accessibility**. Emebal needs this to
detect the ⌘C C shortcut. Without it, you can still use
**Translate Clipboard** from the menu-bar icon.

<details>
<summary>The permission stops working after a rebuild?</summary>

<br>

macOS ties the Accessibility permission to the app's signature. Builds from
source are signed ad hoc by default, which changes on every build. To fix it
once:

```sh
tccutil reset Accessibility io.github.arnaudderosin.emebal
```

then open the app again and allow it. To keep the permission across rebuilds,
create a self-signed code-signing certificate (Keychain Access → Certificate
Assistant → Create a Certificate…, Identity Type **Self Signed Root**,
Certificate Type **Code Signing**) and build with it:

```sh
EMEBAL_SIGN_IDENTITY="Emebal Local Signing" ./scripts/build-app.sh --install
```

</details>

### Allow Screen Recording

**Translate Screen Area…** needs to see the screen: the first time, macOS asks
you to allow Emebal in
**System Settings → Privacy & Security → Screen & System Audio Recording**,
then to quit and reopen it. Emebal takes one picture of each screen when you
choose the command, never records, and reads the text in it on your Mac. With
Apple, nothing leaves your Mac; with Claude, only the text of the area you
selected goes to Claude, as for any translation.

### From scripts and other apps

Where ⌘C C can't get the text (Emacs in a terminal, a script, Shortcuts),
open an `emebal://translate` URL:

```sh
open -g "emebal://translate?text=Bonjour%20le%20monde"
```

- `text=`: the text to translate, URL-encoded (spaces as `%20`).
- Without `text`: Emebal translates the clipboard.
- `-g` keeps your current app in front.

In Emacs in a terminal, to translate the last text you copied:

```elisp
(defun emebal-translate-kill ()
  "Show the last kill in Emebal."
  (interactive)
  (call-process "open" nil 0 nil "-g"
                (concat "emebal://translate?text="
                        (url-hexify-string (current-kill 0)))))
```

### Troubleshooting

**No Emebal icon in the menu bar:** Emebal has no window, only a menu-bar
icon. If you don't see it, turn Emebal on in
**System Settings → Menu Bar → Allow in the Menu Bar**. On a Mac with a notch,
the icon can also be hidden behind the notch when the menu bar is full.

**Emebal doesn't start (no icon, ⌘C C does nothing):** macOS checks every app
before opening it, and this check can occasionally get stuck. Restart your
Mac, or run this in Terminal, then open Emebal again:

```sh
sudo killall syspolicyd
```

### Tests

```sh
swift test                        # fast tests only
EMEBAL_LIVE_TESTS=1 swift test    # also runs a real translation through Claude Code
```

### Releasing

Changes worth telling users about go under `## [Unreleased]` in
[CHANGELOG.md](CHANGELOG.md) as you make them. To publish a version:

```sh
./scripts/release.sh 0.2.0
```

It checks that `main` is clean and up to date and that the tests pass, sets the
version, dates the changelog, builds and signs the app, has Apple notarize it
and zips it, then, after you confirm, tags `v0.2.0` and publishes a
[GitHub Release](https://github.com/ArnaudDerosin/emebal/releases) with the
changelog notes and the zip. Versions follow
[Semantic Versioning](https://semver.org/): `0.2.0` for new features, `0.1.1`
for fixes.

Notarizing needs the Developer ID certificate in the Keychain, and a login to
Apple's notary service with an
[app-specific password](https://support.apple.com/102654), saved once:

```sh
xcrun notarytool store-credentials emebal --apple-id <Apple ID> --team-id GW39W7Y4AY
```

### Translations

Emebal's interface follows the language set in macOS, and falls back to
English. Each language is a folder in `Resources/Localization/`
(`en.lproj`, `ja.lproj`…) with a `Localizable.strings` file: the keys are the
English text, and the values are the translation.

To add a language, for example French:

1. Copy `ja.lproj` to `fr.lproj` and translate each value. Keep placeholders
   like `%@`; write `%1$@`, `%2$@` if the word order changes.
2. Run `swift test`: it checks that every language has all the English strings
   with the same placeholders.

After changing interface text in the code, run `./scripts/update-strings.sh`.
It regenerates the English strings from the code and lists what each language
is missing.

## Why “Emebal”?

The name comes from the Sumerian **eme-bal** (𒅴𒁄), "interpreter", literally
*"tongue-turner"*:

| Sign | Reading | Meaning |
|---|---|---|
| 𒅴 | *eme* | "tongue", written as the sign for "mouth" with ME inside it |
| 𒁄 | *bal* | "to turn, to cross over" |

It is one of the oldest known words for a translator: interpreters with this
title appear in Mesopotamian records from over 4,000 years ago. The icon's two
wedges, the basic strokes of cuneiform, point in opposite directions: one
language turning into another.

## License

[MIT](LICENSE)

Emebal is an independent project and is not affiliated with or endorsed by
Anthropic or Apple.
