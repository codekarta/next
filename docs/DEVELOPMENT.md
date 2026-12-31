# Development notes

Build, configuration, implementation, and release details for Next. For everyday use, see the [README](../README.md).

## Project layout

- `start` launches Next from the checkout.
- `shell/` holds the Zsh setup. `start` uses this folder as `ZDOTDIR`.
- `config/next.toml` holds the window settings.
- `files/`, `view/`, and `patch/` are the Blood packages for the file browser, the viewers and editor, and the window patches. `main.blood` lists the command names.
- `scripts/` builds the tools and downloads dependencies.
- `tests/` holds the shell tests, and `tests/assistant/` holds the Ask benchmark.
- `docs/` holds these notes, the feature lists, the shortcuts, and the screenshots.
- `packaging/` builds and publishes releases.

## Build and test

On a fresh checkout, install Blood 0.0.26 and its 0.0.25 toolchain, then run `./scripts/build-tools` once. This builds the [CLI catalog](https://blood.so/tools/cli/) from the pinned Blood release into `.blood/bin`. Restart the shell to pick up newly built tools. `./start` also fetches the PDFium library used to draw PDF pages.

Run these from the project directory after building:

```sh
blood check
blood test
zsh tests/smoke.zsh
zsh tests/startup_test.zsh
zsh tests/background_test.zsh
zsh tests/update_test.zsh
```

`sh packaging/test.sh` runs all of these, including the tests in `patch/`, `files/`, and `view/`.

## Shell

Startup reuses a cached Zsh completion dump in `.blood/zcompdump`.

Use `alias grep` to inspect a mapping. Both `grep` and `bgrep` run Blood's search tool. Use `command grep` for the system version. Blood tools have their own flags and output formats. System PATH supplies ls and tree.

Filename suggestions that match your capitalization come first, followed by names in any other case, each group in alphabetical order. After `open`, `edit`, `cat`, or `cats`, files come before folders, and folders stay available so nested paths can be reached. Normal Zsh completion handles other cases. While you browse history, Down keeps moving through history.

Click positioning requires SGR mouse reporting and cursor position replies. Wrapped text assumes single-column characters. External terminals support Ctrl-G then click for the current prompt, `pwd` output, and the latest plain listing.

Plain `ls` puts folders first and fills columns from top to bottom, sizing each column to its own names. Very long names are shortened in the middle when that fits more columns, and clicking one still opens the real file. The native window uses the bundled JetBrains Mono Nerd Font so the Git icon can draw.

### Command dividers

The same switch as Cmd+L is in the command palette as **Toggle Command Dividers** and in Settings. Your choice is saved as `command_dividers` in `next.toml`, and a `[keys]` entry for `toggle_command_dividers` changes the shortcut. Dividers are drawn by the window, so they never appear in copied text.

## Startup files

Each new shell loads files in this order:

1. Your Zsh files: `~/.zshenv`, `~/.zprofile`, `~/.zshrc`, and `~/.zlogin`, or the same files in your `ZDOTDIR`.
2. The built-in setup from this project.
3. `~/.nextrc`, for settings that apply only here.

Your aliases, environment variables, PATH, functions, and completions carry over. The built-in setup keeps its clickable prompt, inline suggestions, mouse handling, Emacs keymap, history file, Blood tool aliases, and the `ls`, `pwd`, `open`, `edit`, `cats`, `files`, and `ssh` commands. `~/.nextrc` runs last, so it can replace any of those aliases or commands. The prompt and the shell's own key bindings stay in place.

If you have no `~/.zshrc`, your bash files are read instead. They run in a separate bash process, and the exported variables, PATH changes, and aliases they set are copied over. Bash functions are not copied. This uses the first of `~/.bash_profile`, `~/.bash_login`, and `~/.profile`, plus `~/.bashrc`.

```sh
# ~/.nextrc
alias ll='ls -la'
alias grep='command grep'     # use the system grep
export FILES_ICONS=emoji

# NEXT_LOAD_SHELL_RC=0        # skip your Zsh and bash files
# NEXT_LOAD_BASH_RC=auto      # auto, 1 to always import, or 0 to never import
# NEXT_LOAD_BACKGROUND=0      # load your Zsh and bash files before showing the prompt
```

Put each `NEXT_LOAD_*` setting on its own line, because it is read before the rest of the file runs. Setting the same variable in the environment before `./start` overrides the file. `./start --norc` skips all personal startup files, including `~/.nextrc`, and combines with `--window`.

### Background loading

The prompt appears immediately while your Zsh and bash files run in a separate background shell. PATH, variables, aliases, functions, and completions from those files are applied when it finishes. `~/.nextrc` always runs in the shell itself before the prompt.

The results are saved in `~/.cache/next-shell` (or under `$XDG_CACHE_HOME`), readable only by your user. Later launches start with the saved results and apply any changes once the background shell finishes. On the first launch, and after you edit one of those startup files, a command you enter early waits for loading to finish. Ctrl-C cancels that command.

Hooks such as `precmd` and `chpwd`, key bindings, traps, shell options, `zstyle` settings, and anything the files print are not carried over. Put those in `~/.nextrc`, or set `NEXT_LOAD_BACKGROUND=0` to run every file in the shell itself before the prompt appears. Use that setting too if `~/.nextrc` depends on your other startup files during the first launch.

## Editor

`open` and `edit` use the same in-terminal Blood viewer.

- **Commands.** The `:` command line supports ranges and commands such as `:%s/old/new/g`, `:g/old/d`, `:sort`, and `:set norelativenumber`.
- **Mouse.** A selection enters Visual mode. If you started it in Insert mode, typing replaces it.
- **Clipboard.** Copies and yanks go to the system clipboard, and deletes stay in Vim registers. On Linux this needs `wl-copy`, `xclip`, or `xsel`. Over SSH, copies use OSC 52 and pasting uses the editor's own copy unless you use your terminal's paste.
- **Find and replace.** Regex replacements accept `$1`, `${name}`, `$0`, `\n`, and `\t`. Lookaround and backreferences in patterns are unsupported.

The editor handles one file at a time. Split windows, tabs, folding, custom mappings, and Vimscript are not included.

## Viewers and files browser

- **Office documents.** The pages come from [office2pdf](https://github.com/developer0hye/office2pdf), a standalone converter that `scripts/fetch-office2pdf` downloads into `view/vendor/office2pdf`. If it is missing or cannot convert a file, the viewer shows the text.
- **Images.** Images are decoded with Blood and fitted to the terminal while keeping their aspect ratio. In the native window, `open` and `cats` draw Kitty graphics at the terminal's pixel size. Other terminals use a colored half-block preview. Animated images show their first frame.
- **PDF.** If a page cannot be drawn, the viewer falls back to Blood text extraction, including common Unicode fonts.
- **Files browser.** A query such as `*.blood` is a glob, and `feat.*md` is a regular expression. Unknown binary files stay closed. Executables ask for confirmation, then open in the viewer. When `files` is narrower than 90 columns, a click opens the full viewer. Set `FILES_ICONS` to `nerd`, `emoji`, or `off` to choose the icon set.

## SSH files mode

Folder sync uses temporary helpers for bash and zsh that last only for the session. Other shells get a normal login, and files mode starts in the remote home folder. If the shell has not moved, the view reopens where you left it. `g` needs an idle prompt.

Remote files download to a private temporary folder and open in the usual viewer. If an upload fails, `files` keeps your copy and shows where it is.

The connection is shared through OpenSSH's ControlMaster, so there is no second login. `command ssh` skips this layer, and `TERMINAL_SSH_HELPERS=0 ssh host` logs in without the remote helpers. Commands such as `ssh host uptime` and hosts with a configured `RemoteCommand` are unchanged, except that interactive ones like `ssh -t host tmux a` still show the destination in the tab heading. The server needs SFTP enabled. Nested `ssh`, `sudo -i`, and tmux are not followed.

## Releases

On an Apple Silicon Mac, `./scripts/release` does the whole release with one command. It asks once for confirmation, pushes `main`, merges it into `release` through a pull request, builds the macOS installer locally with `packaging/local-mac.sh`, and waits for GitHub Actions to publish. Commit your changes first. The version gets a patch bump and the notes come from the commit messages, unless you pass your own, as in `./scripts/release minor "Add split panes"`. Add `--yes` to skip the confirmation. If a release stops partway, run the same command again to resume it.

To publish a release by hand, open a pull request into the `release` branch and start its title with `major:`, `minor:`, or `patch:` followed by a description, such as `minor: add split panes`. The merge button stays disabled until the title has that form. After the merge, GitHub Actions bumps the highest existing `vX.Y.Z` tag, builds the installers, and then tags the merged commit and publishes a GitHub Release with the description and the installers. Nothing is published if a build fails. The first release starts from the version in `package.blood`, so `minor:` on `0.1.0` produces `v0.2.0`.

Set this up once on GitHub:

1. Push this code, including `.github/`, to `main`.
2. Create the `release` branch from `main`.
3. Open **Settings**, then **Rulesets**, choose **New ruleset** and **Import a ruleset**, select [`.github/release-ruleset.json`](../.github/release-ruleset.json), and click **Create**.

The ruleset requires a pull request and a passing `release-type` check for every change to `release`. Run `sh .github/release_test.sh` to test the version logic.

### Installers

Each release includes:

- `next-terminal-<version>-macos-arm64.dmg` for Apple Silicon Macs on macOS 15 or later.
- `next-terminal_<version>_amd64.deb`, `next-terminal-<version>-1.x86_64.rpm`, and `next-terminal-<version>-linux-x86_64.tar.gz` for x86-64 Linux, and `next-terminal_<version>_arm64.deb`, `next-terminal-<version>-1.aarch64.rpm`, and `next-terminal-<version>-linux-aarch64.tar.gz` for ARM64 Linux (glibc 2.38 or later, such as Ubuntu 24.04, Debian 13, Fedora, and RHEL 10).
- `next-terminal-<version>-windows-x64-setup.exe` and `next-terminal.<version>.nupkg` for Windows. The installer puts the Debian package into the default WSL 2 distribution and adds a Start menu shortcut.
- `SHA256SUMS` with checksums for every file.

The macOS, Linux, and Windows jobs start together. The Windows installer carries the Linux build, so the Windows job prepares WSL while Linux builds, then installs and uninstalls the result with `packaging/windows/test-installer.ps1`. The test suite in `packaging/test.sh` runs once, in the macOS job.

The pinned Blood tools and llama-server take most of the build time. `packaging/build.sh` builds them side by side and keeps them in `.blood/prebuilt`, which CI caches. The **Cache tools** workflow fills that cache on `main` when the build scripts change. GitHub drops caches unused for seven days, so run that workflow by hand before a release after a long break.

If a release is stuck waiting for a macOS runner, run `sh packaging/local-mac.sh` on an Apple Silicon Mac after signing in with `gh auth login`. It builds and tests the latest commit on `release` in a clean copy under `~/.cache/next-release`, uploads the `.dmg` to a temporary draft release, stops the waiting run, and starts the release again. That run reuses the Linux installers when they are already built, publishes as usual, and deletes the draft.

The scripts are in `packaging/`. Run the **Build installers** workflow by hand to try a build without releasing. To build locally, run `sh packaging/setup-build.sh`, `sh packaging/build.sh 0.0.0`, and `sh packaging/package.sh 0.0.0`. Installed copies provide the `next` command, which runs in the current terminal; the app and desktop entries call `next --window`. On macOS and for portable Linux installs, `packaging/link-next` links the command into `~/.local/bin` and adds that folder to PATH in the user's shell startup file when needed. The Mac app does this once on its first launch. Installed copies keep settings in `~/.config/next-terminal/next.toml` and caches in `~/.cache/next-terminal`. The installers are not code signed.

### Install command and custom domain

`packaging/install.sh` installs the latest release and checks its SHA-256 checksum. On macOS it copies `Next.app` to `/Applications`. On Linux it installs the `.deb` or `.rpm` through the system package manager, or unpacks into `~/.local` with `--portable`. `--version X.Y.Z` picks a release. `packaging/install.ps1` does the same on Windows.

Both scripts are attached to every release. To serve them from your own domain through GitHub Pages:

1. In **Settings**, **Pages**, set the source to GitHub Actions and enter your domain under **Custom domain**.
2. At your DNS provider, add a `CNAME` record pointing a subdomain such as `get.example.com` to `codekarta.github.io`. For a root domain, use [GitHub's A records](https://docs.github.com/en/pages/configuring-a-custom-domain-for-your-github-pages-site/managing-a-custom-domain-for-your-github-pages-site). Then enable **Enforce HTTPS**.
3. Under **Settings**, **Environments**, **github-pages**, allow the `release` branch to deploy.
4. Under **Settings**, **Secrets and variables**, **Actions**, add the variable `PACKAGE_REPO_URL` with the full address, such as `https://get.example.com`.

The next release publishes `install.sh`, `install.ps1`, and the apt and dnf repositories at that address. Update the addresses in the README to match.

### Updates

Installed copies include `packaging/update.sh` as `update`, which `next --check-update`, `next --update`, and `next --auto-update` call. `shell/update.zsh` starts it in the background at most once a day, or an hour after a failed check, and prints a notice at the prompt. A source checkout has no updater.

The updater reads the newest version from `SHA256SUMS` of the latest GitHub release, accepts only newer versions, downloads with `curl`, and verifies the checksum. On macOS it also clears the quarantine flag and verifies the bundle's signature. It stages the new copy beside the old one and swaps the whole folder, restoring the old one if that fails. Running sessions keep going until Next restarts. `.deb` and `.rpm` installs need root, so they update only through `next --update`. The Homebrew cask declares `auto_updates true`.

The choice made with `--auto-update` is saved in `~/.config/next-terminal/auto-update`. State and the log of the last background check are in `~/.cache/next-terminal/update/`. `NEXT_LATEST_BASE` and `NEXT_DOWNLOAD_BASE` point the updater at another `https://` or `file://` location for testing.

### Package managers

Packages are named `next-terminal`. Each channel below is skipped with a warning until its secret is added under **Settings**, **Secrets and variables**, **Actions**.

- **Homebrew.** Create a public repository `codekarta/homebrew-tap` with an initial commit. Add `HOMEBREW_TAP_TOKEN`, a fine-grained token with write access to that repository's contents. Releases then update `Casks/next-terminal.rb`. Set the `HOMEBREW_TAP` variable to use another repository.
- **apt and dnf/yum.** In **Settings**, **Pages**, set the source to GitHub Actions. Under **Settings**, **Environments**, **github-pages**, allow the `release` branch to deploy. Create a signing key without a passphrase and store its private key as `PACKAGE_GPG_PRIVATE_KEY`:

  ```sh
  gpg --quick-generate-key "Next packages <manishbansal.dev@gmail.com>" rsa4096 sign never
  gpg --armor --export-secret-keys manishbansal.dev@gmail.com
  ```

  The repositories are served from the GitHub Pages address, `https://codekarta.github.io/next` unless you set a custom domain, and hold the three newest releases.
- **Chocolatey.** Create an account on [community.chocolatey.org](https://community.chocolatey.org) and add its API key as `CHOCOLATEY_API_KEY`. Chocolatey reviews new packages before listing them.

## Third-party licenses

Third-party components keep their own licenses:

- [Blood](https://github.com/anomalyco/blood), which `scripts/build-tools` downloads and patches to build the native window, is [MIT licensed](../patch/LICENSE-blood). That license covers the Blood source quoted in `patch/`.
- The bundled JetBrains Mono Nerd Font is under the [SIL Open Font License 1.1](../fonts/OFL.txt).
- [PDFium](https://github.com/bblanchon/pdfium-binaries) and [office2pdf](https://github.com/developer0hye/office2pdf) are downloaded at build time and keep the licenses shipped with them.
- [wgpu-native](https://github.com/gfx-rs/wgpu-native), bundled with Linux builds, is under the MIT or Apache 2.0 license.

## Local Ask benchmark

Run `ask on` in Next first. From the checkout root run these commands in order.
The live run needs the cached Qwen model and an available local server.
Use a new results directory for each run.

```zsh
run=$(mktemp -d)
zsh -f tests/assistant/assistant_benchmark.zsh > "$run/answers.tsv"
zsh -f tests/assistant/assistant_score.zsh "$run/answers.tsv" > "$run/graded.tsv"
zsh -f tests/assistant/assistant_output_test.zsh "$run/graded.tsv"
```

The default suite contains 200 English requests. Supply a smaller file of
`category|request|reference` lines as the first benchmark argument for a subset.
The harness calls the real Ask pipeline in a temporary directory. It captures
the candidate before prompt cleanup or insertion. The model can make the same
local read-only inspections as in Next, including process names. Keep logs local
because they can include inspection data. The harness never evaluates answers.

The scorer exits nonzero on any mismatch. Run the output checks even when
the scorer fails. PASS means an exact reference or a reviewed alternative
from `tests/assistant/assistant_equivalents.tsv`. MISMATCH needs review, since other valid
solutions can exist. INVALID flags multiline or malformed replies. NO_COMMAND
means the pipeline produced no proposal or explicit refusal. The last ten
cases require clarification. Output tests replay only fixed allowlisted
commands on disposable files and compare actual results with known values.
No generated changes, network operations or model-provided scripts are run.
