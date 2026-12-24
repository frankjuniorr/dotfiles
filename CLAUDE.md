# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What This Repo Is

Personal dotfiles manager for Omarchy (Arch + Hyprland), Arch Linux and Ubuntu 24.04 LTS + GNOME. Uses Ansible roles to install applications and symlink config files. Each role handles distribution-specific logic and may integrate with 1Password for secrets.

## Running Dotfiles

```bash
# Install one role, or all default roles (prompts via gum if no arg is given)
bin/dotfiles

# Install a single role
bin/dotfiles "neovim"

# Or via environment variable
ROLE=tmux bin/dotfiles

# Force the mode instead of auto-detecting from /etc/os-release
bin/dotfiles --mode omarchy "mise"    # or --mode ubuntu

# Tag groups: cli (cli_roles), gui (gui_roles), configs (only symlinks/templates, no installs)
bin/dotfiles configs
```

The `bin/dotfiles` script installs `gum` if missing, detects the OS (Omarchy implies `--mode omarchy`, which sets `omarchy_mode: true`), updates the Galaxy requirements and runs the Ansible playbook in `src/`. The distro bootstrap (system update, Python, Ansible) only runs when the role is `all`. It always prompts for a "BECOME password" up front (own `read -rs`, not Ansible's `--ask-become-pass`) and feeds it to `ansible-playbook` via a temp vars file — a deliberate workaround for a real ansible-core 2.21.x bug ("Duplicate become password prompt encountered") that `--ask-become-pass` hits whenever the `become` task comes from a dynamically included role, which is every task here since `main.yml` selects roles via `include_role`. See `bin/dotfiles` around the `BECOME password` prompt for details.

## Ansible Playbook Commands

Prefer `bin/dotfiles` (it handles the become password). To call Ansible directly, run from the `src/` directory:

```bash
# Run a specific role directly
ansible-playbook -i hosts.ini main.yml --tags "neovim"

# Run all default roles
ansible-playbook -i hosts.ini main.yml

# Install Ansible Galaxy requirements first (if new collection needed)
ansible-galaxy install -r requirements/common.yml
```

## Justfile Recipes

```bash
just install-hooks    # install the git pre-commit hook
just lint             # ansible-lint over the whole repo
just plugin on|off    # toggle the beautiful_output callback
just release X.Y.Z    # changelog, commit, tag and push (needs a clean tree; only when asked)
```

## Architecture

### Entry Point
`bin/dotfiles` → `src/main.yml` (Ansible playbook) → individual roles in `src/roles/`

### Role Structure
Most roles follow this pattern (subdirectories only where needed):
```
src/roles/<name>/
├── tasks/
│   ├── main.yaml          # Includes distro-specific task file, then common tasks
│   ├── Archlinux.yaml     # Tasks for Arch Linux / Omarchy
│   └── Ubuntu.yaml        # Tasks for Ubuntu
├── files/                 # Static config files to symlink
├── templates/             # Jinja2 templates
└── handlers/              # Service reload handlers
```

The dispatcher in `tasks/main.yaml` includes `{{ ansible_facts.distribution }}.yaml` only if that file exists. Some roles have only one distro file or none (e.g. `dotfiles`, `just`, `omarchy`, `split-keyboard`). `src/roles/common/` is not a role: it holds shared task files (`mise_tool.yml`, `omarchy_pkg.yml`).

### Key Variables (`src/group_vars/all/vars.yaml`)
Plain (non-secret) vars: `primary_installation_path`, `scripts_installation_path`, `github_email` (already public in every commit), the role lists `default_roles`, `cli_roles`, `gui_roles`, `go.packages`, `fonts_list`, tool versions and Voxtype settings. The repo has no Ansible-Vault file.

### Pre-tasks (`src/pre_tasks/`)
One pre-task always runs before roles:
1. `whoami.yaml` — captures current user into `host_user` fact

### Secrets (1Password CLI)
Secrets are read live from 1Password; nothing secret is stored in the repo and Ansible-Vault is not used (do not reintroduce an auto-loaded vault file: a missing vault password would fail the whole playbook regardless of `--tags`).

The `git` and `dotfiles` roles run `op vault list` first (`register: op_status`) and gate on `op_status.rc == 0`, so on a machine where 1Password isn't authenticated (e.g. the Omarchy test VM, by design) the reads and templates are skipped instead of failing. The values are read right before the template task and passed through that task's `vars:` block into `git-credentials-personal.j2` and `private-env.sh.j2` (the `vault_*` variable names are historical). If a 1Password item is renamed, update the `op` calls in `src/roles/git/tasks/main.yaml` and `src/roles/dotfiles/tasks/main.yaml`. `bin/dotfiles` prints a reminder after a `git`/`dotfiles`/`all` run if `op` is missing or unauthenticated. 1Password is also used at the OS level (SSH agent, commit signing configured in `src/roles/git/files/config.personal`).

### Symlinks Pattern
Roles symlink config files from `roles/<name>/files/` to the appropriate `~/.config/<tool>/` location. Outside Omarchy, the `neovim` role replaces the whole `~/.config/nvim/` with a symlink to its `files/` on each run; on Omarchy it only symlinks the personal plugin files into `omarchy-nvim`.

### Omarchy Config Collision Policy
Omarchy owns `~/.config` by copying (`cp -R`/`cp -f` via `omarchy-refresh-config`, `omarchy-reinstall-configs`, and update migrations), not by symlinking. A **directory** symlink at a path Omarchy also populates gets silently written through — Omarchy's copy lands inside this git repo. Rules, in priority order:

1. **Never symlink a directory at a path Omarchy also populates** (check `/usr/share/omarchy/config/` on an Omarchy machine; read-only). Symlink individual files instead — see the `btop` role for the pattern (Omarchy writes `~/.config/btop/themes/current.theme` next to our `btop.conf` symlink).
2. **Prefer composing over overwriting** where the tool supports an include mechanism, so Omarchy's own file is left untouched: `git` (`config.personal` + `[include] path`), `starship` (`STARSHIP_CONFIG` env var instead of fighting `~/.config/starship.toml`).
3. **Cede ownership** where Omarchy's default is fine and not worth maintaining a fork of (e.g. `lazygit` in omarchy_mode).
4. Where overwriting is unavoidable, symlink at the file level and rely on the `configs` playbook tag (`bin/dotfiles --mode omarchy configs`) — installed as the `omarchy` role's `post-update` hook — to reapply the symlink after any `omarchy-update`/`omarchy-migrate` run.

Background and rationale belong in the project documentation (see "Documentation" below).

### Package Installation Priority
When a role needs to install a tool, look for it in this order and stop at the first source that has it:

- **Arch / Omarchy:**
  1. **mise** — check the registry first (`mise registry | grep <tool>`); install through `roles/common/tasks/mise_tool.yml`.
  2. **Omarchy package manager** (`omarchy-pkg-add`, via `roles/common/tasks/omarchy_pkg.yml`) — covers official repos and AUR on Omarchy.
  3. **pacman** (plain Arch, non-Omarchy path) — last resort.
- **Ubuntu:**
  1. **mise** — same as above.
  2. **apt**.
  3. **GitHub releases** of the tool — only when apt doesn't have it.

Example: `nmap` is not in the mise registry, so it comes from the Omarchy package manager / pacman on Arch and from apt on Ubuntu (`system-base` role).

### Default Role Install Order
Defined by `default_roles` in `vars.yaml`: system base and `mise` (must precede every role that installs through it) → 1Password and git → CLI tools → fonts/terminal/shell → peripherals → DevOps and Kubernetes → GUI apps → `gnome` → `dotfiles` → `omarchy`.

### Git Hook
`scripts/pre-commit.sh` (install with `just install-hooks`; re-run it after editing the script, since the hook is a copy) makes scripts executable, turns the `beautiful_output` plugin on, runs ansible-lint and re-stages the staged files (whole files, so partial staging is lost). A lint failure blocks the commit, as does a missing `ansible-lint` (installed by the `system-base` role).

Always lint through `just lint` / `scripts/lint.sh`, not plain `ansible-lint`: the script sets `ANSIBLE_PLAYBOOK_DIR` so the `roles/common` includes resolve. It lints the whole working tree, unstaged and untracked files included. Config is in `.ansible-lint`; violations older than the hook are baselined per file and rule in `.ansible-lint-ignore`. Fix new violations instead of adding entries there, and delete an entry once its file is clean.

### Custom Ansible Callback
`src/callback_plugins/beautiful_output.py` — custom plugin for styled playbook output. Enabled in the committed `src/ansible.cfg` (the pre-commit hook turns it back on). Disable it while debugging:
```bash
just plugin off   # raw Ansible output
just plugin on    # styled output
```

## Adding a New Role

1. Create `src/roles/<name>/tasks/main.yaml`, plus `Archlinux.yaml` / `Ubuntu.yaml` as needed
2. Add config files to `src/roles/<name>/files/`
3. Add the role name to `default_roles` in `src/group_vars/all/vars.yaml` in the correct order, and to `cli_roles` or `gui_roles`
4. Tag symlink/template tasks with `configs`
5. Test with: `bin/dotfiles "<name>"`

## Documentation

Project documentation lives in the Wiki.js wiki at <https://wiki.frank.lab.io>, under `projetos/dotfiles/` (login required, LAN/VPN only). Pages are Markdown, in Portuguese, with emojis in section headings. Consult it for history and rationale, and update the affected pages when a change adds or alters a feature, structure or convention. Do not sync documentation to the Obsidian vault. Never write secrets, tokens or passwords into a page. If the wiki is unreachable, say so and report the text to add.
