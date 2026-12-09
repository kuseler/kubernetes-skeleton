#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
cd "${REPO_ROOT}"

RUN_HELM=false
for arg in "$@"; do
  case "${arg}" in
    --helm)
      RUN_HELM=true
      ;;
    -h|--help)
      echo "Usage: $0 [--helm]"
      echo "  --helm  Also render all HelmReleases via 'helm template'"
      exit 0
      ;;
    *)
      echo "Unknown argument: ${arg}" >&2
      exit 1
      ;;
  esac
done

TMP_DIR="$(mktemp -d)"
cleanup() {
  rm -rf "${TMP_DIR}"
}
trap cleanup EXIT

log_step() {
  printf '\n==> %s\n' "$1"
}

log_step "1. YAML lint"
if command -v yamllint >/dev/null 2>&1; then
  yamllint -c .yamllint.yaml .
  echo "yamllint passed."
else
  echo "yamllint not installed; skipping yamllint."
fi

log_step "2. JSON validation (renovate.json)"
if command -v jq >/dev/null 2>&1; then
  jq empty renovate.json
  echo "renovate.json is valid JSON."
else
  python3 -c 'import json; json.load(open("renovate.json"))'
  echo "renovate.json is valid JSON (python3)."
fi

log_step "3. Kustomize builds"
KUSTOMIZE_DIRS=(
  "infrastructure/controllers"
  "infrastructure/configs"
  "apps"
)
for dir in "${KUSTOMIZE_DIRS[@]}"; do
  safe_name="${dir//\//_}"
  kustomize build "${dir}" > "${TMP_DIR}/${safe_name}.yaml"
  echo "kustomize build ${dir} passed."
done

log_step "4. Schema validation (kubeconform)"
if command -v kubeconform >/dev/null 2>&1; then
  KUBECONFORM_ARGS=(
    -strict
    -ignore-missing-schemas
    -schema-location default
    -schema-location "https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json"
  )
  for dir in "${KUSTOMIZE_DIRS[@]}"; do
    safe_name="${dir//\//_}"
    kubeconform "${KUBECONFORM_ARGS[@]}" "${TMP_DIR}/${safe_name}.yaml"
  done
  kubeconform "${KUBECONFORM_ARGS[@]}" clusters/local/infrastructure.yaml clusters/local/apps.yaml
  echo "kubeconform passed."
else
  echo "kubeconform not installed; skipping schema validation."
fi

log_step "5. Version pinning & Renovate readiness checks"
python3 - <<'PY'
import pathlib
import re
import sys

errors = []
root = pathlib.Path(".")

# 1) Check container images have pinned non-latest tags
image_dirs = ["apps", "infrastructure", "clusters"]
image_files = []
for d in image_dirs:
    p = root / d
    if p.exists():
        image_files.extend(sorted(p.rglob("*.yaml")))
        image_files.extend(sorted(p.rglob("*.yml")))
k3d_cfg = root / "k3d-config.yaml"
if k3d_cfg.exists():
    image_files.append(k3d_cfg)

for f in image_files:
    if "flux-system" in f.parts:
        continue
    for lineno, line in enumerate(f.read_text().splitlines(), 1):
        stripped = line.strip()
        if stripped.startswith("#"):
            continue
        m = re.match(r"^(?:-\s*)?image:\s*['\"]?([^'\"\s#]+)['\"]?", stripped)
        if m:
            img = m.group(1)
            if ":" not in img:
                errors.append(f"{f}:{lineno}: untagged image '{img}' (must pin exact tag)")
            elif img.endswith(":latest"):
                errors.append(f"{f}:{lineno}: floating tag ':latest' in '{img}'")

# 2) Check HelmRepositories & HelmReleases for explicit namespaces and exact versions
exact_semver = re.compile(r"^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$")

def split_docs(text):
    docs = []
    cur = []
    for line in text.splitlines():
        if line.strip() == "---":
            if cur:
                docs.append("\n".join(cur))
                cur = []
        else:
            cur.append(line)
    if cur:
        docs.append("\n".join(cur))
    return [d for d in docs if d.strip()]

def parse_simple_field(doc, path_parts):
    lines = doc.splitlines()
    idx = 0
    for depth, key in enumerate(path_parts):
        indent = depth * 2
        prefix = (" " * indent) + key + ":"
        found = False
        while idx < len(lines):
            line = lines[idx]
            stripped = line.strip()
            if not stripped or stripped.startswith("#"):
                idx += 1
                continue
            cur_indent = len(line) - len(line.lstrip(" "))
            if cur_indent < indent and found is False and depth > 0:
                return None
            if line.startswith(prefix) and cur_indent == indent:
                val = line[len(prefix):].split("#", 1)[0].strip().strip("'\"")
                if depth == len(path_parts) - 1:
                    return val
                found = True
                idx += 1
                break
            idx += 1
        if not found:
            return None
    return None

for f in sorted((root / "infrastructure").rglob("*.yaml")):
    for doc in split_docs(f.read_text()):
        kind = parse_simple_field(doc, ["kind"])
        if kind == "HelmRepository":
            ns = parse_simple_field(doc, ["metadata", "namespace"])
            if not ns:
                errors.append(f"{f}: HelmRepository missing explicit metadata.namespace")
        elif kind == "HelmRelease":
            ns = parse_simple_field(doc, ["metadata", "namespace"])
            if not ns:
                errors.append(f"{f}: HelmRelease missing explicit metadata.namespace")
            src_ns = parse_simple_field(doc, ["spec", "chart", "spec", "sourceRef", "namespace"])
            if not src_ns:
                errors.append(f"{f}: HelmRelease missing explicit spec.chart.spec.sourceRef.namespace")
            ver = parse_simple_field(doc, ["spec", "chart", "spec", "version"])
            if not ver:
                errors.append(f"{f}: HelmRelease missing spec.chart.spec.version")
            elif not exact_semver.match(ver):
                errors.append(f"{f}: HelmRelease version '{ver}' is not an exact pinned version")

if errors:
    for e in errors:
        print(f"ERROR: {e}", file=sys.stderr)
    sys.exit(1)

print("All version pinning and Renovate checks passed.")
PY

if [[ "${RUN_HELM}" == "true" ]]; then
  log_step "6. Helm template validation"
  HELM_CFG="${TMP_DIR}/helm-repos.yaml"
  HELM_CACHE="${TMP_DIR}/helm-cache"
  mkdir -p "${HELM_CACHE}"

  python3 - "${TMP_DIR}" "${HELM_CFG}" "${HELM_CACHE}" <<'PY'
import pathlib
import re
import subprocess
import sys

tmp_dir = pathlib.Path(sys.argv[1])
helm_cfg = sys.argv[2]
helm_cache = sys.argv[3]
root = pathlib.Path(".")

def parse_field(lines, path_parts):
    idx = 0
    for depth, key in enumerate(path_parts):
        indent = depth * 2
        prefix = (" " * indent) + key + ":"
        found = False
        while idx < len(lines):
            line = lines[idx]
            stripped = line.strip()
            if not stripped or stripped.startswith("#"):
                idx += 1
                continue
            cur_indent = len(line) - len(line.lstrip(" "))
            if cur_indent < indent and depth > 0:
                return None
            if line.startswith(prefix) and cur_indent == indent:
                val = line[len(prefix):].split("#", 1)[0].strip().strip("'\"")
                if depth == len(path_parts) - 1:
                    return val
                found = True
                idx += 1
                break
            idx += 1
        if not found:
            return None
    return None

def extract_values(lines):
    in_spec = False
    collecting = False
    out = []
    for line in lines:
        stripped = line.strip()
        cur_indent = len(line) - len(line.lstrip(" "))
        if not in_spec:
            if line == "spec:":
                in_spec = True
            continue
        if not collecting:
            if line == "  values:":
                collecting = True
            elif cur_indent == 0 and stripped and not stripped.startswith("#"):
                break
            continue
        if stripped and not stripped.startswith("#") and cur_indent <= 2:
            break
        if len(line) >= 4:
            out.append(line[4:])
        else:
            out.append("")
    return "\n".join(out) + "\n"

repos = {}
for f in sorted((root / "infrastructure/controllers/repositories").glob("*.yaml")):
    lines = f.read_text().splitlines()
    if parse_field(lines, ["kind"]) == "HelmRepository":
        name = parse_field(lines, ["metadata", "name"])
        url = parse_field(lines, ["spec", "url"])
        if name and url:
            repos[name] = url

base_cmd = ["helm", "--repository-config", helm_cfg, "--repository-cache", helm_cache]
for name, url in repos.items():
    subprocess.run(base_cmd + ["repo", "add", name, url], check=True)
subprocess.run(base_cmd + ["repo", "update"], check=True)

for f in sorted((root / "infrastructure/controllers/monitoring").glob("*.yaml")):
    lines = f.read_text().splitlines()
    if parse_field(lines, ["kind"]) != "HelmRelease":
        continue
    name = parse_field(lines, ["metadata", "name"])
    ns = parse_field(lines, ["metadata", "namespace"])
    chart = parse_field(lines, ["spec", "chart", "spec", "chart"])
    version = parse_field(lines, ["spec", "chart", "spec", "version"])
    repo = parse_field(lines, ["spec", "chart", "spec", "sourceRef", "name"])
    values_file = tmp_dir / f"{name}-values.yaml"
    values_file.write_text(extract_values(lines))

    print(f"Rendering {name} ({repo}/{chart}@{version}) in namespace {ns}...")
    subprocess.run(
        base_cmd + [
            "template", name, f"{repo}/{chart}",
            "--version", version,
            "--namespace", ns,
            "--values", str(values_file),
        ],
        stdout=subprocess.DEVNULL,
        check=True,
    )
    print(f"Helm template {name} passed.")
PY
fi

printf '\nAll validation checks passed.\n'
