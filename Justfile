set shell := ["bash", "-c"]

ansible_cmd := "ansible-playbook -i " + quote(invocation_directory() + "/src/hosts.ini")

# Instala git hooks
install-hooks:
	@echo "Installing git pre-commit hook..."
	@cp -f scripts/pre-commit.sh .git/hooks/pre-commit
	@chmod +x .git/hooks/pre-commit
	@echo "Hook installed successfully."

############################################################################
# LINT
############################################################################
# Roda o ansible-lint no repositório inteiro
lint:
	@scripts/lint.sh

############################################################################
# RELEASE (needs git, gh, curl and docker)
############################################################################
# Update CHANGELOG.md, commit, tag vX.Y.Z and push. Usage: just release 1.2.3
release VERSION:
	#!/usr/bin/env bash
	set -euo pipefail
	v="{{VERSION}}"; tag="v${v#v}"
	[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]] \
	  || { echo "error: '{{VERSION}}' is not SemVer (X.Y.Z or X.Y.Z-rc.N)"; exit 1; }
	[[ -z "$(git status --porcelain)" ]] || { echo "error: working tree is not clean"; exit 1; }

	branch="$(gh repo view --json defaultBranchRef -q .defaultBranchRef.name)"
	git checkout "$branch"
	git pull --ff-only origin "$branch"
	git fetch --quiet --force --tags origin
	! git rev-parse -q --verify "refs/tags/$tag" >/dev/null || { echo "error: $tag already exists"; exit 1; }

	tmp="$(mktemp -d)"
	trap 'rm -rf "$tmp"' EXIT
	if [[ -f cliff.toml ]]; then
	  cp cliff.toml "$tmp/cliff.toml"
	else
	  curl -fsSL -o "$tmp/cliff.toml" \
	    https://raw.githubusercontent.com/frankjuniorr/github-pipelines/v1/actions/release-notes/cliff.toml
	fi
	docker run --rm --user "$(id -u):$(id -g)" -v "$PWD:/app" -v "$tmp/cliff.toml:/cliff.toml:ro" \
	  orhunp/git-cliff:2.14.2@sha256:1e696a381a1b0366bb6ccbb6bd4e50e73473fda88eab3a757b95e0d0d66c9531 \
	  --config /cliff.toml --tag "$tag" --output /app/CHANGELOG.md

	git add CHANGELOG.md
	git commit -m "🔖 chore(release): $tag"
	git tag -a "$tag" -m "$tag"
	git push --atomic origin "$branch" "$tag"
	echo "==> pushed $tag, the release workflow takes it from here: gh run list --branch $tag"

############################################################################
# UTILS
############################################################################
# Liga/Desliga o plugin de saída estética (beautiful_output) para visualização ou debug
plugin state:
	@if [ "{{state}}" == "on" ]; then \
		sed -i '/^# *stdout_callback = beautiful_output/s/^# *//' src/ansible.cfg; \
		echo "Plugin 'beautiful_output' ATIVADO."; \
	elif [ "{{state}}" == "off" ]; then \
		sed -i '/^stdout_callback = beautiful_output/s/^/# /' src/ansible.cfg; \
		echo "Plugin 'beautiful_output' DESATIVADO."; \
	else \
		echo "Use: just plugin on ou just plugin off"; \
	fi
