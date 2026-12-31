<p align="center"><img src="icons/next-terminal.svg" alt="Next Terminal" width="420"></p>

<p align="center">Next is a clickable terminal. Click paths to navigate, browse and drag files between splits, and edit code in a built-in Vim-style editor. Preview PDFs, images, Office documents, spreadsheets, Markdown, and SQLite databases without leaving the shell. Switch an SSH session into a two-pane file manager to copy files between machines.</p>

[Features](#features) · [Install](#install) · [Usage](#usage) · [Shortcuts](#shortcuts)

## Features

- **Click to navigate.** Click any part of a path or any entry in `ls` output.
- **Smart suggestions.** Next suggests files and folders as you type.
- **Command dividers.** A line separates each command and its output, and turns red after a failed command.
- **File browser.** Search, filter, preview, rename, and drag files between splits.
- **Built-in editor.** Edit text with everyday Vim commands, the mouse, and find and replace.
- **Document previews.** View PDFs, images, Word, PowerPoint, Excel, CSV, JSON, Markdown, SQLite, and archives.
- **SSH files mode.** Copy files between your computer and a server by dragging them.
- **Tabs and splits.** Work in several shells side by side, and find window actions in the command palette.
- **Your shell setup.** Your existing aliases and settings carry over.

See the full lists of [basic features](docs/features-basic.md) and [advanced features](docs/features-advanced.md).

## Install

On macOS or Linux, run:

```sh
curl -fsSL https://github.com/codekarta/next/releases/latest/download/install.sh | sh
```

On Windows, after setting up WSL as described below, run this in PowerShell:

```powershell
irm https://github.com/codekarta/next/releases/latest/download/install.ps1 | iex
```

You can also download an installer from [Releases](https://github.com/codekarta/next/releases/latest), or use a package manager.

**macOS** (Apple Silicon, macOS 15 or later). Open the `.dmg` and drag Next to Applications, or use Homebrew:

```sh
brew install --cask codekarta/tap/next-terminal
```

**Ubuntu 24.04+ and Debian 13+** (x86-64 and ARM64):

```sh
sudo install -d -m 755 /etc/apt/keyrings
sudo curl -fsSL https://codekarta.github.io/next/next-terminal.asc -o /etc/apt/keyrings/next-terminal.asc
echo "deb [signed-by=/etc/apt/keyrings/next-terminal.asc] https://codekarta.github.io/next/apt stable main" | sudo tee /etc/apt/sources.list.d/next-terminal.list
sudo apt update && sudo apt install next-terminal
```

**Fedora and RHEL 10+** (x86-64 and ARM64):

```sh
sudo curl -fsSL https://codekarta.github.io/next/rpm/next-terminal.repo -o /etc/yum.repos.d/next-terminal.repo
sudo dnf install next-terminal   # or: sudo yum install next-terminal
```

**Windows.** Next runs through WSL 2. Run `wsl --install` in an administrator PowerShell and finish the Ubuntu setup first. Then run the `.exe` installer, or use Chocolatey:

```powershell
choco install next-terminal
```

After installing, you can use Next in two ways:

- Open the **Next** app to get its own window, or run `next --window`.
- Type `next` in bash, Zsh, or any other terminal to switch to Next right there. Type `exit` or press `Ctrl+D` to return to your previous shell.

The installers are not signed yet. If macOS blocks the app, choose **Open Anyway** in System Settings under Privacy & Security. On Windows, choose **More info** and **Run anyway**.

### Updates

Next checks for a new release once a day. On macOS and for portable Linux installs, it installs the update in the background and you get it the next time you start Next. Installs from a `.deb` or `.rpm`, including Windows through WSL, need your password, so Next tells you at the prompt and you run `next --update`.

| Command | What it does |
|---|---|
| `next --check-update` | Check whether a newer version exists |
| `next --update` | Install the newest version |
| `next --auto-update on` | Install updates automatically (the default) |
| `next --auto-update notify` | Only tell you about updates |
| `next --auto-update off` | Stop checking for updates |

## Usage

### Getting started

To run from source, install [Blood](https://github.com/anomalyco/blood) and run `./scripts/build-tools` once.

```sh
./start --window   # open Next in its own window
./start            # run Next inside your current terminal
```

Type `help` to see every command and shortcut. Press `Ctrl+D` to exit. The steps below describe the Next window. Inside another terminal, press `Ctrl+G` before each click.

### Moving around

![The Next shell with clickable ls output, command dividers, and an inline path suggestion](docs/screenshots/shell.png)

- Click a folder in the prompt or in `pwd` output to go there.
- Run `ls`, then click a folder to enter it or a file to open it. Use `ls -1` for one name per line.
- Start typing a file or folder name after a command and press `Tab` to accept the suggestion. When several names match, press `Down` to pick from a list.
- Click inside the command you are typing to move the cursor.
- Drag over text to copy it, and right-click to paste.
- Pinch on the trackpad to change the text size.

In a Git repository, the prompt shows the current branch. Each tab is named after its folder or SSH destination.

| Command | What it does |
|---|---|
| `help` | Show commands and shortcuts |
| `ls` | List files you can click |
| `files` | Browse files |
| `open file` or `edit file` | Open a file, or start a new one |
| `cat file` | Print a file as plain text |
| `cats file` | Print a file with highlighting, or show an image inline |
| `ssh user@host` | Connect to another machine |

Next includes its own versions of common tools such as `grep`, `awk`, and `jq`. Use `command grep` to run your system's version.

### Browsing files

![The files browser with a Markdown preview beside the list](docs/screenshots/files.png)

Run `files` to browse the current folder.

- **Search.** Just start typing. Results include subfolders, and patterns such as `*.md` work.
- **Filter and sort.** Choose All, Folders, Files, Images, Docs, PDF, or Sheet, and click a column heading to sort.
- **Preview.** Click a file or press `Space` to preview it on the right. Drag the divider to resize the preview, and double-click the file to open it fully.
- **Open elsewhere.** Use the **App** button in the preview to open a file in its usual desktop app.
- **Move and copy.** Drag an item onto a folder, or onto the path bar to move it up a level. Hold `Option` or `Ctrl` to copy. Drops never overwrite existing files.
- **Split.** Use **Split right** or **Split down** to open more folders side by side and drag files between them. Drop a file on a prompt in another split to insert its path.

![Three folders open in splits, with a file being dragged from the left folder into the top-right one](docs/screenshots/drag.png)

### Editing

![The Vim-style editor with syntax highlighting and the find panel](docs/screenshots/editor.png)

Run `edit notes.txt` to open a file. If it doesn't exist yet, Next creates it when you first save.

The editor starts in Normal mode. Press `i` to type and `Esc` when you finish. Familiar Vim commands such as `dd`, `ci"`, and `:%s/old/new/g` work, and so do the mouse and the usual `Cmd` shortcuts. Press `Space` to see a menu of common actions, or right-click for an editing menu.

Use the **Find** button to search and replace, with options for case, whole words, and regular expressions. If you close with unsaved changes, Next asks whether to keep them.

### Previewing documents

![A PDF page and a CSV grid open side by side in splits](docs/screenshots/preview.png)

`open` shows these files inside the terminal. Press `q` to close any preview.

| File | What you see |
|---|---|
| PDF, Word (`.docx`), PowerPoint (`.pptx`) | Pages or slides. `t` switches to text. |
| Excel, CSV, TSV | A spreadsheet grid. `Tab` switches sheets. |
| Markdown | The editor beside a live preview with tables, highlighted code, and Mermaid diagrams. `Ctrl+K` fills the window with the preview and `e` returns to editing. |
| Images | The image, fitted to the window |
| JSON, `.odt` | Readable text |
| SQLite | Tables with sample rows |
| ZIP and tar archives | A list of contents |

Save older `.doc`, `.ppt`, `.xls`, `.rtf`, and `.pages` files in a newer format before opening them.

### Working over SSH

On macOS or Linux, connect with `ssh user@host` in the Next window. Click **Files** in the top bar, press `Cmd+E` (`Ctrl+Shift+B` on Linux), or type `files`. Your files appear on the left and the server's files on the right.

- Drag files between the two sides to copy them.
- Open and edit remote files as usual. Changes upload when you close the editor.
- Press `g` on the remote side to move your remote shell to that folder.
- Press `Esc` or `q` to return to the terminal. The connection stays open.

The server needs SFTP enabled. Following the remote shell's folder works with bash and zsh.

### Making it yours

Put aliases and settings meant only for Next in `~/.nextrc`:

```sh
alias ll='ls -la'
export FILES_ICONS=emoji   # nerd, emoji, or off
```

Open Settings with `Cmd+,` to adjust the window. Run `./start --norc` to start without your personal settings.

## Shortcuts

`Space f` means press `Space`, then `f`. Type `help` in Next, press `F1` in the file browser, or run `:help` in the editor to search them all. See [all shortcuts](docs/shortcuts.md) for the complete list.

### Window

| Action | macOS | Linux / Windows |
|---|---|---|
| New tab | `Cmd+T` | `Ctrl+Shift+T` |
| Next / previous tab | `Ctrl+Tab` / `Ctrl+Shift+Tab` | `Ctrl+Tab` / `Ctrl+Shift+Tab` |
| Split right | `Cmd+D` | `Ctrl+Shift+O` |
| Split down | `Cmd+Shift+D` | `Ctrl+Shift+E` |
| Move between splits | `Cmd+Option+Arrow` | `Ctrl+Shift+Left` / `Right` |
| Close pane | `Cmd+W` | `Ctrl+Shift+W` |
| Copy / paste | `Cmd+C` / `Cmd+V` | `Ctrl+Shift+C` / `Ctrl+Shift+V` |
| Find in output | `Cmd+F` | `Ctrl+Shift+F` |
| Previous / next command | `Cmd+Up` / `Cmd+Down` | `Ctrl+Shift+Up` / `Down` |
| Show or hide dividers | `Cmd+L` | `Ctrl+Shift+L` |
| Larger / smaller / reset text | `Cmd+=` / `Cmd+-` / `Cmd+0` | `Ctrl+=` / `Ctrl+-` / `Ctrl+0` |
| SSH files mode | `Cmd+E` | `Ctrl+Shift+B` (Linux) |
| Command palette | `Cmd+Shift+P` | `Ctrl+Shift+P` |
| Settings | `Cmd+,` | `Ctrl+,` |

### Shell

| Shortcut | Action |
|---|---|
| `Tab` | Accept the suggestion |
| `Down` | Show all matching suggestions |
| `Up` | Previous command from history |
| `Ctrl+R` | Search history |
| `Ctrl+C` | Cancel |
| Double-click / triple-click | Select a word / a line |
| `Option`+drag | Select a block of text |
| `Shift`+drag | Select text inside a full-screen program |

### File browser

| Shortcut | Action |
|---|---|
| `Up` / `Down` | Move the selection |
| `Enter`, `Right` | Open |
| `Left` | Go up a folder |
| `Tab` | Next filter |
| `.` | Show or hide hidden files |
| `Space`, `Cmd+P` in the Mac window, `Ctrl+P` elsewhere | Show or hide the preview |
| `Shift+Left` / `Shift+Right` | Resize the preview |
| `F2`, `Cmd+R` in the Mac window, `Ctrl+R` elsewhere | Rename |
| `Ctrl+O`, `Cmd`+click in the Mac window, `Ctrl`+click on Linux / Windows | Open in the default app |
| `g` | Leave and go to this folder |
| `Esc` | Clear search, close preview, or leave |

### Editor

| Shortcut | Action |
|---|---|
| `i` / `Esc` | Start / stop typing |
| `:w`, `Space w`, `Cmd+S` | Save |
| `:q`, `Space q`, `Cmd+W` | Close |
| `u` / `Ctrl+R` | Undo / redo |
| `/` | Search |
| `Space f` / `Space r` | Find / find and replace |
| `Space p` | Show all editor commands |
| `v` | Start selecting |

On Linux and Windows, use `Ctrl+Shift` in place of `Cmd` in the editor.

### Previews

| Shortcut | Action |
|---|---|
| Arrow keys, `j` / `k` | Scroll or move |
| `n` / `p` | Next / previous page or sheet (in Markdown, `n` / `N` step through search matches) |
| `g` / `G` | Go to the start / end |
| `t` | Switch between pages and text, or the grid for Excel |
| `q`, `Esc` | Close |

## License

Built by Manish Bansal ([manishbansal.dev@gmail.com](mailto:manishbansal.dev@gmail.com)). Copyright 2026. Next is available under the [Apache License 2.0](LICENSE), including for commercial use. Keep the license and the credit in [NOTICE](NOTICE) when you share it.
