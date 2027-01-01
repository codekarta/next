# Shortcuts

Every keyboard shortcut and mouse action in this project, with the view where it is active. Check this file before adding a shortcut, and update it in the same change, along with the text users see in `help` (`view/help_text.blood`).

- `Ctrl+R` means hold Ctrl and press R. `Space f` means press Space, then `f`.
- Single letters are case-sensitive: `g` and `G` are different keys.
- `Mod` means `Cmd` on macOS and `Ctrl+Shift` on Linux and Windows.
- **Native window** means the Next app, `next --window`, or `./start --window`. **External terminal** means `next` or `./start` inside another terminal app.
- A dash (—) means there is no binding.

## Contents

1. [How to avoid clashes](#how-to-avoid-clashes)
2. [Known clashes and gaps](#known-clashes-and-gaps)
3. [Shared keys across views](#shared-keys-across-views)
4. [Native window](#native-window)
5. [Shell prompt](#shell-prompt)
6. [Files browser](#files-browser)
7. [Help screen](#help-screen)
8. [Viewers](#viewers)
9. [Editor](#editor)
10. [Where shortcuts are defined](#where-shortcuts-are-defined)

## How to avoid clashes

### Which layer gets a key first

In the native window, a key press goes to the first layer that claims it:

1. **macOS menu bar**: `Cmd+H`, `Cmd+Option+H`, `Cmd+M`, `Cmd+Ctrl+F`, `Cmd+Q`.
2. **Window overlay**: the window's command palette, settings, or close confirmation. While one is open, it takes all keys.
3. **Files forwarding**: `Esc` cancels a drag between splits, `Cmd+R`, `Cmd+Enter`, `Cmd+Z`, `Cmd+Delete`, and `Cmd+Backspace` on macOS go to `files` for renaming, opening in the default app, undoing, and deleting (or clearing before the cursor when editing text), and `Cmd+E` (`Ctrl+Shift+B` on Linux) switches SSH files mode.
4. **Editor forwarding**: `Mod` with C, X, V, A, S, Z, F, W, plus `Cmd+Shift+Z` on macOS, while the editor is focused.
5. **Window shortcuts**: everything in the [window shortcuts table](#window-shortcuts).
6. **Pane shortcuts**: select all, the extra `Ctrl+Shift` copy, paste, and find keys on macOS, and the pane's find bar or paste confirmation.
7. **The focused view**: the shell, `files`, a viewer, or the editor.

Only one view is active in a pane at a time, so different views can reuse a key. Inside a view, an open dialog, menu, or panel takes keys before the content behind it.

### Before adding a shortcut

- Search this file for the key, and check the [shared keys table](#shared-keys-across-views).
- For a window-wide shortcut, check every view, because the window will take that key from all of them.
- For a shortcut inside one view, avoid keys that the window already uses.
- Reuse the established meanings: `q` and `Esc` close, `j`/`k` move, `g`/`G` jump to the ends, `n`/`p` step, and `t` switches a document's representation.
- Plain `Ctrl+I`, `Ctrl+M`, `Ctrl+J`, and `Ctrl+[` are the same as Tab, Enter, Enter, and Esc in terminals without the Kitty keyboard protocol. `Ctrl+Shift+letter`, `Shift+Enter`, and `Ctrl+Enter` also need that protocol to be told apart.
- `Ctrl+S` and `Ctrl+Q` can be held back by terminal flow control, and `Ctrl+Z` can suspend a program.
- In the native window on macOS, `option_as_alt = "none"`, so `Option+letter` types a special character. Prefer Ctrl keys there.
- In an external terminal, the host app keeps most `Cmd` and `Ctrl+Shift` keys. Give each such action a plain-key alternative.

### Keys that look free

These are unused by this project in the native window. Check again before relying on one.

| Scope | Free keys |
|---|---|
| Window-wide on macOS | `Cmd` with B, I, J, O, U, Y |
| Window-wide on Linux and Windows | `Ctrl+Shift` with D, H, I, J, M, R, U, Y |
| Files browser | `Ctrl` with F, L, T, V, and `F10`, `F12` |
| Editor Normal mode | `K`, `Q`, `U`, `[`, `]`, `\`, `!` (`Ctrl+K` and `Ctrl+W` are used only in Markdown and HTML files) |
| Editor `Space` menu | Any key not listed under [Space menu](#space-menu), such as `b`, `c`, `d`, `g` |

## Known clashes and gaps

| Key | Where | What happens |
|---|---|---|
| `q` | Help screen with an empty search | Closes help, so a search cannot start with `q`. Run `help quit` to search for such a word. |
| `q`, `.`, `Space` | Files browser with an empty search | These run commands, so a search cannot start with them. |
| `Ctrl+Shift+Up`, `Ctrl+Shift+Down` | Native window on Linux and Windows | Next assigns these to both split focus and prompt jumping. Prompt jumping wins, so moving focus up or down has no key. |
| `Ctrl+Shift+Z` | Editor in the native window on Linux and Windows | Undoes in the editor, so split zoom is unavailable there. There is also no `Mod` redo on these systems. |
| `Cmd+K` / `Ctrl+Shift+K` | Editor in the native window | The editor accepts this to open its palette, but the window uses it to clear scrollback. |
| `Cmd+Shift+P` / `Ctrl+Shift+P` | Editor in the native window | Opens the window's command palette. Use `Space p` for the editor's palette. |
| `Ctrl+Shift+F`, `Ctrl+Shift+V` | Editor in the native window on macOS | These open the window's find bar and use the window's paste. Use the `Cmd` versions. |
| `Cmd+Enter`, `Cmd+Left`, `Cmd+Right` | Editor in the native window | The editor ignores `Cmd` on these keys. `Cmd+Enter` acts as `Ctrl+Enter`, which replaces all in the find panel, and `Cmd+Left`/`Cmd+Right` act as plain arrows. |
| `Ctrl+Enter` | Editor find panel | Replaces all matches even when the replace field is hidden, using whatever replacement text is stored. |
| `t` | PDF text view when pages cannot be drawn | The header offers `t pages`, but `t` closes the viewer. |
| `Shift+wheel` | Grid and files preview in the native window | These views accept it for sideways scrolling, but the window keeps Shift-modified mouse input. |
| Sideways scroll | Native window | The window only passes vertical scrolling, so sideways scroll works only in external terminals that send it. |
| `Ctrl+G` | Shell prompt | Replaces Zsh's cancel key. In the native window it has no visible effect, because clicking is already on. |
| `Alt+1`–`Alt+9` | Native window on Linux and Windows | Switches tabs, so Zsh's numeric prefix does not receive these keys. |

## Shared keys across views

| Key | Shell | Files | Text preview | Markdown | Pages | Grid | Image | Editor Normal |
|---|---|---|---|---|---|---|---|---|
| `q` | type | quit ¹ | close | close ⁴ | close | close | close | record macro |
| `Esc` | Meta prefix | clear, close preview, or quit | close | clear or close ⁴ | close | close | close | cancel |
| `Ctrl+C` | interrupt | quit | close | close | — | close | — | cancel |
| `Enter` | run | open | close | follow link | close | down | close | next line |
| `Space` | type | toggle preview ¹ | page down | page down | next page | page down | — | Space menu |
| `Tab` | complete | next filter | — | next link | — | next sheet | — | jump forward |
| `j` / `k` | type | type | scroll | scroll | next / prev | down / up | — | down / up |
| `h` / `l` | type | type | — | — | prev / next | left / right | — | left / right |
| `n` | type | type | — | next match | next page | next sheet | — | next match |
| `p` | type | type | — | edit | prev page | prev sheet | — | put after |
| `g` | type | type | top | top | first page | first row | — | `g` prefix |
| `G` | type | type | bottom | bottom | last page | last row | — | last line |
| `t` | type | type | back to pages ² | split or full | text or grid | drawn pages | — | till char |
| `e` | type | type | — | edit | — | — | — | end of word |
| `Home` / `End` | — | first / last item | — | top / bottom | first / last page | first / last column | — | line start / end |
| `Ctrl+R` | history search | rename ³ | — | — | — | — | — | redo |
| `Ctrl+P` | previous entry | toggle preview ³ | — | — | — | — | — | up |
| `Ctrl+O` | accept and next | open in app | — | jump back | — | — | — | jump back |
| `Ctrl+D` | exit or delete | page down | — | half page down | — | page down | — | half page down |
| `Ctrl+G` | enable one click | `cd` here ³ | — | — | — | — | — | file info |

¹ Only when the search box is empty. ² Only in the text view of a PDF or Office document. ³ Except in the native window on macOS, which uses `Cmd+R`, `Cmd+P`, and `Cmd+G`. ⁴ In the split view, returns to the editor.

## Native window

### Window shortcuts

Active in every view inside the native window, except where the last column says otherwise.

| Action | macOS | Linux / Windows | Active in |
|---|---|---|---|
| New tab | `Cmd+T` | `Ctrl+Shift+T` | All views |
| Close pane | `Cmd+W` | `Ctrl+Shift+W` | All views except Editor |
| Close tab | `Cmd+Option+W` | `Ctrl+Alt+Shift+W` | All views |
| Next tab | `Cmd+Shift+]`, `Ctrl+Tab` | `Ctrl+Tab` | All views |
| Previous tab | `Cmd+Shift+[`, `Ctrl+Shift+Tab` | `Ctrl+Shift+Tab` | All views |
| Go to tab 1–9 | `Cmd+1`–`Cmd+9` | `Alt+1`–`Alt+9` | All views |
| Move tab left | `Cmd+Option+Shift+Left` | `Ctrl+Shift+PageUp` | All views |
| Move tab right | `Cmd+Option+Shift+Right` | `Ctrl+Shift+PageDown` | All views |
| Split right | `Cmd+D` | `Ctrl+Shift+O` | All views |
| Split down | `Cmd+Shift+D` | `Ctrl+Shift+E` | All views |
| Focus split left / right | `Cmd+Option+Left` / `Right` | `Ctrl+Shift+Left` / `Right` | All views |
| Focus split up / down | `Cmd+Option+Up` / `Down` | — | All views |
| Move split left / right / up / down | `Cmd+Ctrl+Shift+Arrow` | `Ctrl+Alt+Shift+Arrow` | All views (swaps with a neighbor, or re-docks on that edge when none exists) |
| Resize split | `Cmd+Ctrl+Arrow` | — | All views |
| Equalize splits | `Cmd+Shift+E`, `Cmd+Ctrl+=` | `Ctrl+Alt+=` | All views |
| Switch SSH files mode | `Cmd+E` | `Ctrl+Shift+B` | SSH sessions and their files mode, including a viewer or editor opened there (macOS and Linux) |
| Zoom split | `Cmd+Shift+Enter` | `Ctrl+Shift+Z` | All views; on Linux and Windows, except Editor |
| New window | `Cmd+N` | `Ctrl+Shift+N` | All views |
| Close window | `Cmd+Shift+W` | — | All views and window overlays |
| Quit | `Cmd+Q` | `Ctrl+Shift+Q` | All views and window overlays |
| Copy selection | `Cmd+C` | `Ctrl+Shift+C` | All views except Editor |
| Paste | `Cmd+V`, `Ctrl+Shift+V` | `Ctrl+Shift+V` | All views except Editor (`Ctrl+Shift+V` also works in Editor on macOS) |
| Select whole buffer | `Cmd+A` | `Ctrl+Shift+A` | All views except Editor |
| Find in scrollback | `Cmd+F`, `Ctrl+Shift+F` | `Ctrl+Shift+F` | All views except Editor (`Ctrl+Shift+F` also works in Editor on macOS) |
| Clear scrollback | `Cmd+K` | `Ctrl+Shift+K` | All views |
| Previous / next prompt | `Cmd+Up` / `Cmd+Down` | `Ctrl+Shift+Up` / `Down` | All views |
| Show / hide command dividers | `Cmd+L` | `Ctrl+Shift+L` | All views; dividers appear only on shell output |
| Larger font | `Cmd+=`, `Cmd+Shift+=` | `Ctrl+=`, `Ctrl+Shift+=` | All views |
| Smaller font | `Cmd+-` | `Ctrl+-` | All views |
| Reset font | `Cmd+0` | `Ctrl+0` | All views |
| Command palette | `Cmd+Shift+P` | `Ctrl+Shift+P` | All views and window overlays |
| Settings | `Cmd+,` | `Ctrl+,` | All views and window overlays |
| Reload config | `Cmd+Shift+,` | `Ctrl+Shift+,` | All views |
| Hide app / hide others | `Cmd+H` / `Cmd+Option+H` | — | All views |
| Minimize | `Cmd+M` | — | All views |
| Full screen | `Cmd+Ctrl+F` | — | All views |

On macOS, `Ctrl+Shift+C` also copies when text is selected. Actions without a key are in the command palette. To change a window shortcut, add a `[keys]` table to `next.toml`, for example `"cmd+shift+u" = "toggle_split_zoom"` or `"cmd+k" = "unbind"`. The Quick Terminal hotkey is off while `quick_terminal_hotkey` is empty.

### Window overlays

| Shortcut | Action | Active in |
|---|---|---|
| Type | Filter commands | Window palette |
| `Up`, `Ctrl+P`, `Ctrl+K` | Previous item | Window palette |
| `Down`, `Ctrl+N`, `Ctrl+J` | Next item | Window palette |
| `Enter` | Run selected command | Window palette |
| `Backspace` | Delete a character | Window palette |
| `Mod+V` | Paste into the filter | Window palette |
| `Esc` | Close | Window palette, Settings |
| `Enter` | Confirm | Close confirmation, Paste confirmation |
| `Esc` | Cancel | Close confirmation, Paste confirmation |
| `Enter` / `Shift+Enter` | Next / previous match | Window find bar |
| `Option+C` / `Alt+C` | Toggle match case | Window find bar |
| `Cmd+A` (macOS), `Ctrl+A` (other) | Select the query | Window find bar |
| `Backspace` | Delete a character | Window find bar |
| `Esc` | Close | Window find bar |
| `Enter`, `Space` | Close the pane | Pane whose program exited with an error |

### Window mouse actions

| Action | Result | Active in |
|---|---|---|
| Drag | Select and copy | Shell and programs that leave the mouse free |
| Double-click / triple-click | Select a word / a line | Same |
| `Option`/`Alt`+drag | Select a block | Same |
| `Shift`+click | Extend the selection | Same |
| Right-click | Paste | Same |
| `Shift`+drag | Select text | Any view that uses the mouse, except Editor |
| `Shift`+right-click | Paste | Any view |
| `Cmd`+click | Open a link | Any view, except the Files list on macOS |
| `Ctrl`+click | Open a link | Programs that leave the mouse free |
| Wheel | Scroll back | Shell |
| Click a split | Focus it | All views |
| Drag a divider | Resize splits | All views |
| Pinch | Change font size | All views (macOS) |
| Two-finger double-tap | Reset font size | All views (macOS) |
| Double-click title bar | Expand or restore the window | Window title bar (macOS) |

## Shell prompt

Active only while the Zsh prompt is waiting for input.

| Shortcut | Action | Active in |
|---|---|---|
| `Tab` | Accept the suggested path, or use Zsh completion | Shell prompt |
| `Down`, `Ctrl+N` | Open the list of matching paths | Shell prompt when several paths match and you are not browsing history |
| `Down`, `Ctrl+N`, `Tab` | Next match | Path suggestion list |
| `Up`, `Ctrl+P` | Previous match | Path suggestion list |
| `Enter`, `Right` | Insert the selected match without running the command | Path suggestion list |
| `Esc` | Close the list | Path suggestion list |
| Any other key | Close the list and do that key's usual action | Path suggestion list |
| `Ctrl+G` | Enable mouse navigation for one click | Shell prompt in an external terminal |
| Click a path in the prompt or `pwd` output | Go to that folder | Shell prompt |
| Click an `ls` entry | Enter the folder or open the file | Shell prompt |
| Click in the command | Move the cursor | Shell prompt |
| Drop an item from `files` | Insert its path | Shell prompt in another split (native window) |

The prompt uses Zsh's Emacs keymap. Emacs bindings from your own `~/.zshrc` carry over, and bindings in `~/.nextrc` apply too, but the shortcuts in the table above always keep their action. The common built-in keys are below; run `bindkey` for the full list.

| Shortcut | Action |
|---|---|
| `Ctrl+A` / `Ctrl+E` | Start / end of line |
| `Ctrl+B` / `Ctrl+F` | Back / forward one character |
| `Esc b` / `Esc f` | Back / forward one word |
| `Up`, `Ctrl+P` / `Down`, `Ctrl+N` | Previous / next history entry (except when `Down` opens the path suggestion list) |
| `Ctrl+R` | Search history |
| `Ctrl+W` | Delete the previous word |
| `Ctrl+U` | Delete the whole line |
| `Ctrl+K` | Delete to the end of the line |
| `Ctrl+Y` | Paste deleted text |
| `Ctrl+_` | Undo |
| `Ctrl+L` | Clear the screen |
| `Ctrl+C` | Cancel the line or interrupt a program |
| `Ctrl+D` | Exit on an empty line, otherwise delete a character |
| `Ctrl+Z` | Suspend the running program |

## Files browser

### Browsing

| Shortcut | Action | Active in |
|---|---|---|
| Type | Search names in this folder and below | Files list |
| `F3` | Toggle file content search. It starts off and requires at least three characters. | Local Files list |
| `F4` | Toggle case sensitivity | Files list while searching |
| `F5` | Include or skip ignored folders and binary content | Local Files list while searching |
| `Up` / `Down` | Move selection | Files list |
| `Shift+Up` / `Shift+Down` | Select a range from the starting row. Reverse direction to shrink it. | Files list and search results |
| `F6` | Keep the current item selected while moving, or release it | Files list and search results |
| `F7` / `F8` | Copy names / full paths, one per line, for the highlighted selection | Files list and search results |
| `Ctrl+N` | Create a new folder in the current folder with its default name highlighted | Files list |
| `Ctrl+X` | Move or copy the highlighted selection to a folder via popup (creates missing folders; `Ctrl+T` switches Move/Copy) | Files list and search results |
| `F10`, `Ctrl+L` | Open the Actions palette (fuzzy search every button, filter, sort, pin, split, preview, and file action) | Files list, search results, and preview |
| `Ctrl+T` | Open the Terminal here menu (open shell on right or bottom) | Local Files in the native window |
| `F9` | Open a shell split on the right in the highlighted folder or the highlighted file's containing folder | Local Files in the native window |
| `F12` / `Shift+F12` | Cycle sort column (`Name`, `Kind`, `Size`, `Modified`) / reverse sort order | Files list and search results |
| `Cmd+Delete` (macOS; with or without `Fn`), `Ctrl+Delete` | Confirm deletion of selected files and empty folders (prompts for Force delete if a folder is non-empty). Cancel is selected first. | Files list and search results |
| `Delete` (forward Delete; `Fn+Delete` on Mac) | Does nothing and shows a status bar hint for the delete shortcut | Files list with empty search |
| `Cmd+Z` on macOS in Next, `Ctrl+Z` | Undo the last move, deletion or rename in this pane. For a drop across splits, undo in the destination pane. | Files list with empty search |
| `F11` | Undo the last file operation, including while searching | Files list and search results |
| `PageUp` / `PageDown` | Move one page | Files list with preview closed |
| `Ctrl+U` | Move one page up | Files list with empty search |
| `Ctrl+D` | Move one page down | Files list |
| `Ctrl+A` | Select all visible items | Files list with empty search |
| `Home` / `End` | First / last item (or start / end of search text while searching) | Files list |
| `Enter` | Enter the selected folder or open the file | Files list and search results |
| `Right` | Expand a folder inline, then select its first visible child | Files list with empty search |
| `Right` | Preview a file, then focus its preview | Files list with empty search |
| `Left` | Close the preview first, then collapse an expanded folder, select a nested item's parent, jump to the first row, or go up from the first row (fresh press) | Files list with empty search |
| `Left` / `Right` | Move the caret left / right in the search box | Files list while searching |
| `Backspace` (`Delete` on Mac) | Delete a character (does nothing when search is empty) | Files list while searching |
| `Tab` / `Shift+Tab` | Next / previous filter, including pinned extension filters | Files list |
| `Ctrl+B` | Open the pins menu to pin or unpin the current folder, create an extension filter, or manage pins | Files list |
| `.` | Show or hide hidden items | Files list with empty search |
| `F1` | Open help for the files browser, or for SSH in SSH files mode | Files list |
| `F2` | Rename | Files list |
| `Cmd+R` | Rename | Files list, native window on macOS |
| `Ctrl+R` | Rename | Files list, everywhere else |
| `Cmd+Enter` | Open in the default desktop app | Files list, native window on macOS |
| `Ctrl+O` | Open in the default desktop app | Files list |
| `Space` | Open or close the preview | Files list with empty search |
| `Cmd+P` | Open or close the preview | Files list, native window on macOS |
| `Ctrl+P` | Open or close the preview | Files list, everywhere else |
| `Cmd+G` | Leave and `cd` to this folder | Files list, native window on macOS |
| `Ctrl+G` | Leave and `cd` to this folder | Files list, everywhere else |
| `q` | Quit | Files list with empty search |
| `Esc` | Clear selection, unfocus preview, clear search, close preview, then quit | Files list |
| `Ctrl+C` | Cancel the active overlay, menu, dialog, or drag; clear a status notice on first press; otherwise quit | Files list, preview, drag, dialogs |

### Preview panel

The panel appears when the view is at least 90 columns wide. In a narrower view, the preview keys explain that more room is needed. `Cmd+P` reaches `files` through the Kitty keyboard protocol. Browsing keys keep working while it is open, except these:

| Shortcut | Action | Active in |
|---|---|---|
| `Up` / `Down` | Scroll the preview or turn a drawn page. Before focus, selection changes update the preview. | Files preview focused with `Right` |
| `Left` / `Right` | Pan a table preview sideways | Files `.Table` preview focused with `Right` |
| `Home`, `g` / `End`, `G` | Jump to top / bottom, or first / last drawn page | Files preview focused with `Right` |
| `=` | Reset the preview split width | Files preview focused with `Right` |
| `Esc` | Return focus to the list (press again to close preview) | Files preview focused with `Right` |
| `Left` | Close the preview and return to the list | Files non-table preview |
| `PageUp` / `PageDown` | Scroll the preview, or turn a drawn page | Files preview |
| `Shift+Left` / `Shift+Right` | Move the divider left / right to resize the preview | Files preview |
| Drag the divider | Resize the preview | Files preview |
| Double-click the divider | Reset the preview width | Files preview |
| `Esc` | Close the preview | Files preview with empty search |
| Wheel over the preview | Scroll or turn pages | Files preview |
| Sideways scroll, `Shift`+wheel | Scroll a table sideways | Files preview in an external terminal |

### Text fields

| Shortcut | Action | Active in |
|---|---|---|
| `Enter` | Save the new name | Rename field |
| `Esc`, `Ctrl+C` | Cancel | Rename field |
| `Left` / `Right` | Move the caret left / right | Rename and search fields |
| `Alt+Left` / `Alt+Right`, `Ctrl+Left` / `Ctrl+Right` | Move by word | Rename and search fields |
| `Home`, `Ctrl+A` / `End`, `Ctrl+E` | Start / end of text | Rename and search fields |
| `Backspace` / `Delete` | Delete before / after the caret | Rename and search fields |
| `Ctrl+W` | Delete the previous word | Rename and search fields |
| `Ctrl+U` / `Ctrl+K` | Delete to the start / end | Rename and search fields |
| `Ctrl+Z` | Undo | Rename and search fields |
| `Ctrl+Y`, `Ctrl+Shift+Z` | Redo | Rename and search fields (use `Ctrl+Y` in the native window on Linux and Windows) |
| `Mod+V` | Paste | Rename and search fields |

### Dragging and dialogs

| Shortcut | Action | Active in |
|---|---|---|
| Hold `Option`/`Alt` or `Ctrl` | Copy instead of move | Files drag |
| `Esc`, `Ctrl+C` | Cancel the drag | Files drag |
| Wheel | Scroll the list | Files drag |
| `Tab` / `Shift+Tab`, `Left` / `Right` | Switch between Cancel and confirm | Files confirmation dialogs |
| `Home` / `End` | Focus Cancel / confirm | Files confirmation dialogs |
| `Enter`, `Space` | Press the focused button (Cancel at first) | Files confirmation dialogs |
| `d` / `D` | Confirm delete (or Force delete) / download | Delete and Download dialogs |
| `k` / `K` | Confirm Keep both | Name clash dialog |
| `o` / `O` | Confirm Open / Overwrite | Open executable, external app, and Overwrite dialogs |
| `c` / `C`, `Esc`, `Ctrl+C` | Cancel | Files confirmation dialogs |
| `Tab` / `Shift+Tab` | Cycle input, Move/Copy mode, Cancel, and confirm | Files move/copy dialog |
| `Ctrl+T` | Toggle between Move and Copy | Files move/copy dialog |
| `Up` / `Down` | Pick a matching folder suggestion | Files move/copy dialog |
| `Enter` | Accept highlighted suggestion, or move/copy items (creating missing folders) | Files move/copy dialog |
| `Ctrl+A` | Select the whole destination path or field | Files move/copy dialog, pin editor, and inline rename/new folder |
| `Esc`, `Ctrl+C` | Cancel | Files move/copy dialog, menus, pin manager, pin editor, Actions palette |
| `Up` / `Down`, `j` / `k`, `Home` / `End`, `Enter` | Navigate and run items | Pins menu, Manage pins, Terminal here menu |
| `r` / `d` (or `b`) | Open terminal on right / bottom | Terminal here menu |
| `e`, `d`/`r`/`Delete`, `J`/`K` (`Shift+Down`/`Shift+Up`) | Rename, remove, or reorder the highlighted pin | Manage pins |
| `Up` / `Down`, `Ctrl+P` / `Ctrl+N`, `Tab` / `Shift+Tab`, `PageUp` / `PageDown`, `Enter` | Filter, navigate, and run any command | Actions palette (`F10`, `Ctrl+L`) |

### Mouse

| Action | Result | Active in |
|---|---|---|
| Drag a highlighted row | Show up to five names and the remaining count beside the pointer. A selected folder includes its children once. | Files list and search results |
| Click Copy name, Copy path, Move or Delete | Act on the highlighted selection. Move opens a destination folder popup; Delete asks for confirmation. | Files list and search results selection bar |
| Click `+ Folder` | Show a new folder row at the top with its name highlighted for renaming (`Enter` creates, `Esc` cancels) | Files top bar |
| Click Undo | Undo the last move, deletion or rename in this pane | Files status bar |
| Click `Terminal here ▾` | Open a menu to launch a shell on the right or bottom at the highlighted folder or file's parent (`Esc` or click outside to close) | Local Files toolbar in native windows at least 96 columns wide |
| Click a folder name | Enter it | Files list |
| Click the Home icon before All | Open the local or remote home folder, clear search and select All | Files filter bar when the home folder is known |
| Click a pin | Open the pinned folder, or apply the pinned extension filter | Files filter bar |
| Click `×` beside a pin | Remove that pin | Files filter bar |
| Click `+` | Open Pins to pin or unpin this folder, add a filter, or manage pins | Files filter bar |
| Click Content on the right of the search bar | Toggle content search | Local Files list |
| Click All, Files, Folders or Content | Choose a search mode. Content appears when enabled locally. | Files list while searching |
| Click Case or Aa | Toggle case sensitivity | Files list while searching |
| Click Include ignored or +Ignored | Include or skip ignored folders and binary content | Local Files list while searching |
| Click a file | Preview it, or open it when the view is too narrow | Files list |
| Double-click a file | Open it | Files list |
| `Cmd`+click | Open in the default app | Files list, native window on macOS |
| `Option`+click | Open in the default app | Files list, external terminal on macOS |
| `Ctrl`+click | Open in the default app | Files list on Linux and Windows |
| Drag onto a folder or the path bar | Move into the folder or up one level | Files list |
| Drag into another split | Move there, or insert the path at a prompt | Files list (native window) |
| Wheel | Scroll the list | Files list |
| Click a column heading | Sort, or reverse the sort | Files list |
| Click outside the field | Cancel renaming | Rename field |

### SSH files mode

The files shortcuts above also apply in SSH files mode in the native window, with these differences:

| Shortcut | Action | Active in |
|---|---|---|
| `Cmd+E` (macOS), `Ctrl+Shift+B` (Linux) | Switch between the SSH terminal and files mode | SSH terminal and SSH files mode |
| `Esc` | Cancel a running transfer or remote search first | SSH files mode while work is running |
| `Esc` | Return to the terminal | SSH files mode with empty search and no preview |
| `q` | Return to the terminal | SSH files mode with empty search |
| `Cmd+G` (macOS), `Ctrl+G` (Linux) | Return and `cd` the remote shell to this folder | Remote view in SSH files mode |
| `Cmd+G` (macOS), `Ctrl+G` (Linux) | Explain that this works in the remote view | Local view in SSH files mode |
| `Cmd+W` (macOS), `Ctrl+Shift+W` (Linux) | Return to the terminal and keep the SSH session | SSH files mode |
| `Cmd+Option+W` (macOS), `Ctrl+Alt+Shift+W` (Linux) | Return to the terminal; press again there to close the tab | SSH files mode |
| Click × on the tab | Return to the terminal; click again there to close the tab | Tab showing SSH files mode |
| `Ctrl+C` | Close this view; closing the last one returns to the terminal | SSH files mode |
| Drag between machines | Always copy | SSH files mode |
| Drag within one machine | Move, or copy with `Option`/`Alt` or `Ctrl` | SSH files mode |
| Drop a remote item on a prompt | Insert `host:/path`, or the plain path on the same host | Another split's prompt |

## Help screen

Opened by `help [topic]`, `F1` or the `?` button in `files`, `:help [topic]` in the editor, or **Help: Commands and Shortcuts** in the window's command palette. That palette entry has no default key; bind one to `show_help` in `next.toml`.

| Shortcut | Action | Active in |
|---|---|---|
| Type | Search all commands and shortcuts | Help screen |
| `/` | Ignored, so a search can be started the Vim way | Help screen with empty search |
| `Up`, `Ctrl+P`, `Ctrl+K` / `Down`, `Ctrl+N`, `Ctrl+J` | Scroll one line | Help screen |
| `PageDown`, `Ctrl+D`, `Ctrl+F` | Page down | Help screen |
| `Space` | Page down | Help screen with empty search |
| `PageUp`, `Ctrl+B` | Page up | Help screen |
| `Home` / `End` | Top / bottom | Help screen |
| `Tab`, `Right` / `Shift+Tab`, `Left` | Next / previous section | Help screen with empty search |
| `Tab`, `Shift+Tab`, `Left`, `Right` | Leave the search and return to the section | Help screen while searching |
| `Backspace` / `Ctrl+W` / `Ctrl+U` | Delete a character / a word / the whole search | Help screen while searching |
| `Mod+V` | Paste into the search | Help screen |
| `Esc` | Clear the search, then close | Help screen |
| `q`, `Q` | Close | Help screen with empty search |
| `Ctrl+C`, `F1` | Close | Help screen |
| Click a section | Show that section | Help screen |
| Click × | Close | Help screen |
| Wheel | Scroll | Help screen |

## Viewers

### Text preview

Text preview covers JSON, SQLite, archives, `.odt`, hex dumps, error messages, and the text view of PDF and Office documents.

| Shortcut | Action | Active in |
|---|---|---|
| `j`, `Down` / `k`, `Up` | Scroll one line | Text preview |
| `Space`, `PageDown` | Page down | Text preview |
| `PageUp` | Page up | Text preview |
| `g` / `G` | Top / bottom | Text preview |
| `t` | Return to drawn pages | Text view of PDF, Word, and PowerPoint |
| `q`, `Esc`, `Enter`, `Ctrl+C` | Close | Text preview |

### Markdown

Markdown files open with the editor on the left and the preview on the right. The editor keeps its usual shortcuts and adds the ones below. "Preview" means the full-window preview, or the split preview while it has focus.

| Shortcut | Action | Active in |
|---|---|---|
| `Ctrl+K` | Switch between the split and the full-window preview | Markdown editor in Normal, Visual, and Insert; Preview |
| `Ctrl+W` | Move focus between the editor and the preview | Markdown editor in Normal and Visual; Preview |
| `Space t` | Open the full-window preview | Markdown editor in Normal and Visual |
| `Space s` | Hide or show the split preview | Markdown editor in Normal and Visual |
| `Space e` | Focus the preview | Markdown editor in Normal and Visual |
| `Space <` / `Space >` | Move the divider left / right to resize the split | Markdown editor in Normal and Visual, while the split is shown |
| `Space =` | Reset the split width | Markdown editor in Normal and Visual, while the split is shown |
| `t` | Switch between the split and the full-window preview | Preview |
| `e`, `p` | Return to the editor | Preview |
| `j`, `Down`, `Ctrl+E` / `k`, `Up`, `Ctrl+Y` | Scroll one line | Preview |
| `d`, `Ctrl+D` / `u`, `Ctrl+U` | Half page down / up | Preview |
| `Space`, `f`, `PageDown` / `b`, `PageUp`, `Ctrl+B` | Page down / up | Preview |
| `g`, `Home` / `G`, `End` | Top / bottom | Preview |
| `]` / `[` | Next / previous heading | Preview |
| `o` | Open the outline | Preview |
| `/`, `Ctrl+F`, `Mod+F` | Search | Preview |
| `n`, `Mod+G` / `N` | Next / previous match | Preview |
| `Tab` / `Shift+Tab` | Select the next / previous link | Preview |
| `Enter` | Follow the selected link | Preview |
| `y`, `Mod+C` | Copy the selected link | Preview |
| `Backspace`, `Ctrl+O` | Return to the position before a jump | Preview |
| `s` | Turn synchronized scrolling on or off | Split preview |
| `Shift+Left` / `Shift+Right` | Move the divider left / right to resize the split | Split preview |
| `=` | Reset the split width | Split preview |
| `Mod+S` / `Mod+W` | Save / close | Preview |
| `Esc` | Clear the selected link or search, then close (or return to the editor in the split) | Preview |
| `q`, `Q` | Close (or return to the editor in the split) | Preview |
| `Ctrl+C` | Clear the selected link or search, then close | Preview |
| `Enter` / `Esc` | Keep / cancel the search | Preview search |
| `Down` / `Up` | Next / previous match | Preview search |
| `j`, `Down`, `Tab` / `k`, `Up`, `Shift+Tab` | Move through headings | Preview outline |
| `Enter` | Jump to the heading | Preview outline |
| `Esc`, `o`, `q` | Close the outline | Preview outline |
| Click a link | Follow it | Preview, focused or not |
| Click `copy` on a code block | Copy the code | Preview, focused or not |
| Click text | Move the editor cursor to that source line | Split preview without focus |
| Click the preview title | Focus the preview | Split preview |
| Click a header button | Search, outline, sync, full view, edit, hide, or close | Preview, focused or not |
| Drag the divider, or the column on either side of it | Resize the split. The editor's scrollbar thumb still scrolls | Markdown split |
| Double-click the divider | Reset the split width | Markdown split |

### HTML

HTML files (`.html`, `.htm`) open like Markdown with the code editor on the left and a fast read-only `blood-browser` preview on the right. HTML preview reuses the same split, focus, scroll, resize, save, and close shortcuts as Markdown, with two additions:

| Shortcut | Action | Active in |
|---|---|---|
| `r` or click **Reload** | Reload the rendered preview (uses unsaved edits via a temporary sibling file) | HTML preview |
| `o` or click **Open** | Open the file in the system browser | HTML preview |
| Click **Full** / **Edit** / `×` | Switch to full preview, return to split, hide the preview pane (in split), or close (in full) | HTML preview header, focused or not |
| Wheel, or click or drag the scrollbar | Scroll the preview | Preview, focused or not |

### Drawn pages

Covers PDF, Word, PowerPoint, and the page view of Excel workbooks.

| Shortcut | Action |
|---|---|
| `n`, `N`, `l`, `j`, `Space`, `Right`, `Down`, `PageDown` | Next page |
| `p`, `P`, `h`, `k`, `Left`, `Up`, `PageUp` | Previous page |
| `g`, `Home` | First page |
| `G`, `End` | Last page |
| `t`, `T` | Switch to text, or back to the grid for Excel |
| `q`, `Q`, `Esc`, `Enter` | Close |

### Grid

Covers Excel, CSV, and TSV.

| Shortcut | Action |
|---|---|
| `h` `j` `k` `l`, arrows | Move one cell |
| `Enter` | Move down one cell |
| `Space`, `PageDown`, `Ctrl+D`, `Ctrl+F` | Page down |
| `b`, `PageUp`, `Ctrl+U`, `Ctrl+B` | Page up |
| `g` / `G` | First / last row |
| `0`, `Home` / `$`, `End` | First / last column |
| `Tab`, `]`, `n` | Next sheet |
| `Shift+Tab`, `[`, `p` | Previous sheet |
| `t`, `T` | Show drawn pages (Excel only) |
| `q`, `Q`, `Esc`, `Ctrl+C` | Close |
| Click | Select a cell or a sheet tab |
| Wheel | Scroll three rows |
| Sideways scroll, `Shift`+wheel | Scroll sideways (external terminal) |

### Image

| Shortcut | Action |
|---|---|
| `q`, `Q`, `Esc`, `Enter` | Close |

## Editor

"Visual" below covers Visual, Visual Line, and Visual Block. "Insert" also covers Replace.

### Desktop shortcuts

`Mod` is forwarded by the native window. In an external terminal these work only if that terminal passes the keys through.

| macOS | Linux / Windows | Action | Active in |
|---|---|---|---|
| `Cmd+S` | `Ctrl+Shift+S` | Save | All editor modes and panels except confirmations |
| `Cmd+W` | `Ctrl+Shift+W` | Close the editor | All editor modes and panels except confirmations |
| `Cmd+C` | `Ctrl+Shift+C` | Copy the selection, or the current line | Normal, Visual, Insert |
| `Cmd+X` | `Ctrl+Shift+X` | Cut the selection, or the current line | Normal, Visual, Insert |
| `Cmd+V` | `Ctrl+Shift+V` | Paste | All editor modes, Find, Palette |
| `Cmd+A` | `Ctrl+Shift+A` | Select all | Normal, Visual, Insert |
| `Cmd+Z` | `Ctrl+Shift+Z` | Undo | Normal, Visual, Insert, Find |
| `Cmd+Shift+Z` | — | Redo | Normal, Visual, Insert |
| `Cmd+F` | `Ctrl+Shift+F` | Open Find | Normal, Visual, Insert |
| `Cmd+P` | — | Toggle the editor palette | Normal, Visual, Insert, Palette |
| `Cmd+G` | `Ctrl+Shift+G` | Next search match | Normal, Visual, Insert, Find |
| `Shift`+arrow, `Home`, `End`, `PageUp`, `PageDown` | Same | Start or extend a selection | Normal, Visual, Insert |

`Cmd+P`, `Cmd+G`, and `Ctrl+Shift+G` reach the editor through the Kitty keyboard protocol. On macOS, `Ctrl+Shift` with X, A, S, Z, W, P, or G also works. In the command line, every `Mod` key except paste, save, and close first cancels the command.

### Space menu

Active in Normal and Visual. Press `Space`, then one of these keys.

| Key | Action |
|---|---|
| `f`, `/` | Find |
| `r` | Find and replace |
| `p`, `Space` | Command palette |
| `y` | Copy |
| `x` | Cut |
| `P` | Paste |
| `a` | Select all |
| `u` | Undo |
| `w` | Save |
| `q` | Close |
| `n` | Toggle relative line numbers |
| `h` | Clear search highlight |
| `t` | Full-window preview (Markdown only) |
| `s` | Hide or show the split preview (Markdown only) |
| `e` | Focus the preview (Markdown only) |
| `<` / `>` | Move the split divider left / right (Markdown only) |
| `=` | Reset the split width (Markdown only) |

### Motions

Active in Normal, Visual, and after an operator. Most accept a count.

| Shortcut | Action |
|---|---|
| `h`, `Left`, `Ctrl+H` | Left |
| `Backspace` | Left (Normal and after an operator) |
| `l`, `Right` | Right |
| `j`, `gj`, `Down`, `Ctrl+N`, `Ctrl+J` | Down |
| `k`, `gk`, `Up`, `Ctrl+P` | Up |
| `+`, `Enter` / `-` | First non-blank of the next / previous line |
| `_` | First non-blank of this line |
| `w` / `W` | Next word / WORD |
| `b` / `B` | Previous word / WORD |
| `e` / `E` | End of word / WORD |
| `ge` / `gE` | End of previous word / WORD |
| `0`, `g0`, `Home` | Start of line |
| `^`, `g^` | First non-blank |
| `$`, `g$`, `End` | End of line |
| `g_` | Last non-blank |
| `gm` | Middle of the screen width |
| `\|` | Go to column |
| `gg` / `G` | First / last line, or line `{count}` |
| `f{c}` / `F{c}` | Find a character forward / backward |
| `t{c}` / `T{c}` | Stop before a character forward / backward |
| `;` / `,` | Repeat the character search / reverse it |
| `%` | Matching bracket, or `{count}`% of the file |
| `}` / `{` | Next / previous paragraph |
| `)` / `(` | Next / previous sentence |
| `H` / `M` / `L` | Top / middle / bottom of the screen |
| `/` / `?` | Search forward / backward |
| `n` / `N` | Next / previous match |
| `*` / `#` | Search for the word under the cursor forward / backward |
| `'{m}` / `` `{m} `` | Jump to a mark's line / exact position |

Marks are `a`–`z`, `A`–`Z`, `'` (before the last jump), `<` and `>` (last selection), and `^` (last insert).

### Scrolling

Active in Normal and Visual.

| Shortcut | Action |
|---|---|
| `Ctrl+D` / `Ctrl+U` | Half page down / up |
| `Ctrl+F`, `PageDown` / `Ctrl+B`, `PageUp` | Page down / up |
| `Ctrl+E` / `Ctrl+Y` | Scroll one line down / up |
| `zz` / `zt` / `zb` | Put the line at the center / top / bottom |
| `z.` / `z Enter` / `z-` | Same, and move to the first non-blank |

### Normal mode

| Shortcut | Action |
|---|---|
| `i` / `a` | Insert before / after the cursor |
| `I` / `A` | Insert at the first non-blank / end of line |
| `gI` / `gi` | Insert at column 0 / where insert last stopped |
| `o` / `O` | Open a line below / above |
| `R` | Replace mode |
| `v` / `V` / `Ctrl+V` | Visual / Visual Line / Visual Block |
| `gv` | Reselect the last selection |
| `d` / `c` / `y` | Delete / change / yank over a motion |
| `>` / `<` / `=` | Indent / outdent / reindent |
| `g~` / `gu` / `gU` | Toggle case / lowercase / uppercase |
| Doubled operator, such as `dd` or `guu` | Apply to the whole line |
| `x`, `Delete` / `X` | Delete the character under / before the cursor |
| `s` / `S` | Change characters / the line |
| `C` / `D` | Change / delete to the end of the line |
| `Y` | Yank the line |
| `r{c}` | Replace one character |
| `p` / `P` | Put after / before |
| `gp` / `gP` | Put after / before and leave the cursor after the text |
| `u` / `Ctrl+R` | Undo / redo |
| `.` | Repeat the last change |
| `&` | Repeat the last substitution |
| `~` | Toggle case |
| `J` / `gJ` | Join lines with / without a space |
| `Ctrl+A` / `Ctrl+X` | Increase / decrease a number |
| `"{r}` | Use a register (also in Visual) |
| `m{a-z}` | Set a mark |
| `m'`, `` m` `` | Add the position to the jump list |
| `Ctrl+O` / `Ctrl+I`, `Tab` | Jump back / forward |
| `q{r}` / `q` | Start / stop recording a macro |
| `@{r}` / `@@` / `@:` | Play a macro / replay the last / repeat the last `:` command |
| `:` | Open the command line |
| `ZZ` / `ZQ` | Save and close / close without saving |
| `Ctrl+G` | Show file info |
| `Ctrl+L` | Accepted as redraw, with no other effect |
| `Esc`, `Ctrl+C`, `Ctrl+[` | Cancel a pending command |

Registers: `a`–`z` (uppercase appends), `0`–`9`, `"`, `-`, `_` (discard), `+` and `*` (clipboard), `.`, `:`, `/`, `%`.

### Text objects

After an operator or in Visual, press `i` (inside) or `a` (around), then:

| Key | Object |
|---|---|
| `w` / `W` | Word / WORD |
| `s` / `p` | Sentence / paragraph |
| `"`, `'`, `` ` `` | Quoted text |
| `(`, `)`, `b` | Parentheses |
| `[`, `]` | Brackets |
| `{`, `}`, `B` | Braces |
| `<`, `>` | Angle brackets |
| `t` | Tag |

### Visual mode

| Shortcut | Action |
|---|---|
| `d`, `x`, `Delete`, `Backspace` | Delete |
| `c`, `s` | Change |
| `y` | Yank |
| `>`, `<`, `=` | Indent, outdent, reindent |
| `~`, `u`, `U` (or with `g`) | Toggle case, lowercase, uppercase |
| `r{c}` | Replace every selected character |
| `X`, `D` | Delete whole lines (in a block, `X` deletes the block and `D` deletes to the line ends) |
| `Y` | Yank whole lines (in a block, the block) |
| `C` | Change whole lines (in a block, to the line ends) |
| `S`, `R` | Change whole lines |
| `J` / `gJ` | Join lines with / without a space |
| `p`, `gp`, `gP` | Replace with the register |
| `P` | Replace with the register and keep it |
| `o` | Go to the other end |
| `O` | Go to the other end, or the other corner on the same line in a block |
| `I` / `A` | Insert before / after the selection, on every row in a block |
| `v`, `V`, `Ctrl+V` | Switch selection type, or leave if already in it |
| `gv` | Swap with the previous selection |
| `Ctrl+A` / `Ctrl+X` | Increase / decrease numbers |
| `:` | Open the command line for the selection |
| `Esc`, `Ctrl+C` | Leave Visual mode |

When a selection was started from Insert mode with the mouse or `Shift`+arrows, typing replaces it, `Backspace` and `Delete` remove it, and arrows drop it.

### Insert mode

| Shortcut | Action |
|---|---|
| `Esc`, `Ctrl+C`, `Ctrl+[` | Return to Normal |
| Arrows, `Home`, `End`, `PageUp`, `PageDown` | Move |
| `Enter`, `Ctrl+J`, `Ctrl+M` | New line |
| `Backspace`, `Ctrl+H` / `Delete` | Delete before / after |
| `Ctrl+W` | Delete the previous word |
| `Ctrl+U` | Delete back to the indentation |
| `Tab` | Insert indentation |
| `Ctrl+T` | Indent the line |
| `Ctrl+D`, `Shift+Tab` | Outdent the line |
| `Ctrl+R {r}` | Insert a register |
| `Ctrl+O` | Run one Normal command |

### Command line

Opened with `:`, `/`, or `?`.

| Shortcut | Action |
|---|---|
| `Enter` | Run |
| `Esc`, `Ctrl+C` | Cancel |
| `Backspace` on an empty line | Cancel |
| `Tab` / `Shift+Tab` | Next / previous completion (`:` only) |
| `Up`, `Ctrl+P` / `Down`, `Ctrl+N` | Older / newer history |
| `Ctrl+R` | Insert the unnamed register |

These editing keys work in the command line and the find panel:

| Shortcut | Action |
|---|---|
| `Left` / `Right` | Move |
| `Home`, `Ctrl+A`, `Ctrl+B` / `End`, `Ctrl+E` | Start / end |
| `Backspace`, `Ctrl+H` / `Delete` | Delete before / after |
| `Ctrl+W` / `Ctrl+U` | Delete the previous word / everything before the cursor |

### Find panel

| Shortcut | Action | Active in |
|---|---|---|
| `Enter` | Next match | Find field |
| `Enter` | Replace one match | Replace field |
| `Down`, `Ctrl+N` | Next match | Both fields |
| `Shift+Enter`, `Up`, `Ctrl+P` | Previous match | Both fields |
| `Tab`, `Shift+Tab` | Switch fields, showing Replace if hidden | Both fields |
| `Ctrl+S` | Replace all | Both fields, while Replace is shown |
| `Ctrl+Enter`, `Alt+Enter` | Replace all | Both fields |
| `Ctrl+G`, `Alt+C` | Toggle match case | Both fields |
| `Ctrl+O`, `Alt+W` | Toggle whole word | Both fields |
| `Ctrl+T`, `Alt+R` | Toggle regex | Both fields |
| `Ctrl+L`, `Alt+L` | Toggle in selection | Both fields |
| `Ctrl+R`, `Mod+V` | Paste | Both fields |
| `Mod+C` | Copy the field | Both fields |
| `Mod+F` | Return to the find field | Both fields |
| `Esc`, `Ctrl+C` | Close | Both fields |

### Editor panels

| Shortcut | Action | Active in |
|---|---|---|
| `Down`, `Ctrl+N`, `Tab` | Next item | Palette, Menu, Info, Unsaved changes |
| `Up`, `Ctrl+P`, `Shift+Tab` | Previous item | Palette, Menu, Info, Unsaved changes |
| `j` / `k` | Next / previous item | Menu, Info |
| `Enter` | Choose | Palette, Menu, Unsaved changes |
| `Esc`, `Ctrl+C` | Close or cancel | Palette, Unsaved changes |
| `Backspace`, `Ctrl+W`, `Ctrl+U` | Edit the filter | Palette |
| `x` / `c` / `p` | Cut / copy / paste | Menu |
| Any other key | Close | Menu, Info |
| `Right`, `l` / `Left`, `h` | Next / previous button | Unsaved changes |
| `s`, `y` | Save and close | Unsaved changes |
| `d`, `n` | Discard changes | Unsaved changes |
| `c` | Cancel | Unsaved changes |
| `y` / `n` | Replace / skip this match | `:s///c` prompt |
| `a` | Replace all remaining | `:s///c` prompt |
| `l` | Replace this match and stop | `:s///c` prompt |
| `q`, `Esc`, `Ctrl+C` | Stop | `:s///c` prompt |

Info is the list shown by commands such as `:reg`, `:marks`, and `:set`.

### Mouse

| Action | Result |
|---|---|
| Click | Move the cursor, or press a button |
| Drag | Select |
| `Shift`+click | Extend the selection |
| Double-click / triple-click | Select a word / a line |
| `Option`/`Alt`+drag | Select a block |
| Right-click | Open the editing menu |
| Wheel | Scroll text, or move through the palette and info lists |
| Click or drag the scrollbar | Jump in the file |
| Click outside a panel | Close the panel |
| Click a completion above the command line | Choose that completion |

## Where shortcuts are defined

| Area | Source |
|---|---|
| Window shortcuts | `.blood/source/apps/bterm/keymap.blood`, overrides in `config/next.toml` |
| Window overlays and routing | `.blood/source/apps/bterm/main.blood` |
| Pane shortcuts and mouse | `.blood/source/pkg/ui/terminal/input.blood`, `session.blood`, `patch/copy.blood` |
| Editor forwarding | `patch/editor.blood` |
| Command dividers | `patch/dividers.blood`, `patch/dividers.blood.inc` |
| Cross-split drag, `Cmd`+click, `Cmd+Enter`, `Cmd+R`, and SSH files mode | `patch/files_drag.blood.inc` |
| Shell prompt | `shell/.zshrc`, `navigation.zsh`, `suggest.zsh`, `startup.zsh`, overrides in `~/.nextrc` |
| Files browser | `files/view.blood`, `rename.blood`, `drag.blood`, `external.blood`, `peek.blood`, `net.blood` |
| Files text fields and list | `.blood/source/pkg/tui/input.blood`, `kit/table.blood` |
| Help screen | `view/help.blood`, `patch/help.blood` |
| Move split pane | `patch/move_pane.blood` |
| Viewers | `view/ui.blood`, `view/grid.blood`, `view/md_ui.blood` |
| Editor modes | `view/vim.blood`, `view/vim_motion.blood` |
| Editor command line | `view/vim_ex.blood` |
| Editor find panel | `view/editor_find.blood` |
| Editor panels and mouse | `view/editor_ui.blood` |

At the Next Zsh prompt during assistant generation, click `[Abort]` or press `Ctrl+C` to stop generation and discard the proposal.
