# foxtrot

An interactive terminal client for foxtrotd, with scriptable sub-commands.
It manages remote browsers, tabs, cookies, containers, scripts, modules, profiles, blobs and applications through menus you drive with the arrow keys.

The client ships as **one self-contained bash script**. In this repository it is split into modules under `src/`, and `build.sh` joins them back together.

## Requirements

| Required       | Optional                                                    |
| -------------- | ----------------------------------------------------------- |
| bash 4.2+      | `less` (long output), `column` (tables)                     |
| curl 7.55+     | `xdg-open` (viewer and files)                               |
| jq 1.6+        | `wl-copy` / `xclip` / `xsel` (clipboard; OSC 52 otherwise)  |
|                | `file` (MIME types), `$EDITOR`                              |

macOS ships bash 3.2, so install a newer bash first (for example `brew install bash`).

## Install

Download the latest release and check it against its checksum:

```sh
mkdir -p ~/.local/bin && cd ~/.local/bin
curl -fsSLO https://github.com/Cxmrykk/foxtrot.sh/releases/latest/download/foxtrot.sh
curl -fsSLO https://github.com/Cxmrykk/foxtrot.sh/releases/latest/download/foxtrot.sh.sha256
sha256sum -c foxtrot.sh.sha256 && chmod +x foxtrot.sh
```

To build from source instead:

```sh
git clone https://github.com/Cxmrykk/foxtrot.sh.git && cd foxtrot.sh
./build.sh ~/.local/bin/foxtrot.sh
```

The first time you run `foxtrot.sh` interactively, it asks for your server URL and app token and offers to save them.

## Configuration

Settings are read from environment variables. If a variable is not set, the script uses the value saved inside it.

| Variable              | Default                 | Purpose                                  |
| --------------------- | ----------------------- | ---------------------------------------- |
| `FOXTROT_URL`         | *(asked on first run)*  | Server URL, e.g. `https://foxtrot.example.com` |
| `FOXTROT_APP_TOKEN`   | *(asked on first run)*  | Application token                        |
| `FOXTROT_ADMIN_TOKEN` | *(empty)*               | Admin token, only for Applications       |
| `FOXTROT_VNC_HOST`    | host of `FOXTROT_URL`   | Host used for live-viewer URLs           |
| `FOXTROT_DOWNLOADS`   | `$HOME`                 | Default folder for screenshots and files |
| `FOXTROT_TIMEOUT`     | `120`                   | Request timeout in seconds               |

The **Settings** screen can also save values into the installed script itself. Installing a new release or rebuilding replaces the script, so anything saved that way is lost; set these as environment variables if you want them to survive upgrades:

```sh
export FOXTROT_URL=https://foxtrot.example.com
export FOXTROT_APP_TOKEN=...
```

> **Never commit server URLs or tokens.** In `src/100-config.sh`, the URL must stay empty and the tokens must stay placeholders. CI checks this.

## Usage

### Interactive

```sh
foxtrot.sh
```

Arrow keys move, Enter selects, typing filters the list, Esc or Left goes back, and Ctrl+C quits.

### Commands

```text
ls                              list browsers
new [options]                   create a browser
    --screen WxH                  screen size (default 1280x800)
    --profile NAME                persistent profile (created if missing)
    --vnc                         live viewer with the application's password
    --vnc-password PW             live viewer with its own password
    --dialogs MODE                native | accept | dismiss
    --idle SECONDS                stop after this long without sessions
    --wait                        wait until it is ready
info ID                         browser details (JSON)
wait ID [SECONDS]               wait until ready (default 120)
restart ID                      restart a browser
rm ID...                        delete browsers (and their persistent profiles)
vnc ID [--open]                 print (or open) the viewer URL with login
tabs ID                         list tabs
open ID URL                     open URL in a new tab
shot ID TAB [FILE]              save a PNG screenshot of a tab
eval ID TAB CODE                run JavaScript in a tab (page world)
rpc ID JSON                     send a raw command envelope
profiles                        list profiles
health                          check the server and the tokens
help                            usage
```

Every command except `help` needs a server URL, either from `FOXTROT_URL` or saved in the script.

Example:

```sh
bid=$(foxtrot.sh new --vnc --wait)
foxtrot.sh open "$bid" example.org
foxtrot.sh tabs "$bid"
foxtrot.sh eval "$bid" 1 'return document.title'
foxtrot.sh rm "$bid"
```

## Development

```text
build.sh                 joins src/NNN-*.sh (in name order) into dist/foxtrot.sh
src/000-header.sh        shebang and banner (@VERSION@ is filled in at build time)
src/1xx-*                config, runtime setup, jq helpers, utilities, HTTP
src/2xx-*                terminal UI primitives
src/3xx-*                browsers, VNC, tabs, cookies, containers, scripts, modules
src/4xx-*                trusted input, extension JS, raw RPC
src/5xx-* .. 7xx-*       profiles, blobs, admin, settings, main menu
src/800-cli.sh           non-interactive sub-commands
src/900-main.sh          entry point
```

```sh
./build.sh                                        # writes dist/foxtrot.sh
FOXTROT_VERSION=1.2.3 ./build.sh                  # set the version stamp yourself
shellcheck --shell=bash --severity=error dist/foxtrot.sh
dist/foxtrot.sh help
```

Edit the modules, never `dist/foxtrot.sh`. When a module gets too large, follow [AGENT.md](AGENT.md).
The version comes from `FOXTROT_VERSION`, then from `git describe`, and falls back to `dev`.

## Releasing

Push a tag that starts with `v`:

```sh
git tag -a v1.2.0 -m "v1.2.0"
git push origin v1.2.0
```

The **Release** workflow builds and checks the script, then publishes `foxtrot.sh` and `foxtrot.sh.sha256` as a GitHub release with generated notes. A tag with a hyphen, such as `v1.3.0-rc.1`, is published as a pre-release.
