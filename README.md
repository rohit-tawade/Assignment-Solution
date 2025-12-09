# Goodnotes DevOps Assignment

## Task

Build a CI pipeline that, for each pull request to the default(main) branch:

- Creates a multi-node Kubernetes cluster with KinD (at least 2 worker nodes).  
- Installs an Ingress controller.  
- Deploys two `http-echo` services: one returning `foo`, one returning `bar`.  
- Routes `foo.localhost` -> `foo` service and `bar.localhost` -> `bar` service via Ingress.  
- Verifies the deployments and ingress are healthy.  
- Runs HTTP load tests against both hosts and collects metrics (latency, RPS, error rate).  
- Posts the load-test report as an automated comment on the GitHub pull request using GitHub Actions.

***

## Prerequisites (local)

To run this project locally:

- Docker (for KinD) installed and running.  
- `kubectl` CLI installed and configured.  
- `kind` CLI installed.  
- Linux shell (WSL2 / Ubuntu / macOS terminal).  
- Internet access to download the `ingress-nginx` manifest and `hey` binary.

> Note: On WSL2, the scripts use the KinD control-plane IP and nodePort instead of `127.0.0.1` due to networking differences. In CI, host port mappings allow using `127.0.0.1`.

You can override the auto-detected ingress endpoint via `KIND_INGRESS_HOST` and `KIND_INGRESS_PORT` if your setup differs.

***

## Repository structure

- `kind/cluster-config.yaml`: KinD multi-node cluster definition (1 control-plane, 2 workers, port mappings).  
- `k8s/namespace.yaml`: `http-echo` namespace.  
- `k8s/deploy-foo.yaml`: `hashicorp/http-echo` deployment and service returning `foo`.  
- `k8s/deploy-bar.yaml`: same, returning `bar`.  
- `k8s/ingress.yaml`: ingress routing `foo.localhost` and `bar.localhost` through `ingress-nginx`.  
- `scripts/deploy.sh`: applies manifests, waits for readiness, validates ingress.  
- `scripts/loadtest.sh`: installs `hey`, runs load tests, creates `loadtest-report.md`.  
- `.github/workflows/ci.yaml`: GitHub Actions workflow to create the cluster, install ingress, deploy, load test, and comment on PRs.

***

## Local setup and run

### 1. Create a KinD multi-node cluster

```bash
kind create cluster --name ci-cluster --config kind/cluster-config.yaml
kubectl cluster-info
kubectl get nodes -o wide
```

This creates one control-plane node plus two worker nodes and maps ports 80 and 443 from the host into the cluster.

### 2. Install ingress-nginx

```bash
kubectl apply -f https://kind.sigs.k8s.io/examples/ingress/deploy-ingress-nginx.yaml

kubectl wait --namespace ingress-nginx \
  --for=condition=ready pod \
  --selector=app.kubernetes.io/component=controller \
  --timeout=180s
```

This installs the official `ingress-nginx` controller configuration recommended for KinD.

### 3. Deploy echo services and ingress

```bash
chmod +x scripts/deploy.sh
./scripts/deploy.sh
```

`scripts/deploy.sh` performs:

- `kubectl apply -f k8s/namespace.yaml`  
- `kubectl apply -f k8s/deploy-foo.yaml`  
- `kubectl apply -f k8s/deploy-bar.yaml`  
- `kubectl apply -f k8s/ingress.yaml`  
- Waits for the `echo-foo` and `echo-bar` deployments to become available.  
- Calls `curl -H "Host: foo.localhost"` and `curl -H "Host: bar.localhost"` against the KinD control-plane IP and ingress nodePort to validate the expected responses (`foo` and `bar`).

If any check fails, the script exits with a non-zero status.

### 4. Run the load test locally

```bash
chmod +x scripts/loadtest.sh
./scripts/loadtest.sh
```

`scripts/loadtest.sh`:

- Installs `hey` if it is not already present (downloads the binary and moves it to `/usr/local/bin/hey`).  
- Auto-detects the exposed ingress endpoint (or uses `KIND_INGRESS_HOST` / `KIND_INGRESS_PORT` overrides).  
- Runs randomized `hey` traffic against `foo.localhost` and `bar.localhost`, varying request counts and concurrency per host.  
- Parses `hey` output to extract:  
  - Requests per second  
  - Average latency  
  - P90 and P95 latency  
  - Non-2xx (error) count  
- Writes a Markdown report to `loadtest-report.md`.

You can view the report with:

```bash
cat loadtest-report.md
```

***

## CI workflow (GitHub Actions)

The workflow `.github/workflows/ci.yaml` runs on every `pull_request` to `main` and:

1. Checks out the repository.  
2. Installs `kubectl` and `kind`.  
3. Creates the KinD multi-node cluster using `kind/cluster-config.yaml`.  
4. Installs `ingress-nginx` using the same manifest as in local runs.  
5. Runs `scripts/deploy.sh` to apply manifests and validate ingress.  
6. Runs `scripts/loadtest.sh` to generate `loadtest-report.md`.  
7. Uses a PR-comment GitHub Action to post the load-test report as a comment on the PR by passing the file contents as the message.

This ensures every PR is automatically tested end-to-end: cluster creation, deployment, ingress routing, load testing, and reporting.

***

## Assumptions, time, and improvements

- **Assumptions**:  
  - `hey` is sufficient for basic latency and RPS metrics; full benchmarking can use `k6` or `Locust`.  
  - The CI runner is an Ubuntu environment with Docker privileges to run KinD.

- **Time taken**:  
  `~5 hours total (1h planning, 1.5h cluster + manifests, 1h CI wiring, 1.5h validation + docs).`

- **Possible improvements**:  
  - Use a Helm chart for `ingress-nginx` for easier version upgrades and configuration.  
  - Add Prometheus and Grafana (via Helm or Prometheus Operator) to capture CPU, memory, and request metrics during load tests, and include them in the PR comment.  
  - Use a small Go or Python tool to output the load test metrics as JSON for richer reporting and automated thresholds.
