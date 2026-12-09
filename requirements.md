Copy and paste this blueprint directly into an AI coding agent (Cursor, Claude Code, Copilot, etc.) to generate the entire repository, manifests, and setup scripts.

```markdown
# Task: Scaffold a Local k3d + FluxCD + PLTG Observability Repository

Create a complete, ready-to-run GitOps repository for a local Kubernetes testing ground using **k3d** (k3s in Docker) and **FluxCD**, pre-configured with a lightweight **PLTG** observability stack (Prometheus, Loki, Tempo, Grafana, and Grafana Alloy).

## Core Constraints
- **Target environment:** Local PC only (Docker/k3d). Optimize for low RAM/CPU usage and fast teardown/rebuild.
- **Keep it lean:** Do NOT include `cert-manager`, `Longhorn`, `MetalLB`, or `SOPS`. Use HTTP locally via k3d's built-in Traefik and `*.localhost` domains, and k3s's built-in `local-path` storage.
- **GitOps dependency order:** Use Flux `Kustomization` `dependsOn` so `infrastructure/controllers` are healthy before `infrastructure/configs` and `apps` reconcile.

## Required Directory Structure
```text
.
├── Makefile
├── k3d-config.yaml
├── clusters/
│   └── local/
│       ├── flux-system/              # Placeholder (populated by flux bootstrap)
│       ├── infrastructure.yaml       # Flux Kustomizations for controllers & configs
│       └── apps.yaml                 # Flux Kustomization for apps/ (dependsOn infra)
├── infrastructure/
│   ├── controllers/
│   │   ├── kustomization.yaml
│   │   ├── repositories/
│   │   │   ├── prometheus-community.yaml
│   │   │   ├── grafana.yaml
│   │   │   └── grafana-community.yaml
│   │   └── monitoring/
│   │       ├── namespace.yaml        # namespace: monitoring
│   │       ├── kube-prometheus-stack.yaml
│   │       ├── loki.yaml
│   │       ├── tempo.yaml
│   │       └── alloy.yaml
│   └── configs/
│       ├── kustomization.yaml
│       └── grafana-ingress.yaml      # Traefik Ingress for grafana.localhost
└── apps/
    ├── kustomization.yaml
    └── sample-app/                   # Simple echo/hello-world app to verify routing
        ├── deployment.yaml
        ├── service.yaml
        └── ingress.yaml              # Traefik Ingress for app.localhost

```

## Component Specifications

### 1. `k3d-config.yaml`

* Single-node k3s cluster named `dev-cluster`.
* Map host port `8080` to loadbalancer port `80` (`8080:80@loadbalancer`).
* Create and attach a local Docker registry at `k3d-registry.localhost:5000`.
* Keep built-in Traefik and `local-path-provisioner` enabled.

### 2. HelmRepositories (`infrastructure/controllers/repositories/`)

* `prometheus-community`: `https://prometheus-community.github.io/helm-charts`
* `grafana`: `https://grafana.github.io/helm-charts`
* `grafana-community`: `https://grafana-community.github.io/helm-charts` (required for Tempo)

### 3. Observability HelmReleases (`infrastructure/controllers/monitoring/`, namespace: `monitoring`)

* **`kube-prometheus-stack`**:
* Prometheus retention: `24h`, minimal resource requests.
* Disable `alertmanager` to save RAM.
* Grafana: set admin password to `admin` (local dev), disable login form or keep simple, and configure `additionalDataSources` for:
* **Loki**: `http://loki.monitoring.svc.cluster.local:3100`
* **Tempo**: `http://tempo.monitoring.svc.cluster.local:3100` with `tracesToLogsV2` configured to link directly to the Loki datasource (matching `pod` and `namespace` tags).




* **`loki`**:
* `deploymentMode: SingleBinary`
* Filesystem storage (`useTestSchema: true` or `tsdb` on local PVC), `replication_factor: 1`, `24h` retention.
* Disable `gateway`, `chunksCache`, `resultsCache`, and `minio` to keep footprint small.


* **`tempo`** (from `grafana-community`):
* Single-binary mode, local storage, `24h` retention.
* Enable OTLP receivers (`grpc` on `4317`, `http` on `4318`).


* **`alloy`** (Grafana Alloy):
* DaemonSet collecting Kubernetes pod logs and pushing to Loki.
* Expose OTLP receiver endpoints (`4317` gRPC, `4318` HTTP) on a ClusterIP Service (`alloy.monitoring.svc.cluster.local`) and forward traces to Tempo (`tempo.monitoring.svc.cluster.local:4317`).



### 4. Routing & Sample App

* `grafana-ingress.yaml`: Route `grafana.localhost` to Grafana service (`http://grafana.localhost:8080`).
* `apps/sample-app/`: Deploy a lightweight container (e.g., `nginxdemos/hello`) exposed at `http://app.localhost:8080`, with `OTEL_EXPORTER_OTLP_ENDPOINT=http://alloy.monitoring.svc.cluster.local:4318` included as a reference env var.

### 5. `Makefile`

Include targets for:

* `make up`: Creates the k3d cluster using `k3d-config.yaml`.
* `make bootstrap`: Runs `flux bootstrap github` (parameterized with `GITHUB_USER` and `GITHUB_REPO` env vars) pointing to `./clusters/local`.
* `make reconcile`: Runs `flux reconcile kustomization flux-system --with-source`.
* `make down`: Deletes the k3d cluster and local registry cleanly.

## Output Instructions

Generate all files listed in the directory structure with valid Kubernetes and FluxCD v2 (`source.toolkit.fluxcd.io/v1`, `helm.toolkit.fluxcd.io/v2`, `kustomize.toolkit.fluxcd.io/v1`) API versions. Ensure YAML indentation and Helm values are accurate.

create any skills you think you might need. 

## Version Pinning & Mend Renovate Readiness
- **Strict Version Pinning:** Never use floating tags like `:latest` or wildcard semver ranges.
  - Pin exact chart versions in every `HelmRelease` (`spec.chart.spec.version: "x.y.z"`).
  - Pin exact container image tags in all Deployments and DaemonSets.
  - Pin the exact k3s image version in `k3d-config.yaml` (e.g., `rancher/k3s:v1.x.y-k3s1`).
- **Explicit Namespaces:** Always set `metadata.namespace` on every `HelmRepository` and `HelmRelease`, and explicitly set `spec.chart.spec.sourceRef.namespace` on every `HelmRelease` so Renovate's Flux manager can resolve chart sources without inferring from parent Kustomizations.
- **`renovate.json`:** Create a `renovate.json` file at the repository root configured to scan Flux and Kubernetes manifests:
  ```json
  {
    "$schema": "[https://docs.renovatebot.com/renovate-schema.json](https://docs.renovatebot.com/renovate-schema.json)",
    "extends": ["config:recommended"],
    "flux": {
      "managerFilePatterns": ["/(^|/)clusters/.+\\.ya?ml$/", "/(^\vert{}/)infrastructure/.+\\.ya?ml$/"]
    },
    "kubernetes": {
      "managerFilePatterns": ["/(^|/)apps/.+\\.ya?ml$/"]
    }
  }

add linting stuff too.

Create a skills/ directory at the repository root following the open SKILL.md standard (YAML frontmatter with name and description, followed by concise instructions) so skills can be discovered and installed via npx skills add <user>/<repo>.

Include a starter skill at skills/add-flux-app/SKILL.md that instructs AI agents how to add a new workload to apps/:

    Scaffold deployment.yaml, service.yaml, and ingress.yaml under apps/<app-name>/ and register it in apps/kustomization.yaml.

    Enforce pinned container image tags (no :latest).

    Expose the app via Traefik at <app-name>.localhost (port 8080).

    Inject OTEL_EXPORTER_OTLP_ENDPOINT=http://alloy.monitoring.svc.cluster.local:4318 for automatic Tempo tracing.


the first added should be a skill to make a new branch before a pr (with tool to do flux and lint testing etc)
