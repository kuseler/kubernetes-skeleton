---
name: add-flux-helm-release
description: Add a new infrastructure HelmRepository and HelmRelease under infrastructure/controllers/ with strict version pinning and explicit namespaces for Mend Renovate.
---

# Add an Infrastructure HelmRelease

Follow these steps when adding a new controller or infrastructure chart under `infrastructure/controllers/`.

## 1. Add `HelmRepository` (if needed)

Create `infrastructure/controllers/repositories/<repo-name>.yaml`:
- `apiVersion: source.toolkit.fluxcd.io/v1`, `kind: HelmRepository`
- Set explicit `metadata.namespace: flux-system`
- Register it in `infrastructure/controllers/kustomization.yaml`

## 2. Create `HelmRelease`

Create `infrastructure/controllers/<group>/<release-name>.yaml`:
- `apiVersion: helm.toolkit.fluxcd.io/v2`, `kind: HelmRelease`
- Set explicit `metadata.namespace` (e.g., `monitoring` or a dedicated namespace).
- Set explicit `spec.chart.spec.sourceRef.namespace: flux-system` so Mend Renovate can resolve the repository without inferring from parent Kustomizations.
- Pin an exact semver `spec.chart.spec.version: "x.y.z"` (no ranges or wildcards).
- Keep `spec.values` lean for local k3d (minimal CPU/memory requests, disable unnecessary HA replicas or caches).
- Register the manifest (and any new `Namespace`) in `infrastructure/controllers/kustomization.yaml`.

## 3. Validate

Run `task lint-helm` (or `nix develop -c task lint-helm` / `./scripts/validate.sh --helm`) to confirm `kustomize build`, pinning checks, and `helm template` rendering all pass.
