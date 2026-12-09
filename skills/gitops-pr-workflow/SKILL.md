---
name: gitops-pr-workflow
description: Always create a feature branch, run Flux/kustomize/YAML/pinning/Helm preflight checks, and verify diffs before opening a pull request.
---

# GitOps Pull Request Workflow

Use this workflow before making changes or opening any pull request in this repository.

## 1. Create a Branch First

Never commit directly to `main`. Before editing files:

```bash
git checkout main
git pull --ff-only
git checkout -b <type>/<short-kebab-summary>
```

Use conventional prefixes such as `feat/`, `fix/`, `chore/`, or `docs/`.

## 2. Run Preflight Validation

After making your changes, run the bundled preflight script:

```bash
./skills/gitops-pr-workflow/scripts/preflight.sh
```

To also render all HelmReleases via `helm template` (recommended whenever touching `infrastructure/controllers/`):

```bash
./skills/gitops-pr-workflow/scripts/preflight.sh --helm
```

The script verifies:
- You are not on `main` or `master` (refuses to pass on protected branches).
- Automatic Nix devShell activation (`nix develop`) when Nix is available and linters (`yamllint`, `kubeconform`, `task`) are not on `PATH` (for any other repo command, run `nix develop -c <cmd>`).
- YAML syntax/linting (`.yamllint.yaml`) and JSON validity (`renovate.json`).
- `kustomize build` across `infrastructure/controllers`, `infrastructure/configs`, and `apps`.
- `kubeconform` schema validation (when installed).
- Strict version pinning (no `:latest`, exact semver on `HelmRelease` charts) and explicit namespaces for Mend Renovate.

## 3. Inspect and Open the PR

1. Review your diff carefully: `git status -s && git diff`.
2. Commit focused changes with a clear message.
3. Push your branch (`git push -u origin HEAD`) and open a PR summarizing the changes and pasting the passing `preflight.sh` output.
