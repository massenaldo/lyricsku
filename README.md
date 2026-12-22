<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/brand/c-curve-banner-dark.svg">
    <img alt="LyricsKu" src="docs/brand/c-curve-banner-light.svg" width="460">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/massenaldo/lyricsku/releases/latest"><img alt="release" src="https://img.shields.io/github/v/release/massenaldo/lyricsku?color=0A6E5D"></a>
  <a href="LICENSE"><img alt="license" src="https://img.shields.io/github/license/massenaldo/lyricsku?color=0A6E5D"></a>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-0A6E5D">
  <img alt="Apple Silicon" src="https://img.shields.io/badge/Apple%20Silicon-arm64-0A6E5D">
  <img alt="Swift 5.10" src="https://img.shields.io/badge/Swift-5.10-0A6E5D">
  <img alt="last commit" src="https://img.shields.io/github/last-commit/massenaldo/lyricsku?color=0A6E5D">
</p>

<p align="center">Synced lyrics for YouTube Music in Chrome, in a small pill that floats over every app on your Mac.</p>

<p align="center">
  <img src="docs/brand/lyricsku-hero.gif" width="720" alt="The LyricsKu pill rolling through the lines of a song, then showing three lines and the control bar when the pointer is over it">
</p>

## What it does

LyricsKu shows the lyrics of the song playing in **YouTube Music in Chrome** in a small floating pill on
your Mac. The current line fills in as it is sung, and the lines roll up as the song goes on. It sits
on top of every app and every Space, and it never takes the focus away from what you are doing.

![The lyrics pill](docs/screenshots/pill.png)

It needs a Mac with Apple silicon (M1 or later) and macOS 14 or later.

## Install

1. Download `LyricsKu-<version>-arm64.zip` from the latest Release and unzip it.
2. Move **LyricsKu.app** to your **Applications** folder.
3. Open it. The first time, macOS blocks it, because it is not from the App Store or a known developer:
   - **macOS 15:** open **System Settings > Privacy & Security**, scroll down, and click **Open Anyway**
     next to LyricsKu. Then open LyricsKu again.
   - **macOS 14:** right-click LyricsKu.app in Applications, choose **Open**, then click **Open**.
   - Or run this once in Terminal instead:

     ```bash
     xattr -dr com.apple.quarantine /Applications/LyricsKu.app
     ```

LyricsKu has no Dock icon. Look for the three-bars icon in the menu bar.

## Set up Chrome (once)

1. In Chrome, turn on **View > Developer > Allow JavaScript from Apple Events**.
2. Open [music.youtube.com](https://music.youtube.com) and play a song.
3. When macOS asks whether LyricsKu may control Google Chrome, click **OK**.

The lyrics appear within a couple of seconds. Until Chrome is set up, the pill says what is missing:

![Waiting for Chrome](docs/screenshots/waiting-for-chrome.png)

**After an update, macOS may ask again** whether LyricsKu may control Chrome (it is not signed by a
known developer). Click OK. If it stays stuck as "not allowed", run this, then open LyricsKu again:

```bash
tccutil reset AppleEvents io.github.massenaldo.lyricsku
```

## Using it

Move the pointer over the pill: it shows the line before, and a small bar appears above it.

![The hover bar](docs/screenshots/hover-strip.png)

- **Drag:** drag the dots (or the pill) to move it. It stays there the next time you open LyricsKu.
- **Lock:** the lock button makes the pill click-through, so clicks go to the window underneath. To unlock,
  hold **Option** with the pointer over the pill and click **Unlock**, or use the menu or the shortcut.
- **A− / A+:** text size. **Slider:** how see-through the pill is. **×:** hide the lyrics.
- **Full screen:** when a video plays full screen, the pill moves up so it stays clear of the subtitles,
  and moves back afterwards.

![Locked, with Option held](docs/screenshots/locked-option.png)

### Shortcuts

| Shortcut | What it does |
|---|---|
| ⌃⌥⌘L | Show or hide the lyrics |
| ⌃⌥⌘K | Lock or unlock (click-through) |

They work in any app, and need no extra permission.

### Menu-bar menu

Click the three-bars icon in the menu bar:

![Menu settings](docs/screenshots/menu-settings.png)

- **Now playing:** the song, the artist, and whether Chrome is connected.
- **Show lyrics:** show or hide the pill (⌃⌥⌘L).
- **Lock in place (click-through):** clicks go through the pill (⌃⌥⌘K).
- **Text size:** 22 to 56 pt.
- **Font:** System, Rounded or Serif.
- **Colour:** the colour of the sung words: White, Mint or Amber.
- **Background:** Glass pill, or Shadow only (just the words with a dark outline, for videos and dark
  wallpapers).
- **Opacity:** how solid the glass is, from 0% (only the words) to 100%.
- **Sync offset:** moves the lyrics earlier or later for the song that is playing.
- **Open Automation settings…:** only shows when macOS has blocked LyricsKu from controlling Chrome.
- **Move to default position:** puts the pill back at the bottom centre of the screen.
- **Quit LyricsKu** (⌘Q).

Every setting is kept when you quit and reopen.

### Sync offset tip

If the lyrics come **too early**, press **+0.5 s**. If they come **too late**, press **−0.5 s**. A small
"+0.5 s" flashes on the pill. The offset is saved for that song only, so other songs are not affected.

### What the pill can say

- **Finding lyrics for …:** looking the song up.
- **No lyrics found for …:** the lyrics library has nothing for this song (or it is instrumental). Hides
  after 8 seconds.
- **Not timed:** the library only has the words, without timing. Scroll over the pill to read on.
- **Can't reach the lyrics service:** no internet, or the library is down. LyricsKu tries again every
  30 seconds on its own.
- **LyricsKu · Nothing playing:** the song is paused. Hides after 10 seconds.
- **Waiting for Chrome:** Chrome needs one of the setup steps above.

## Privacy

LyricsKu reads the title, artist, album, length and position of the song playing in YouTube Music, and nothing
else from Chrome. It only talks to **lrclib.net** to fetch lyrics. Nothing is sent anywhere else. There
are no accounts, no analytics and no tracking.

## Log

If something goes wrong, the log is at `~/Library/Logs/LyricsKu/lyricsku.log`. It never contains lyrics.

## Uninstall

1. Quit LyricsKu from its menu.
2. Delete LyricsKu.app from Applications.
3. Delete its folders and settings:

   ```bash
   rm -rf ~/Library/Caches/LyricsKu ~/Library/Application\ Support/LyricsKu ~/Library/Logs/LyricsKu
   ```

   ```bash
   defaults delete io.github.massenaldo.lyricsku
   ```

## For developers

- Swift Package Manager only, no Xcode project: `swift test`, then `./packaging/make_app.sh` builds
  `dist/LyricsKu.app` and the zip.
- `docs/design/` holds the design mockups.
- `LyricsKu --snapshot <dir>` renders the design frames to PNG (CI does this on every pull request).
- Releases: pushing a tag like `v0.1.0` builds and publishes a GitHub Release with the zip and
  `SHA256SUMS.txt`.

## License

MIT. See [LICENSE](LICENSE).
