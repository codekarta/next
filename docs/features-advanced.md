# Advanced Next features

These features go beyond a plain shell. Several also work in an external terminal; items marked native window apply only to `./start --window`.

1. Launch a native Next window in the current directory with `./start --window`.
2. Double-click the window title to expand the window to the screen, and double-click again to restore the previous size. (native window)
3. Click within the active command to move the cursor.
4. Click a prompt breadcrumb to navigate to that directory.
5. Underline clickable paths and listing entries only on hover in the native window. (native window)
6. Click a folder in plain `ls` output to enter it.
7. Click a file in plain `ls` output to open it inside the terminal.
8. Show clickable hidden entries with `ls -a` or `ls -A`.
9. Keep names clickable in long listings such as `ls -l` and `ls -la`.
10. List a specific directory with clickable entries using `ls directory` or `ls -la directory`.
11. Browse the current folder in a full-screen terminal view with `files`.
12. Search names in the current folder and its subfolders, filter by folders, files, images, docs, PDF, or sheets, sort columns, and show hidden items in `files`.
13. Open a folder or file from `files` without leaving the terminal. Text, images, and known previews open directly. Unknown binary files stay closed. Executables ask for confirmation first.
14. Press Enter to enter the selected folder or open the selected file in `files`. Press Left from the first row at the top level (fresh press) to go up a folder.
15. Press `g` in `files` to leave the browser and `cd` to the folder you were viewing.
16. Press Ctrl-G before a click in an external terminal to enable one-time mouse navigation.
17. Print files with syntax highlighting using `cats`.
18. Show images inline with `cats`.
19. Use `open` and `edit` interchangeably for text files, images, and document previews.
20. Create a new text file by opening a new path and saving it.
21. Edit text in a full-screen Blood editor inside the terminal that understands everyday Vim commands.
22. Use Normal, Insert, Replace, Visual, Visual Line, Visual Block, and Command-line modes.
23. Show relative line numbers, syntax highlighting with italic comments, indent guides, and the active line while editing.
24. Save changes with `:w`, `Space w`, or Cmd-S (Ctrl-Shift-S outside macOS).
25. Close the editor with `:q`, `ZZ`, `Space q`, Cmd-W, or the × button. Esc only cancels. Unsaved changes open a dialog with Save, Discard, and Cancel.
26. Undo and redo with `u` and Ctrl-R, or Cmd-Z and Cmd-Shift-Z. Each Vim command, including a whole Insert session, is one undo step.
27. Search with `/`, `?`, `*`, and `#`, see matches as you type, and move between them with `n` and `N`.
28. Click in the editor to move the cursor, drag to select, Shift-click to extend, double-click for a word, triple-click for a line, and use the wheel or scrollbar to scroll.
29. Keep binary files out of the editor and show a hex dump for types without a richer preview.
30. Preview PNG, JPEG, and other images with colored text blocks in this terminal.
31. Show images inline with Kitty graphics from `cats` in the native window. (native window)
32. Fit images to the terminal dimensions and preserve their aspect ratio.
33. Show the first frame of animated images.
34. Press q, Esc, or Enter to close an image and return to the shell.
35. Open images and text files from `files` with a working terminal.
36. Preview PDF files as drawn pages inside the terminal, including common Unicode fonts. Press `n`/`p` or the arrow keys to change pages, and `t` to switch to extracted text.
37. Preview `.docx` and `.odt` files as extracted text inside the terminal.
38. Preview `.xlsx` workbooks as tables inside the terminal.
39. Preview CSV and TSV files as aligned tables inside the terminal.
40. Pretty-print JSON files inside the terminal.
41. Open Markdown files in a split view with the editor on the left and a live rendered preview on the right.
42. Switch between the Markdown split and a full-window preview with Ctrl+K, or hide the split with `Space s`.
43. Press `e` in the Markdown preview to return to the Vim-style editor at the same place.
44. Inspect SQLite databases by table and sample rows inside the terminal.
45. List ZIP and tar archive contents inside the terminal.
46. Scroll a document preview with `j`/`k`, Space, and the arrow keys, then press `q` to close it.
47. Drag across terminal text to select it, even while the prompt is accepting mouse clicks. (native window)
48. Double-click to select a word and triple-click to select a line. (native window)
49. Hold Option and drag to make a rectangular block selection. (native window)
50. Shift-click to extend the current selection. (native window)
51. Hold Shift and drag to select text while a program such as Vim or tmux is using the mouse. (native window)
52. Copy the selection with Cmd-C, paste with Cmd-V, and select the whole buffer with Cmd-A. (native window)
53. Copy text as soon as a selection is finished. (native window)
54. Paste with a right-click. Hold Shift and right-click to paste while a program such as Vim is using the mouse. (native window)
55. Keep click-to-open paths and click-to-move-cursor working: a click without a drag still navigates. (native window)
56. Pinch in or out on the trackpad to change the terminal font size. Two-finger double-tap restores the default size. (native window)
57. Click a path component in `pwd` output to navigate to that directory.
58. Open images in the native window with Kitty graphics at the terminal pixel size. (native window)
59. Search file and folder names in subfolders from `files`.
60. Match a glob such as `*.blood` or a regular expression such as `feat.*md` automatically while searching names in `files`.
61. Filter `files` by Images, Docs, PDF, and Sheet after All, Folders, and Files.
62. Open Markdown, text, images, and known document previews from `files`.
63. Keep unknown binary files closed in `files`, and ask before opening an executable.
64. Scroll the `files` list with the mouse wheel or trackpad, and show a scrollbar on the right when the listing is taller than the view.
65. Show a colored icon beside every file and folder in `files`, chosen by file type and name, such as PDF, Word, Excel, images, audio, video, archives, databases, programming languages, `Makefile`, and `.gitignore`.
66. Give well-known folders such as `src`, `docs`, `tests`, and `Downloads` their own icons in `files`.
67. Fall back to emoji icons in `files` when the terminal lacks the bundled icon font, and choose a set with `FILES_ICONS=nerd`, `emoji`, or `off`.
68. Drag a file or folder in `files` onto another folder to move it there, or onto the path bar at the top to move it up one level. Press Esc to cancel.
69. Drag files and folders between `files` views in any vertical or horizontal split. Drop on a folder to put the item inside it, or anywhere else in that split to put it in the open folder. (native window)
70. Hold Option or Ctrl while dropping in `files` to copy the item instead of moving it.
71. Keep both items under a numbered name, or cancel, when a drop in `files` would clash with an existing name. Drops never overwrite anything.
72. Drag an item from `files` onto a shell prompt in another split to insert its path. (native window)
73. Hide the Kind, Modified, and Size columns in narrow `files` splits so names stay readable.
74. Show the icon and name of the item being dragged in `files` beside the mouse pointer, along with whether dropping will move or copy it.
75. Fit each PDF page inside the available terminal or split space, centered below the header, and refit it when the pane is resized.
76. Click Split right or Split down in the top bar of `files` to open another `files` view of the same folder in a new split. (native window)
77. Click the × button in the top bar of `files` to close that split without confirmation. On the only pane in a tab, it returns to the shell. (native window)
78. Preview `.docx` Word documents as drawn pages and `.pptx` presentations as drawn slides, with the same page keys as a PDF. Press `t` to switch to extracted text, which also opens when pages cannot be drawn.
79. Browse `.xlsx`, CSV, and TSV files in a read-only grid with column letters, row numbers, and the selected cell's full value. Move with the arrow keys, `hjkl`, the mouse wheel, or a click.
80. Switch between named sheets in a workbook with Tab and Shift-Tab or by clicking a tab, and see dates, percentages, and currency formatted.
81. Press `t` in an `.xlsx` grid to see the workbook's drawn pages, and `t` again to return to the grid.
82. Press Enter in `files` to open the selected folder or file, even right after clicking a filter. Tab and Shift-Tab switch filters, and the active filter is highlighted.
83. Combine counts, operators, motions, and text objects in the editor, as in `3dw`, `ci"`, `yap`, and `>ip`.
84. Repeat the last change with `.`, record macros with `q{a-z}`, and play them with `@{a-z}` or `@@`.
85. Use Vim registers, marks, and the jump list with Ctrl-O and Ctrl-I.
86. Run Ex commands with ranges, including `:s`, `:g`, `:v`, `:d`, `:y`, `:m`, `:t`, `:normal`, `:sort`, and `:set`, with history and Tab completion.
87. Copy, cut, paste, select all, save, undo, find, and close in the editor with Cmd on macOS and Ctrl-Shift elsewhere. Ctrl shortcuts belong to Vim. `Space` followed by a letter reaches the same actions in any terminal.
88. Share the system clipboard with other apps. Yanks go to the clipboard and deletes stay in Vim registers.
89. Select a rectangular block with Ctrl-V or Option-drag, then copy, paste, or edit every row of it.
90. Find and replace in a floating panel with match case, whole word, regex, and in-selection options. Regex replacements accept `$1`, `${name}`, and `$0`.
91. See key hints after `Space`, `g`, `z`, or `"`, search all editor actions in a command palette, and right-click for an editing menu.
92. Follow the terminal's light or dark background in the editor, with a color-coded status line, a cursor shaped by mode, and search marks on the scrollbar.
93. Forward Cmd shortcuts and Shift-click to the editor while it is open. (native window)
94. Rename the selected file or folder in `files` with Cmd+R (native window on macOS) or Ctrl+R (elsewhere), or F2. Edit the name in place, press Enter to save or Esc to cancel. Existing items are never overwritten.
95. Click a file in `files` to see a read-only preview in a pane on the right. The arrow keys move the preview along with the selection, and Enter or a double-click opens the full viewer or editor. Windows narrower than 90 columns open the full viewer directly.
96. Scroll the side preview with the wheel or Page Up and Page Down, and turn PDF pages, slides, and sheets with the arrows in its header. Esc closes the preview.
97. Open a file from `files` in its default desktop app with Cmd-click (native window on macOS), Option-click (other Mac terminals), Ctrl-click (Windows and Linux), Ctrl-O, or the App button in the preview. Executables, scripts, and installers ask for confirmation first.
98. Open a missing path with `open` or `edit` in an empty editor marked `[new]`. The file is created on the first save, and leaving without saving creates nothing.
99. Type `:` commands and `/` or `?` searches on the bottom row of the editor, as in Vim. Tab completions appear in one row above it.
100. List folders before files in plain `ls`, filling columns from top to bottom and sizing each column to its own names.
101. Shorten very long names in the middle of plain `ls` output when that fits more columns. Shortened entries stay clickable.
102. Print one full, clickable name per line with `ls -1`. Combine it with hidden entries or a directory, as in `ls -1a` or `ls -1 directory`.
103. Switch an `ssh` session in the native window to files mode with the **Files** button in the top bar, Cmd+E (Ctrl+Shift+B on Linux), or `files [dir]` at the remote prompt. Local files appear on the left and remote files on the right while the session keeps running.
104. Return to the SSH terminal with the same button or shortcut, Esc, `q`, ×, Cmd+W, or the × on the tab. The SSH connection stays open, and both file views keep their search, selection, and running transfers.
105. Open the remote view in the shell's current folder, and press `g` there to return and `cd` the remote shell to the folder shown. This works with bash and zsh on the server.
106. Drag between machines to copy in either direction. Within one machine a drag moves, or copies with Option or Ctrl. Name clashes offer Keep both, and drops never overwrite.
107. Search remote subfolders and transfer files in the background, with progress in the status line and Esc to cancel.
108. Open and edit remote files in the usual viewer. Saved edits upload when the editor closes, and `files` asks first if the file changed on the server.
109. Drop a remote item on a local prompt to insert `host:/path`, or on a prompt for the same host to insert the plain path.
110. Open the selected file from `files` in its default desktop app with Cmd+Enter. (native window on macOS)
111. Separate each command and its output from the next with a divider line, like Warp blocks. Press Cmd+L (Ctrl+Shift+L on Linux and Windows) to show or hide the dividers on all output, including earlier commands. The choice is remembered. (native window)
112. Spot failed commands by the blood red divider below them. Other dividers stay gray. (native window)
113. Open and close the side preview in `files` with Space when the search is empty, or with Cmd+P (native window on macOS) or Ctrl+P (elsewhere), even while searching.
114. Resize the side preview in `files` by dragging its divider or pressing Shift+Left and Shift+Right. Double-click the divider to reset it. The content refits, and the width is kept while that `files` view is open.
115. Lay out Markdown across the full width of the window and reflow it when the window is resized.
116. Render Markdown tables, nested and task lists, quotes, GitHub-style alerts, footnotes, front matter, highlights, emoji shortcodes, math, and common inline HTML.
117. See headings in larger type and Mermaid diagrams drawn as graphics, including flowcharts, sequence, state, class, pie, mind map, ER, git graph, and timeline diagrams. (native window; other terminals use text)
118. Read Gantt, journey, XY, quadrant, kanban, and sankey Mermaid charts as simple text charts. Unsupported kinds show their source with a note.
119. Get syntax highlighting in Markdown code blocks and in the Markdown source, and copy a code block with one click.
120. See local images inline in Markdown documents.
121. Search a Markdown preview, jump between headings with an outline, and follow links to headings, local files, and web pages.
122. Keep the Markdown preview scrolled in step with the editor, and drag the divider to resize the split.
123. Preview Markdown beside the list in `files` with the same styling, headings, and diagrams, without the editor.
124. Install Next from a macOS, Linux, or Windows installer, or with Homebrew, apt, dnf/yum, or Chocolatey.
125. Enable local English commands with `ask on` in Next's Zsh prompt (installers bundle llama.cpp). First enable downloads Unsloth Qwen3.5-0.8B Q4_K_M (~533 MB). Use `ask "show hidden files"` or `ask "rename old.txt to new.txt"`. Simple requests skip thinking, selected multi-condition phrases enable it. Review every proposal before pressing Enter or cancel with Ctrl+C. `ask off` disables assistance and retains cached weights.
125. Install the latest Next release with a single `curl ... | sh` command, or `irm ... | iex` on Windows.
126. After `ask on`, type simple English questions directly at the Next Zsh prompt. Next supplies the OS, Zsh version and working directory. The model can request one read-only lookup of local file names, directories, process names or common utilities. Use ask explicitly for ambiguous shell input.
127. While local inference runs, Next shows a temporary Thinking… message with a clickable Abort button. Ctrl+C also cancels generation.
128. The Zsh prompt shows ask:on when the local server responds, ask:idle when enabled but unavailable, and no label when disabled. Run `ask status` to check the mode. `ask on` loads Qwen into a shared local process and `ask off` stops it while retaining the downloaded model.
129. Every generated command appears under Proposed and waits for Enter at the editable Zsh prompt.
130. Type `help` at the prompt to open a searchable screen of Next's own commands and its shortcuts, grouped into sections and limited to the keys for your system. `help files` opens a section, `help split` searches, and piping `help` prints plain text.
131. See a one-line hint about `help` when Next starts. Set `NEXT_HELP_HINT=0` in `~/.nextrc` to hide it.
132. Choose **Help: Commands and Shortcuts** in the command palette to open help in a new tab. (native window)
133. Open help for the current view with F1 or the `?` button in `files`, and with `:help` in the editor. Closing help returns to where you were.
134. See the selected terminal theme behind `files`, the editor, previews, and help, with bars, highlights, and text shaded to suit it.
135. Resize the Markdown split by dragging a wider, highlighted divider or with `Space <` and `Space >` in the editor and `Shift+Left` and `Shift+Right` in the preview. Double-click the divider, or press `Space =` in the editor or `=` in the preview, to reset it.
136. Run `next --check-update` to see whether a newer release exists and `next --update` to install it. Downloads use `curl` and are checked against the release's SHA-256 checksums.
137. Get updates automatically. Installed copies check once a day in the background, install the update on macOS and for portable Linux installs, and show a one-line notice at the prompt. Installs that need a password, such as `.deb` and `.rpm`, announce the update instead. Change this with `next --auto-update on`, `notify`, or `off`.
138. In `files`, see current-folder matches immediately. Exact names, stems, prefixes and substrings here come before nested matches, followed by fuzzy names. Local search visits shallow folders first and keeps the best 300 results across up to 100,000 entries.
139. Turn on Content beside the local search bar to search inside files with at least three characters. Each matching file shows its best matching line and line number. Whole words rank above partial matches. Choose Content in the filter row for text results alone.
140. Search ignores case by default. Toggle Case to match capitalization, or Include ignored to search build folders, dependencies, Git metadata and binary content.
141. On macOS, searching from Home matches protected folders by name. Open Desktop, Documents, Downloads, Library, Pictures, Movies, Music or Trash directly to search inside them.
142. In `files`, search for words in any order within a file or folder name. For example, `team photo` finds `team-summer-photo.jpg`.
143. Expand folders inline in local and SSH `files` with Right. Press Right again to select the first child. Left collapses a folder, selects the parent of a nested item, or goes up from the top level. Search results stay flat.
144. Press Right on a file to preview it. Up and Down update the preview as you browse. Press Right again to scroll with Up and Down, or Left to close the preview.
145. The current row in Files is selected. Shift+Up and Shift+Down extend or shrink the highlight. F6 keeps a row selected as you move. Drag any highlighted name to move the group, or hold Alt or Ctrl to copy.
146. Copy selected names with F7 or full paths with F8, one per line.
147. With an empty search, press Delete to confirm deletion of selected files and empty folders. Non-empty folders prompt for Force delete before proceeding. On Mac, Delete works without Fn. Files keeps originals in hidden `.next-trash-…` folders alongside them for undo. These folders remain on disk after closing Files. Press `.` to see them.
148. In a local Next window, click `Terminal here ▾` to open a shell on the right or bottom at the highlighted folder or the folder containing the highlighted file. `F9` opens it on the right directly.
149. The Files footer highlights `⌘G cd here` (`ctrl+g cd here` outside Next on macOS) when you browse away from the starting folder. Plain `g` starts a search normally. Press Esc to close without changing the shell directory.
150. Click the Home icon before All in Files to open your local or remote home folder and reset the search and filter. It is highlighted while you are in your home folder.
151. With the Files preview pane open, moving to an image or HTML file starts loading it immediately. Other files retain the 150 ms navigation delay.
152. While dragging in Files, see up to five file and folder names beside the pointer. A final line shows how many more items are moving. In older Next windows, Files draws the list inside its own pane.
153. Undo moves, deletions and renames in local and SSH Files with Undo or F11. Each pane keeps its own history until closed. Undo a group in one step in the destination pane. If the original name is occupied, free the name and retry.
154. Move any focused split pane (terminal, `files`, SSH files, editor, or viewer) left, right, up, or down with Cmd+Ctrl+Shift+Arrow (Ctrl+Alt+Shift+Arrow on Linux and Windows) or the command palette (`Move Pane Left/Right/Up/Down`). Moving swaps with a neighbor in that direction, or re-docks the pane on that edge when no neighbor exists. (native window)
155. Add pinned shortcuts after a divider in `files`: click a pinned folder to open it, create extension filters such as `log, yaml, json`, and rename, reorder, or remove pins from the `+` menu. Pins are saved beside the Next settings, and `Ctrl+B` opens the menu.
156. Show a matching icon on each pin in `files` when the folder name or filter extension has one, such as Downloads, docs, PDF, or `.log`.
157. Highlight Files buttons on hover and while the mouse is held down, including filters, pins, the toolbar, preview controls, and pin menus.
158. Remove a pin with the `×` beside it, or choose Unpin this folder from `+` while that folder is open.
159. Preview `.html` and `.htm` files rendered with `blood-browser` in the `files` side preview pane, scrolling vertically through the rendered page. Falls back to plain source if `blood-browser` is missing or rendering fails.
160. Open `.html` and `.htm` files in a split view with the syntax-highlighted editor on the left and a fast read-only `blood-browser` preview on the right. Save (`Cmd+S` / `:w`) or click **Reload** (`r`) to refresh, click **Open** (`o`) for your system browser, **Full** (`Ctrl+K`) for full-window preview, drag the divider to resize, and click `×` to hide the preview pane (or reopen it from the editor bar).
161. Syntax-highlight code, markup, config, and JSON files with line numbers in the `files` side preview pane, matching the terminal's light or dark background and aligning wrapped lines after the gutter. Plain text and log files stay unnumbered.
162. Create a new folder directly from the `files` UI with `+ Folder` or `Ctrl+N` (local and SSH). A draft folder row appears at the top with its name highlighted so typing replaces it immediately; press `Enter` to create or `Esc` to cancel without leaving anything on disk.
163. Move or copy one or more selected files and folders from `files` with the `Move` button in the selection bar or `Ctrl+X` (local and SSH). A popup defaults to the current folder path (with a trailing `/`), supports `Ctrl+T` to toggle Move/Copy mode, suggests matching local folders as you type (`Up`/`Down`/`Enter`), creates missing destination folders automatically, checks for name clashes, and supports undo.
164. Operate the entire `files` browser without a mouse using the searchable Actions palette (`F10` or `Ctrl+L`), `Ctrl+T` for the Terminal here menu (right or bottom, including in narrow panes), `F12`/`Shift+F12` to sort columns and flip order, `Ctrl+A` to select all (empty search), keyboard-navigable Pins menu / scrollable Manage pins (`Up`/`Down`/`j`/`k`/`e`/`d`/`J`/`K`), desync-free Pin editor (`Tab`/`Ctrl+A`/`Ctrl+C`), unified confirmation dialogs with `Tab`/`Left`/`Right`/`Home`/`End` and mnemonics (`d`/`k`/`o`/`c`), and `Ctrl+C` canceling the topmost overlay before quitting.
165. Control focused `files` previews and search fields fully by keyboard: `Esc` unfocuses the preview before closing, `Left`/`Right` pan `.Table` previews horizontally, `Home`/`End`/`g`/`G` jump to ends or first/last page, `=` resets preview split width, and while searching `Left`/`Right`/`Home`/`End` move only the search caret without leaving the folder or jumping the list, with paste supported.
