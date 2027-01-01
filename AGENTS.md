# AGENTS.md

## What this repo is

The global [mise](https://mise.jdx.dev) config (`mise bootstrap`) for five kinds of machine: macOS (Apple Silicon), Termux, Ubuntu (Desktop or headless), a NanoPi R6S TV server (Debian 13, aarch64) and Windows (PowerShell 7). Every machine clones it as `~/.config/mise`. Ubuntu Desktop also applies `remote/gam` to gam, the home LLM server, over SSH. It replaces the archived setup-macos.sh, setup-termux.sh, setup-ubuntu.sh, setup-nanopi and SetupWindows.ps1 repos.

## Commands

```bash
mise run ci        # the only test (CI runs it too): `lint`, then ci/check.sh (read-only repo rules, guard checks, and a dry-run of every selection in a throwaway HOME)
mise run format    # format:md (rumdl), format:toml (tombi) and format:sh (shfmt -i 2 -ci); `mise run lint` checks all three, lints TOML against the mise schema and runs shellcheck
mise run pre-commit  # = ci; install the git hook with `mkdir -p .git/hooks && mise generate git-pre-commit --write --task=pre-commit`
mb --dry-run       # preview on this machine (zsh function in dotfiles/zshrc)
mb                 # git pull --ff-only, then `cd ~ && mise bootstrap`
mb remote gam --ask-sudo-password [--dry-run]  # Ubuntu Desktop: apply remote/gam to gam over SSH

mise run renovate-validate  # check .github/renovate.json
mise run renovate-dry-run   # report what Renovate would raise, changing nothing
```

Renovate (`.github/renovate.json`) raises the action digests and the tools in `.mise.toml` once a month, and the images of `compose/denpa` (tag and digest) every day. It leaves the machines' own configs (`conf.d/`, `remote/`, `plugins/`) as they are written, `latest` and the versions chosen by hand alike, and `compose/arcane`, whose `:latest` image updates itself.

The `mise run` tasks come from `.mise.toml` (repo dev config: tasks plus pinned `rumdl`, `tombi`, `shfmt` and `shellcheck`), so run them from the repo root (`mise trust` it once in a checkout outside `~/.config/mise`).

- Never pass `-E`/`-P`, set `MISE_ENV`/`MISE_PROFILE`/`MISE_ENVIRONMENT`, or use `-C`: they *replace* the machine's env list. Run mise from `~`, never from inside `conf.d/`; the exceptions are the `mise run` tasks in this section, which run from the repo root.
- To preview another platform, use `bash ci/check.sh`; the guard intentionally rejects `mise -E <other platform>` on this host.
- `mise run autoinstall:validate` (Ubuntu module only) validates `docs/autoinstall.yaml` with Docker.

## Env selection

`miserc.local.toml` (gitignored, written once by `docs/bootstrap.sh` / `docs/bootstrap.ps1`) pins `env`. For each name, `conf.d/<name>/mise.<name>.toml` loads after `config.toml`, in order; a later module wins. Only six lists are valid:

| Machine | `env` |
|---|---|
| macOS | `["macos"]` |
| Termux | `["termux"]` |
| Ubuntu Desktop | `["linux", "ubuntu", "desktop"]` |
| Ubuntu headless | `["linux", "ubuntu"]` |
| NanoPi | `["linux", "nanopi"]` |
| Windows | `["windows"]` |

`linux` is the shared Ubuntu/NanoPi base (apt base, Docker repo, login shell) and must come first; `desktop` must come last because it adds `depends_post = ["setup:desktop", "setup:opencode"]` to Ubuntu's `bootstrap` task. `miserc.toml` (committed) only pins `auto_env = false`.

**Fail closed.** A wrong or missing selection is stopped by `guard.tera` (rendered from `[bootstrap.files]`, plus a `[dotfiles]` copy for Windows and `--only dotfiles`), by the hidden `host:check` task (`tasks/host/check`, twin `tasks/host/check.ps1`) that every `bootstrap` task and destructive task depends on, by `mb()`, and by the bootstrap scripts. The allowed lists and host tests are duplicated in `guard.tera`, `tasks/host/check`, `tasks/host/check.ps1`, `docs/bootstrap.sh`, `docs/bootstrap.ps1` and `ci/check.sh` — change them together. A new destructive task gets `#MISE depends=["host:check"]`.

## Architecture

- `config.toml` holds only what is right on all five platforms: `min_version`, the guard, `[bootstrap.repos]` (zsh plugins, nano syntax), shared `[dotfiles]` (`dotfiles/`), shell activation, and a fallback `bootstrap` task that fails. It must not contain `[tools]`, packages, hooks, services, compose, `[settings]`, `include` or `/etc` files (`ci/check.sh` enforces this). Entries in `[bootstrap.files]`/`[bootstrap.directories]` there need `os = "unix"`.
- `conf.d/<platform>/` holds everything platform-specific. Each platform module replaces the `bootstrap` task with `depends = ["host:check"]` plus an ordered `run` of `setup:*` tasks, and sets `[settings] write_targets.{tools,packages,dotfiles}` to its own file so `mise use -g` / `mise dot add` never write into `config.toml` (a new module needs this too).
- `shared/workstation-tools.toml` is the `[tools]` that macOS and Ubuntu share via `include` (it may hold only `[tools]`). A tool for every machine (e.g. ripgrep, dockerfile-pin) goes there plus the NanoPi, Windows and Termux modules.
- `shared/tasks/{gpg,claude,workstation,bitwarden,opencode}/` are bash file tasks pulled in through `[task_config] includes`. No task name may be defined in two directories that load together (`ci/check.sh` checks).
- Bitwarden (the app, the CLI, its MCP server and `setup:bitwarden`) is on Termux, Ubuntu and Windows only, not on macOS or the NanoPi; that is why `npm:@bitwarden/*` is in the Ubuntu module, not in `shared/workstation-tools.toml`. `setup:bitwarden` (`shared/tasks/bitwarden`, twin `conf.d/windows/tasks/setup/bitwarden.ps1`) imports the client certificate for bw.egpl.dev from `~/.bw.p12` into the system store and extracts `~/.config/bw-mtls/{cert,key}.pem`. The bw CLI cannot present a client certificate itself, so `bw` (a function in `dotfiles/zshrc` and `conf.d/windows/pwsh/profile.ps1`) loads `dotfiles/bw-mtls/preload.cjs` through `NODE_OPTIONS`. That is why the CLI is `npm:@bitwarden/cli`: the standalone binary ignores `NODE_OPTIONS`. The Bitwarden MCP server (`npm:@bitwarden/mcp-server`, registered by `setup:claude`) starts `bw` with a filtered environment without `NODE_OPTIONS`, so its `BW_CLI_PATH` is `dotfiles/bw-mtls/bw.cjs`, which loads the preload and then the CLI's entry point (with `BW_NOINTERACTION`, so a locked vault fails instead of hanging the call). No `BW_SESSION` is stored: its `unlock` tool asks for the master password in a dialog, or export `BW_SESSION` before starting `claude` (Termux and headless Ubuntu have no dialog).
- `mclaude` (an alias in `dotfiles/zshrc` for `CLAUDE_CONFIG_DIR=~/.mclaude claude`) is a second Claude Code profile, the work account on macOS; `setup:claude` gives it the same statusLine, skills, plugins and MCP servers. Windows has no mclaude.
- [opencode](https://opencode.ai) is the coding agent for gam's llama-server (`gam.home.arpa:8080`) on the machines with a desktop: macOS, Ubuntu Desktop and Windows. That is why `opencode` is in those three modules' `[tools]` and not in `shared/workstation-tools.toml`, which headless Ubuntu also loads. `dotfiles/opencode/opencode.json` (`~/.config/opencode/opencode.json`) defines the provider `gam` with both models; a custom provider needs `package` spelled out (opencode 2.6.5 fails with "Unsupported package" without it), and `limit.context` repeats `ctx_size` of `remote/gam/mise.toml`. gam has one slot and no prompt cache in RAM (`--parallel 1 --cache-ram 0`), so the `title` agent is disabled: its request at the start of a session would replace the cached prompt (a first answer after about 40 s instead of 5 s), and sessions are listed as "Untitled session". `update` is `disable` because mise installs opencode. The API key is not in the repo: `setup:opencode` (`shared/tasks/opencode`, twin `conf.d/windows/tasks/setup/opencode.ps1`) reads it from gam over ssh into `~/.config/opencode/gam-api-key`, which the config reads through `{file:...}`, and only warns when gam cannot be reached.
- [RustXNG](https://github.com/RustXNG/RustXNG), a self-hosted metasearch server, is opencode's web search, so it is in the same three modules' `[tools]`. Its release asset is a bare `rustxng-v<version>-<target>` file that mise would install as `rustxng-v<version>`; `bin = "rustxng"` names it (`rustxng.exe` on Windows). `opencode.json` registers `rustxng mcp` under `mcp.servers` (stdio: opencode starts it, so there is no service to run) and sets `websearch` to `false`: the providers of opencode's own `websearch` tool are all hosted services, and until one is chosen the tool asks which to use and fails after a minute without an answer. RustXNG keeps its default `standard` profile; in 1.0.2, `full` adds engines whose terms forbid automated access.
- [browse](https://github.com/anomalyco/browse) lets opencode use the user's own Chrome (tabs, logins) through an extension, so it is in the same three modules' `[tools]`, as `npm:@opencode/browse`: its GitHub releases hold no binaries. `opencode.json` registers `browse mcp` under `mcp.servers` (stdio; the first call starts the relay on `127.0.0.1:19988`, which the extension connects to). Never run browse's own installer (`curl ... | bash`) or `browse install`: from mise's npm layout it copies the binary to `~/.local/bin/browse`, which checks every hour and updates itself, and rewrites the entry in `opencode.json`, a symlink into this repo, with that absolute path. Installed by mise, browse reports "not installed in a way that updates" in `browse status` and stays at mise's version; after an upgrade, `browse restart` moves a running relay to it. The extension is added and paired by hand, once per browser: add it from the [Chrome Web Store](https://chromewebstore.google.com/detail/mfnicocicmmlkpjnaffgihfjhdgjkdjg), run `browse pair` and enter the code in the extension's options. On Ubuntu, `/usr/bin/browse` is xdg-utils' link to `xdg-open`; mise's `browse` comes before it on `PATH`.
- Renovate's CLI (`npm:renovate`: `renovate` and `renovate-config-validator`) is on Ubuntu Desktop only, in the desktop module's `[tools]`, so a repo needs neither the tool nor tasks for it in its own `mise.toml`: in a checkout, `renovate-config-validator --strict` checks `.github/renovate.json` and `renovate --platform=local --report-type=logging` reports what Renovate would raise, changing nothing. `trust_policy_excludes` is needed: `@yarnpkg/libzip@3.2.2` was published without the provenance of 3.2.0 ([yarnpkg/berry#7182](https://github.com/yarnpkg/berry/issues/7182)), and mise's npm installer refuses that as a trust downgrade. mise does not build Renovate's `re2`, so both commands warn "RE2 not usable" and fall back to `RegExp`; `RENOVATE_X_IGNORE_RE2=true` silences it.
- Package managers stay in their module: `brew:`/`brew-cask:`/`mas:` in macos, `apt:` in linux/ubuntu/desktop/nanopi (and `remote/gam`), `flatpak:` in desktop, `pkg:` in termux, `winget:` in windows (checked by CI).
- `plugins/pkg/` adds the `pkg:` package manager for Termux (mise's `apt` is skipped on `android`). `bootstrap.sh` links it with `mise plugins link`.
- `compose/` holds the NanoPi's Compose projects. `compose/arcane` is [Arcane](https://getarcane.app), brought up by `[bootstrap.compose.arcane]` with `pull = "missing"` (its `:latest` image updates itself from Arcane's UI); `compose/arcane/.env` (gitignored, written once by a `pre-packages` hook) holds `ARCANE_ENCRYPTION_KEY`, and `mb --dry-run` fails at compose until a real run has written it. `compose/denpa` (denpa, its tuner agent and genkan's proxy on ports 80 and 443, which also serves the host's Grafana, Prometheus and Arcane at `grafana.npi01.home.arpa`, `prometheus.npi01.home.arpa` and `arcane.npi01.home.arpa`; the NanoPi's `[bootstrap.linux.firewall]` closes their own ports to all but genkan, which is why Arcane uses host networking) is **not** deployed by mise: Arcane's Git sync (project name `denpa`, path `compose/denpa/compose.yaml`) pulls `main` and redeploys it, with `AGENT_PAIR_TOKEN` in the sync's Environment Variables. Its host side (AppArmor profile, `/mnt/hdd1/denpa/`, `daemon.json`, the px4_drv blacklist) stays in the NanoPi module. Its data is outside the repo: `/mnt/hdd1/denpa/`, the volume `denpa_denpa-data` and Caddy's internal CA in `denpa_caddy-data`. Its images are pinned by digest and bumped by Renovate every day; every service has `com.getarcaneapp.arcane.updater: "false"`.
- `.mise.toml`, `tombi.toml` and `.rumdl.toml` are dev config for this repo only. Never name it `mise.toml`: in `~/.config/mise` that is global config and would load on every machine (`ci/check.sh` checks), while `.mise.toml` loads only when mise runs inside the checkout. Commit TOML and Markdown formatted (`mise run format`); tombi groups tables by parent and moves their leading comments with them, and rumdl (`.rumdl.toml`) leaves line length alone (MD013 is off: a paragraph stays on one line).
- `remote/gam/` is the mise project of gam (llama.cpp serving DeepSeek V4.1 Flash on `gam.home.arpa:8080`; `remote/gam/README.md`), moved here from the local my-ai repo. gam is not one of mb's machines and has no `~/.config/mise` (its `mise bootstrap` would load it and mb's guard and Ubuntu module): `mb remote gam` on Ubuntu Desktop (`[bootstrap.remote]` in `conf.d/desktop/mise.desktop.toml`) uploads the folder and runs `mise bootstrap` in it there, with its own `min_version`, `[settings]` and hooks. `ci/check.sh` allows its `apt:` entries, and `mise run lint` covers its TOML, scripts and README. `conf.d/desktop/tasks/gam/` holds the `gam:*` tasks (status, logs, api-key, test), which reach it over ssh. A change to a file it renders (unit, `models.ini`) restarts llama-server on the next apply, which reloads the model.
- `docs/` is served at <https://egpl.dev/mb/>: `bootstrap.sh`, `bootstrap.ps1`, `autoinstall.yaml`.

Prefer declarative `[bootstrap.*]`/`[dotfiles]`; use tasks or hooks only for the rest, and make them idempotent (they run on every `mise bootstrap`).

## Gotchas

- **Module-relative paths.** In `conf.d/<m>/`, relative `source` paths, `{{ config_root }}`, `$MISE_CONFIG_ROOT` and the task cwd are the module folder (in `config.toml`, `{{ config_root }}` is `$HOME`). Use absolute paths in tasks; a compose `project_dir` must be absolute.
- **Never call `mise` from module tasks/hooks** (their cwd is inside `conf.d/<m>/`, which reorders modules), except with a one-module `-E` like the Termux `pre-tools` hook, which installs `pkg:` packages before `[tools]` (cargo/go/pipx tools there build on pkg's toolchains).
- **Hooks accumulate** across files and cannot be removed by a later module; put them only in the module that needs them. Whole entries (files, dotfiles, services, compose) are replaced, not merged.
- `[bootstrap.files]` templates that call `exec()` need `os = "linux"`, or `plan` fails on macOS.
- Task shebangs are `#!/usr/bin/env bash` (Termux relies on `use_file_shell_for_executable_tasks`). Scripts outside mise are run as `bash <script>`. Never start a comment line with `# MISE` in a task file (parsed as a header).
- Windows tasks are non-executable `.ps1` files (`setup/pwsh.ps1` → `setup:pwsh`); keep them `chmod -x`, or Linux/macOS list them as tasks. Nothing in CI runs the PowerShell code.
- Termux: prebuilt glibc binaries don't run, so tools come from `pkg:` or are built locally (`cargo:`, `go:`, `pipx:`). Termux tasks must not depend on `/usr/bin/env` outside mise.
- `mise bootstrap unapply <module>` deletes what the module declares; only `mb unapply desktop` is supported.
- `config.toml` requires mise `min_version` 2026.10.7; CI (`.github/workflows/check.yml`) installs the latest mise through mise-action, at least 7 days old.
- Fix forward, don't `git revert` old commits: rename detection can carry a per-platform revert into a shared file. Use `git log -- <path>` / `git blame -C` for history (not `--follow`).

## Test Termux in Docker

```bash
docker run -d --name termux termux/termux-docker:latest sleep infinity
docker exec termux mkdir -p /data/data/com.termux/files/home/.config
docker cp . termux:/data/data/com.termux/files/home/.config/mise
docker exec termux chown -R 1000:1000 /data/data/com.termux/files/home/.config
docker exec -it termux /entrypoint.sh bash -lc '
  pkg upgrade -y && pkg install -y mise git rust &&
  cd ~/.config/mise && rm -f miserc.local.toml &&
  { git remote get-url origin || git remote add origin https://github.com/eggplants/mb.git; } &&
  cd ~ && mise trust -a && bash ~/.config/mise/docs/bootstrap.sh --dry-run'
docker rm -f termux
```

Run commands through `/entrypoint.sh` (pkg refuses root). `getprop` and `termux-setup-storage` fail in the container.
