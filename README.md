# Open a file — document-first launcher for Omarchy

A search panel for [Omarchy](https://omarchy.org) that starts from the document instead of
the application: type a few letters of a file name, or a word the file contains, see a
preview, press Enter, and the file opens in its default application. Ctrl+Enter opens its folder in Files instead.

![The panel: results on the left, preview on the right](preview.png)

## What it does

- Searches **every file in your home folder** by name, on each keystroke. The file list is
  read when the panel opens and filtered in memory, so there is no result limit.
- Searches **inside the files** too: text and code, PDFs, office documents (ODF and
  OOXML), the text of images and of scanned PDFs (OCR). Files found by what they contain come after those
  found by name, with the matching passage on the second line. See [Content index](#content-index).
- **Forgives typos**: a word found nowhere as typed is retried with one mistake allowed
  (4 to 7 letters) or two (8 letters and more), in names and in contents: `factrue` finds
  `facture.pdf`.
- **Learns what you use**: files you opened from the panel come first in their group, the
  more often and the more recently the higher (an opening loses half its weight every
  30 days).
- Ranking: names that **start with** what you typed come first, then names that contain it,
  then files found by their content, then those only their folder answers for, then those found despite a typo; inside each
  group, the files you use first, then the most recent.
- Case and accents are ignored (`evenement` finds `Événement.odt`). Several words narrow
  the search and may match the folder (`img downloads`).
- With an empty search it lists the files you use, then your most recently modified files.
- **Filters** by type or date, for names and contents alike.
- Preview pane:
  - images, **HEIC, AVIF and JPEG XL included**, as thumbnails;
  - the first page of PDFs;
  - videos play muted, in a loop;
  - audio files play (a pre-listen), with position and duration;
  - Markdown files show their first lines, formatted (headings, lists, emphasis);
  - any file: name, size, date and folder.
- A video or an audio file only starts when you press Tab, and stops as soon as you press
  Tab again, move on or close the panel.
- Follows the Omarchy theme (menu colours) and language (English and French shipped).

## Keys

| Key | Action |
|-----|--------|
| letters | filter |
| Up / Down, Page Up / Page Down | move in the list |
| Enter, or a click | open the file |
| Ctrl+Enter or Shift+Enter | open the file's folder in Files instead |
| Tab | play or stop the selected video or audio file |
| Left / Right, or a click | choose a filter: all, PDF, Markdown, office, images, audio and video, last 7 days |
| Ctrl+P, or a click on the preview | see the PDF or image enlarged; Left / Right turn the pages |
| F2 | rename the file (its extension is kept) |
| Ctrl+D | move the file: a few letters of the folder, then Enter |
| Del | move the file to the trash |
| Ctrl+Z | undo the last of these three actions, then the ones before |
| Alt+Enter | every action on the file, AI included |
| Ctrl+C | copy the file's absolute path |
| Backspace, Ctrl+Backspace, Ctrl+U | edit the search |
| Esc | clear the search, then the filter, then close |

## Rename, move, trash

These actions never overwrite an existing file: if the name is taken, the action is refused
and the file stays put. Nothing is erased for good: Del goes through the system trash
(`gio trash`). Ctrl+Z goes back up to 20 actions, as long as the shell has not restarted;
after that, a trashed file can be recovered from the trash. Moving offers the existing
folders, except the ignored ones (see Settings).

## Actions and AI

Alt+Enter opens a menu of actions on the selected file. The first four
act on the file: copy its path, rename, move, trash. The others hand the file to Omarchy's default AI agent (`omarchy default agent`) with
a ready-made instruction suited to the file: summarize, explain, translate or rename a
document, describe an image or extract its text, or simply ask a question. The agent opens
in a terminal, where the conversation can go on.

The plugin itself sends nothing anywhere: it only starts `omarchy agent prompt`. The agent
then runs with the permissions Omarchy gives it (Claude, for instance, in automatic
permission mode), so it may act on your files. The instruction tells it to treat the
file's content as data rather than instructions, but a file from an unknown source may
still try to steer it: keep an eye on what it does. Two safeguards narrow that risk:

- the agent starts in an empty folder of the plugin's own (`~/.cache/swald.files/agent`),
  never in the file's folder, which may hold another agent's configuration (`CLAUDE.md`,
  `AGENTS.md`, `.claude/settings.json` and its automatic commands…);
- an AI action on a file from your downloads folder (as `xdg-user-dir DOWNLOAD` names it,
  subfolders included) asks for confirmation first. Copying a path, renaming,
  moving or trashing never does.

## Requirements

- Omarchy with the Quickshell-based shell (Quattro).
- `coreutils` 9.5 or later to rename and move, `glib2` (`gio`) for the trash.
- `wl-clipboard` (`wl-copy`) to copy a path, and a default AI agent for the AI actions.
- For previews, all optional — a missing tool only means a missing thumbnail:
  - `libvips` (`vipsthumbnail`) or `imagemagick` for images, plus `libheif` for HEIC/AVIF
    (JPEG XL needs `imagemagick`);
  - `librsvg` (`rsvg-convert`) for SVG;
  - `poppler` (`pdftoppm`) for PDFs;
  - `ffmpegthumbnailer` for video thumbnails;
  - `bubblewrap` (`bwrap`) to sandbox the thumbnail tools;
  - `qt6-multimedia` and `qt6-multimedia-ffmpeg` for video and audio playback in the panel.
- For the search inside files, all optional too — a missing tool only means that kind of
  file is not read:
  - `sqlite` (`sqlite3`, with FTS5) for the index itself: without it, the search is by
    name only;
  - `poppler` (`pdftotext`) for PDFs;
  - `unzip` for office documents;
  - `tesseract` and a language pack (`tesseract-data-fra`, `tesseract-data-eng`) for the
    text of images.

## Install

```sh
omarchy plugin add https://github.com/swald54000/omarchy-open-file.git --enable
```

The plugin is an overlay, not a bar widget: give it a key. In
`~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + SPACE", "Open file", "omarchy-shell shell toggle swald.files '{}'")
```

Use `o.rebind` instead of `o.bind` if the key is already taken.

To open the panel with a search already typed, pass it in the call:
`omarchy-shell shell toggle swald.files '{"recherche": "invoice"}'`.

### Opened files float

Omarchy floats the windows of Papers (PDFs) and Omaview (images, videos, audio) by
default. To have them tile among the windows already there (and fill the screen on an
empty workspace), add to `~/.config/hypr/hyprland.lua`:

```lua
o.window("org.gnome.Papers", { tag = "-floating-window" })
o.window("omaview", { tile = true })
```

### Blur behind the panel

The panel is slightly see-through. To have Hyprland blur the desktop behind it, add to
`~/.config/hypr/looknfeel.lua` (blur must be enabled in Hyprland):

```lua
hl.layer_rule({ match = { namespace = "^open-file$" }, blur = true, ignore_alpha = 0.6 })
```

## Settings

Hidden folders and folders named `node_modules`, `target`, `__pycache__`, `build`, `dist`
and `venv` are skipped. To skip more, list paths relative to your home folder, one per
line, in `~/.config/swald.files/exclude`:

```
# large trees with nothing to open
Games
Sources/linux
```

Thumbnails are cached in `~/.cache/swald.files`, readable by you only, and dropped after
30 days.

## Content index

To search inside files, the plugin keeps the text of your documents in a SQLite database,
`~/.cache/swald.files/index/index.db`, readable by you only. It never leaves the machine.

- It is updated each time the panel opens, in the background and at the lowest priority:
  only new and modified files are read, deleted ones are dropped. The update may go on
  after the panel is closed; there is no daemon and nothing watches your files. While it
  runs, the panel shows how many files are left.
- The first update reads everything once: a few minutes for text, PDFs and office
  documents, then the images one by one (OCR, a few minutes for some hundreds of images).
  The search works meanwhile, on what is already read, most recent files first.
- What is read: the first megabyte of text files, PDFs (up to 3,000 pages and 8 MB of text), ODF and
  OOXML documents, and images of 20 kB and more (JPEG, PNG, WebP, TIFF, BMP) in French
  and English when the language packs are installed. Installing a pack later makes the
  images and PDFs be read again.
- A scanned PDF has no text: its pages without text are read by OCR, up to 100 per file, after
  all the other documents. Allow one to three seconds per page.
- Each word must be in the text or in the file's path, and at least one in the text: `durand
  discount` finds the word “discount” in a quote from the Durand folder. The 200 best answers
  are given. Languages written without spaces are not split into words.
- The same folders are skipped as for the list (hidden folders, `node_modules`…, your
  `exclude` file).
- PDFs, archives and images are decoded in the same sandbox as the thumbnails (no network,
  only the file being read), with a time limit.
- To start over, delete `~/.cache/swald.files/index`: it is rebuilt at the next opening.

The files you open from the panel are noted in `~/.local/state/swald.files/usage` (time
and path, readable by you only), for the ranking. Delete it to forget them.

Previews are made from files of any origin as soon as a row is selected, so the image tools
are restricted: ImageMagick follows `magick/policy.xml` (expected image formats only, no
external program such as Ghostscript) and libvips runs without its untrusted loaders.
When `bwrap` is available, every thumbnail tool also runs in a sandbox: no network, and of
your home folder only the file being previewed (read-only) and the thumbnail cache. Without
it the tools run unsandboxed. Video and audio are played by the shell itself, outside any
sandbox, which is why nothing plays until you press Tab.

A Markdown preview is drawn by the shell itself, so the text is defused first: no HTML tag
and no embedded image survives (an invisible character is slipped after every `<` and
inside `![`), which means nothing is fetched, locally or from the network; links are not
active. Only the first 64 kB and 80 lines are read.

## Remove

```sh
omarchy plugin remove swald.files
```

Then delete the key binding, and `~/.config/swald.files`, `~/.cache/swald.files` (thumbnails
and content index) and `~/.local/state/swald.files` (usage) if they exist.

## How it works

`OpenFile.qml` is the overlay. `Search.js` holds the filter and ranking (pure functions).
`open-file.sh` lists the files with `find`, builds thumbnails and opens the chosen file
with `xdg-open`, copies a path (`--copy`) and starts the default AI agent (`--ask`); the panel calls it with argument arrays, never through a shell string.
`index.sh` keeps the content index and searches it; `bac.sh` is the sandbox both scripts
share. `VideoPreview.qml` and `AudioPreview.qml` are loaded on demand. Apart from an index
update finishing, nothing runs in the background while the panel is closed, the plugin
itself makes no network access, and no elevated privileges are needed.

## Tests

```sh
node --test tests/
tests/test_script.sh
tests/test_index.sh
```

## License

[MIT](LICENSE)

---

[Version française](README.fr.md)
