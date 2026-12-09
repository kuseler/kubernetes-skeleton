---
name: add-flux-app
description: Scaffold a new workload under apps/<app-name>/ with pinned image tags, Traefik *.localhost routing, and OpenTelemetry tracing via Grafana Alloy.
---

# Add a Flux Workload to `apps/`

Follow these steps when adding a new application to this GitOps repository. Follow `gitops-pr-workflow` to work on a new branch before opening a PR.

## 1. Scaffold Manifests

Create `apps/<app-name>/` with three files:

- **`apps/<app-name>/deployment.yaml`**:
  - `apiVersion: apps/v1`, `kind: Deployment` in `metadata.namespace: default`.
  - **Pin an exact container image tag** (never `:latest` or untagged images).
  - Inject OpenTelemetry environment variables pointing to Grafana Alloy:
    ```yaml
    env:
      - name: OTEL_EXPORTER_OTLP_ENDPOINT
        value: http://alloy.monitoring.svc.cluster.local:4318
      - name: OTEL_SERVICE_NAME
        value: <app-name>
    ```
  - Set lean local `resources` requests/limits and HTTP/TCP probes.

- **`apps/<app-name>/service.yaml`**:
  - `apiVersion: v1`, `kind: Service` (`type: ClusterIP`) in `metadata.namespace: default` targeting the Deployment's pod labels.

- **`apps/<app-name>/ingress.yaml`**:
  - `apiVersion: networking.k8s.io/v1`, `kind: Ingress` in `metadata.namespace: default`.
  - Set `spec.ingressClassName: traefik`.
  - Expose at host `<app-name>.localhost` (accessible locally at `http://<app-name>.localhost:8080`).

## 2. Register in `apps/kustomization.yaml`

Add the three new manifest paths under `resources:` in `apps/kustomization.yaml`:

```yaml
  - <app-name>/deployment.yaml
  - <app-name>/service.yaml
  - <app-name>/ingress.yaml
```

## 3. Validate

Run `task lint` (or `nix develop -c task lint` / `./scripts/validate.sh`) and verify `kustomize build apps` and the version-pinning checks pass with zero errors.
