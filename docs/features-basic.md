# Basic terminal features

1. Run the shell in the current terminal with `./start`.
2. Build 24 Blood CLI tools locally from a pinned release with `./scripts/build-tools`.
3. Run installed Blood tools by short names such as `grep`, `awk`, and `jq`.
4. Run tools by their original names such as `bgrep`, `bawk2`, and `bjq`.
5. Bypass a Blood alias with `command`, as in `command grep`.
6. Use system commands such as `tree` through the inherited PATH.
7. Run Zsh commands with pipes, redirection, and command substitution.
8. Keep up to 5,000 history entries across sessions, skipping consecutive duplicates.
9. Enter a directory by typing its path without `cd`.
10. Display a colored prompt with the current directory abbreviated under `~`.
11. Show the current folder name in the tab heading, using `~` for the home folder. While an interactive `ssh` session is open, show its destination, such as `me@host`.
12. Show an orange Git branch icon and current branch for Git repositories.
13. Show the short commit ID when a Git repository has a detached HEAD.
14. Preview the best filename or folder match as you type, preferring names that match your capitalization and falling back to any other case.
15. Press Tab to complete the suggested path with its original capitalization and shell quoting.
16. Append a slash to completed folder names for nested navigation.
17. Use Zsh completion when no inline suggestion is available, trying the same case first and then any case.
18. Suggest only folders after `cd`, and prefer files after `open`, `edit`, `cat`, or `cats`.
19. Distinguish folders and executable files by color in completion results and plain listings.
20. Scroll through terminal output with the mouse wheel or trackpad.
21. Preserve system `ls` output when piping or redirecting a listing.
22. Print files with `cat`.
23. Start quickly by reusing a cached Zsh completion dump.
24. Copy and paste with the host terminal's usual selection shortcuts when running `./start` without `--window`.
25. Load your Zsh startup files (`~/.zshenv`, `~/.zprofile`, `~/.zshrc`, and `~/.zlogin`) while keeping the built-in prompt, navigation, and commands.
26. Import environment variables, PATH changes, and aliases from `~/.bash_profile` and `~/.bashrc` when there is no `~/.zshrc`.
27. Keep settings that apply only to this terminal in `~/.nextrc`, which loads last and can override built-in aliases.
28. Turn off startup file loading with `NEXT_LOAD_SHELL_RC` and `NEXT_LOAD_BASH_RC`, or skip every personal startup file with `./start --norc`.
29. Press Down or Ctrl+N to open a list of matching files and folders, ordered with same-case matches first, and choose one to insert.
30. Get the prompt right away while personal startup files load in the background, reusing the previous launch's results. Set `NEXT_LOAD_BACKGROUND=0` to load them before the prompt instead.
29. Type `next` in any terminal to switch to Next in place, and `exit` to return. Open the Next app or run `next --window` for a separate window.
31. Complete home directory paths starting with `~` or `~/` while keeping the tilde in the command.
