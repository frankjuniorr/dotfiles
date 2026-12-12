<img alt="Icon" src="https://dotfiles.github.io/images/dotfiles-logo.png?raw=true" align="middle" height="114" width="400">

![](https://img.shields.io/badge/-Linux-000000.svg?style=for-the-badge&logo=Linux&logoColor=white)
![](https://img.shields.io/badge/-ubuntu_24.04-2C001E.svg?style=for-the-badge&logo=ubuntu&logoColor=white)
![](https://img.shields.io/badge/-gnome-3584e4.svg?style=for-the-badge&logo=gnome&logoColor=white)
![](https://img.shields.io/badge/-arch_linux-1793D1.svg?style=for-the-badge&logo=archlinux&logoColor=white)
![](https://img.shields.io/badge/-hyprland-15649b.svg?style=for-the-badge&logo=hyprland&logoColor=white)

# Dotfiles

##### Inspired from `dotfiles` of [TechDufus](https://github.com/techdufus/dotfiles)

My dotfiles, for personal use.

This repository supports **Omarchy**, **Arch Linux** and **Ubuntu**, and is driven by Ansible roles (`src/roles/`) that install applications and symlink their config files.
- For **Omarchy** (Arch + Hyprland), use `--mode omarchy`. Omarchy owns most of `~/.config`, so the roles compose with it instead of overwriting it (see `CLAUDE.md`, "Omarchy Config Collision Policy").
- For **Arch Linux**, use the default mode (the OS is auto-detected).
- For **Ubuntu**, it was intended to be used with the standard Ubuntu LTS (using **GNOME**).

# Install

```shell
cd ~
git clone https://github.com/frankjuniorr/dotfiles
cd dotfiles

# install the dotfiles
cd ~/dotfiles/bin
./dotfiles                    # Arch / Ubuntu (OS is auto-detected)
./dotfiles --mode omarchy     # Omarchy
```

Another alternative to use this binary file is installing only 1 ansible role, example:
```bash
cd ~/dotfiles/bin
./dotfiles "dropbox"
./dotfiles --mode omarchy "mise"
```
This code install only the dropbox role, for example. Without an argument, `bin/dotfiles` prompts for the role (or `all`).

`bin/dotfiles` always asks for the `sudo` ("BECOME") password up front, and installs its own dependencies (`gum`, Ansible) on first run.

# Usage
The bin/dotfiles binary installs several applications and creates symbolic links to their respective configuration files.
It also installs my aliases and functions, organized as follows:
- A file for aliases, called `alias.sh`
- A file for functions, called `functions.sh`
- A directory named `commands` in the codebase, which maps to a `~/.bin` folder in the OS. This is used for larger scripts

## Tools are installed with mise
Like Omarchy, this repo uses [`mise`](https://mise.jdx.dev) as the installer for CLI dev tools (bat, fd, fzf, neovim, tmux, navi, atuin, sesh, yazi, kubectl, helm, k9s, terraform, go, ...) on Omarchy, Arch and Ubuntu.
- The `mise` role runs right after `git`; roles declare their tools through the shared `src/roles/common/tasks/mise_tool.yml` (`mise use --global <tool>@latest`).
- The system package manager (pacman/apt) is only used for what mise can't provide: GUI apps, system services, libraries, and things needed before mise exists (`jq`, `yq`, `zsh`, `docker`, `tmuxinator`, ...).
- On Omarchy, tools it already ships (bat, fd, zoxide, eza, starship, fzf, neovim) are skipped.
- `mise` only activates in interactive shells; Ansible tasks that call a mise-installed tool must put `~/.local/share/mise/shims` on `PATH` (or use `mise exec --`).

## Cheatsheets and the Omarchy menu
`navi` cheatsheets live in `src/roles/navi/files/cheats/` (including one for `mise`). On Omarchy, the `omarchy` role adds **Dotfiles**, **Mise** and **Snippets** entries to the Omarchy menu (`~/.config/omarchy/extensions/omarchy-menu.jsonc`).

# Docker image
A CLI-only environment (`--tags cli`) is built from the `Dockerfile` and published to `ghcr.io/frankjuniorr/dotfiles-env` by GitHub Actions: pushes and PRs only run the lint (actionlint and hadolint), while pushing a `v*` tag runs the full pipeline and publishes the GitHub Release. The image is built and published by the shared [docker-publish workflow](https://github.com/frankjuniorr/github-pipelines/blob/v1/docs/docker-publish.md): it is smoke tested and scanned (report only) before being pushed with SBOM and provenance, then signed with cosign (keyless) and attested. Stable versions also move `latest`. Separately, every PR and push to `main` runs a security scan (gitleaks over the full history, Trivy over the repository files).

To release, run `just release X.Y.Z` (or `X.Y.Z-rc.N` for a pre-release) on a clean working tree. It updates `CHANGELOG.md`, commits, tags `vX.Y.Z` on the default branch and pushes. The release notes come from the shared [release workflow](https://github.com/frankjuniorr/github-pipelines/blob/v1/docs/release.md) (git-cliff, plus an AI summary when the `OPENROUTER_API_KEY` secret is set), and the SBOM is attached to the release.

## Verifying the image
The signing identity is the shared workflow, which any repository can call, so always check the calling repository too. Use cosign v3 or newer.
```bash
cosign verify ghcr.io/frankjuniorr/dotfiles-env:X.Y.Z \
  --certificate-identity-regexp '^https://github\.com/frankjuniorr/github-pipelines/\.github/workflows/docker-publish\.yml@' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-github-workflow-repository frankjuniorr/dotfiles

gh attestation verify oci://ghcr.io/frankjuniorr/dotfiles-env:X.Y.Z --repo frankjuniorr/dotfiles \
  --signer-workflow frankjuniorr/github-pipelines/.github/workflows/docker-publish.yml
```
Releases up to `v1.3.0` were signed by this repository's own workflow and have no attestation. Their signature is on the `linux/amd64` manifest, not on the tag, so verify by that digest (for `1.3.0`):
```bash
cosign verify ghcr.io/frankjuniorr/dotfiles-env@sha256:f2f71c68906c78fcdaf8fafd574c027939d0def7f62b0c5072ac95a9a9813dba \
  --certificate-identity-regexp '^https://github\.com/frankjuniorr/dotfiles/\.github/workflows/docker-build\.yml@refs/tags/v' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

## Local build
```bash
just docker-build    # build locally
just docker-smoke    # build + run scripts/smoke-test.sh
just docker-up       # run the container
```
