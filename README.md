# Local k3d + FluxCD + PLTG Observability Repository

A lightweight, GitOps-driven local Kubernetes testing ground built with **k3d** (k3s in Docker) and **FluxCD v2**, pre-configured with the **PLTG** observability stack: **P**rometheus, **L**oki, **T**empo, **G**rafana, and **Grafana Alloy**.

## Architecture

- **Cluster**: Single-node k3s (`rancher/k3s:v1.36.7-k3s1`) via `k3d-config.yaml`, exposing Traefik on `localhost:8080` (HTTP) and `localhost:8443` (HTTPS, built-in self-signed cert) for `*.localhost`, plus a local registry at `k3d-registry.localhost:5000`.
- **GitOps dependency order** (`clusters/local/`):
  1. `infra-controllers` (`infrastructure/controllers/`) — HelmRepositories, `monitoring` namespace + observability HelmReleases (`kube-prometheus-stack`, `loki`, `tempo`, `alloy`), and `authelia` namespace + `authelia` SSO HelmRelease.
  2. `infra-configs` (`infrastructure/configs/`, `dependsOn: [infra-controllers]`) — Grafana Ingress (`grafana.localhost`), Authelia Ingress (`auth.dev.localhost`), and reusable Traefik ForwardAuth middleware (`default/authelia`).
  3. `apps` (`apps/`, `dependsOn: [infra-controllers, infra-configs]`) — Workloads such as `sample-app` (`https://app.dev.localhost:8443`, protected by Authelia).
- **Observability**:
  - **Prometheus**: 24h retention, Alertmanager disabled to save RAM.
  - **Loki**: `SingleBinary` mode with filesystem storage and 24h retention.
  - **Tempo**: Single-binary mode with local storage, 24h retention, and OTLP gRPC (`4317`) / HTTP (`4318`) receivers.
  - **Grafana Alloy**: DaemonSet collecting Kubernetes pod logs for Loki and exposing OTLP (`4317`/`4318`) on `alloy.monitoring.svc.cluster.local` to forward traces to Tempo.
  - **Grafana**: Pre-provisioned Prometheus, Loki, and Tempo datasources with `tracesToLogsV2` correlation.

## Prerequisites

- [Docker](https://docs.docker.com/get-docker/)
- **Option A (Recommended on Nix):** [Nix](https://nixos.org/) with flakes enabled — run `nix develop` (or `direnv allow` with `.envrc`) to load `k3d`, `task`, `flux`, `kubectl`, `kustomize`, `helm`, `yamllint`, `kubeconform`, and `jq` without installing them globally. For non-interactive shells or AI coding agents, prefix commands with `nix develop -c` (e.g. `nix develop -c task lint`).
- **Option B (Manual):** Install [Task](https://taskfile.dev/) (`go-task`), [k3d](https://k3d.io/), [flux](https://fluxcd.io/flux/installation/), [kubectl](https://kubernetes.io/docs/tasks/tools/), [kustomize](https://kubectl.docs.kubernetes.io/installation/kustomize/), and [helm](https://helm.sh/docs/intro/install/) directly.

## Quickstart

```bash
# 1. Create the local k3d cluster and registry
task up

# 2. Bootstrap FluxCD against your GitHub repository
task bootstrap GITHUB_USER=<your-user> GITHUB_REPO=<your-repo>

# 3. Trigger an immediate reconciliation (optional)
task reconcile

# 4. Tear down cluster and registry
task down
```

### Local Endpoints

- **Authelia SSO**: [https://auth.dev.localhost:8443](https://auth.dev.localhost:8443) (local dev user: `dev` / `password`; accept Traefik's self-signed TLS warning once)
- **Sample App (Authelia-protected)**: [https://app.dev.localhost:8443](https://app.dev.localhost:8443)
- **Grafana**: [http://grafana.localhost:8080](http://grafana.localhost:8080) (anonymous Admin enabled, or `admin` / `admin`)

*(Authelia-protected routes use `*.dev.localhost` so Authelia and browsers can share a valid cookie domain while remaining 100% offline under `*.localhost`.)*

To protect new apps in the `default` namespace with Authelia, use a `*.dev.localhost` host and add these annotations to their `Ingress`:

```yaml
annotations:
  traefik.ingress.kubernetes.io/router.entrypoints: websecure
  traefik.ingress.kubernetes.io/router.tls: "true"
  traefik.ingress.kubernetes.io/router.middlewares: default-authelia@kubernetescrd
```

## Linting & Renovate

Run local manifest, version-pinning, and Kustomize checks:

```bash
task lint
```

Run full validation including `helm template` rendering of all HelmReleases:

```bash
task lint-helm
```

[renovate.json](renovate.json) is configured for Mend Renovate's `flux`, `kubernetes`, and custom `k3d-config.yaml` managers with strict version pinning and explicit namespaces.

## Agent Skills

Reusable AI agent skills following the open `SKILL.md` standard live under `skills/`:

- `skills/gitops-pr-workflow` — Branching and preflight validation before opening a PR
- `skills/add-flux-app` — Scaffolding a new workload under `apps/`
- `skills/add-flux-helm-release` — Adding a pinned HelmRelease under `infrastructure/controllers/`
- `skills/debug-observability-stack` — Troubleshooting Flux, Traefik, and PLTG

Install skills into your agent with:

```bash
npx skills add <your-user>/<your-repo>
```
