---
name: debug-observability-stack
description: Troubleshoot FluxCD reconciliation, Traefik *.localhost routing, and the PLTG observability stack (Prometheus, Loki, Tempo, Grafana, Alloy) in the local k3d cluster.
---

# Debug Local k3d + Flux + PLTG Stack

## 1. Check Flux Reconciliation & `dependsOn` Chain

```bash
flux get kustomizations -A
flux get helmreleases -A
flux get sources all -A
```

If `infra-configs` or `apps` is waiting, inspect `infra-controllers` first:

```bash
kubectl describe kustomization infra-controllers -n flux-system
kubectl get pods -n monitoring
```

## 2. Check Alloy Log Shipping to Loki

Verify the Alloy DaemonSet is running and shipping logs without errors:

```bash
kubectl logs -n monitoring -l app.kubernetes.io/name=alloy --tail=50
```

Query Loki from inside the cluster to confirm labels (`namespace`, `pod`, `container`, `app`) are arriving:

```bash
kubectl run -it --rm curl-test --image=curlimages/curl:8.11.1 --restart=Never -- \
  curl -sG "http://loki.monitoring.svc.cluster.local:3100/loki/api/v1/labels"
```

## 3. Verify OTLP Trace Ingestion (Alloy -> Tempo)

Send a test OTLP/HTTP trace payload to Alloy's ClusterIP Service (`4318`):

```bash
kubectl run -it --rm otel-test --image=curlimages/curl:8.11.1 --restart=Never -- \
  curl -i -X POST http://alloy.monitoring.svc.cluster.local:4318/v1/traces \
  -H "Content-Type: application/json" -d '{}'
```

An HTTP `200` confirms Alloy's `otelcol.receiver.otlp` is accepting traces and forwarding them to `tempo.monitoring.svc.cluster.local:4317`.

## 4. Check Grafana & Traefik Routing

- Grafana UI: `http://grafana.localhost:8080` (anonymous Admin enabled; or `admin` / `admin`).
- Sample App: `http://app.localhost:8080`.
- If `*.localhost:8080` fails, check Traefik and Ingresses:
  ```bash
  kubectl get ingress -A
  kubectl get pods -n kube-system -l app.kubernetes.io/name=traefik
  ```
