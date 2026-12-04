# End-to-End DevOps Mini Project: CI/CD + Kubernetes + Monitoring

A small **Task API** (Python/Flask) that goes through a complete DevOps lifecycle:
code → automated tests → container image → registry → Kubernetes deployment → smoke test → live monitoring with Prometheus & Grafana.

## Architecture

```
 Developer ──git push──▶ GitHub ──▶ GitHub Actions CI/CD
                                     │ 1. test   (pytest)
                                     │ 2. build  (Docker image)  ──push──▶ GHCR registry
                                     │ 3. deploy (kind Kubernetes cluster)
                                     │ 4. verify (smoke test + Prometheus "up" check)
                                     ▼
 ┌──────────────────── Kubernetes namespace: devops-mini ────────────────────┐
 │  Deployment task-api (2 replicas, rolling update, liveness/readiness)     │
 │      │  /metrics  (prometheus_client)                                    │
 │      ▼                                                                    │
 │  Prometheus  ── pod service discovery + alert rules ──▶  Grafana dashboard│
 │  :30090                                                   :30030          │
 └───────────────────────────────────────────────────────────────────────────┘
        Service task-api (NodePort :30080)
```

| Layer | Tool | File |
|---|---|---|
| Application | Flask + gunicorn | `app/app.py` |
| Unit tests | pytest | `app/test_app.py` |
| Containerisation | Docker (slim image, non-root user) | `app/Dockerfile` |
| CI/CD (cloud) | GitHub Actions: test → build/push → deploy to kind → verify | `.github/workflows/ci-cd.yml` |
| CI/CD (local) | Jenkins pipeline: test → deploy → smoke test → auto-rollback | `Jenkinsfile` |
| Orchestration | Kubernetes Deployment, Service, probes, resource limits | `k8s/app.yaml` |
| Monitoring | Prometheus (scrape + alert rules), Grafana (provisioned dashboard) | `k8s/monitoring.yaml` |
| One-click local run | PowerShell script | `deploy.ps1` |

## Application endpoints

| Method | Path | Purpose |
|---|---|---|
| GET | `/` | Service info |
| GET | `/health` | Liveness/readiness probe |
| GET | `/tasks` | List tasks |
| POST | `/tasks` | Create task `{"title": "..."}` |
| GET | `/metrics` | Prometheus metrics |

Custom metrics: `app_requests_total{method,endpoint,status}`, `app_request_latency_seconds` (histogram), `app_tasks_total` (gauge).

## Running it locally (Docker Desktop Kubernetes)

Prerequisites: Docker Desktop with **Settings → Kubernetes → Enable Kubernetes** turned on.

```powershell
.\deploy.ps1
```

The script builds the image, runs the tests inside it, deploys the app and monitoring stack, rolls back if the rollout fails, then sends test traffic. Then open:

- API: http://localhost:30080/tasks
- Prometheus: http://localhost:30090 → Status → Targets (both task-api pods are **UP**); Alerts tab shows `TaskApiDown` and `HighErrorRate`
- Grafana: http://localhost:30030 → Dashboards → *DevOps Mini Project* → **Task API Overview** (requests/sec, p95 latency, pods up, error rate, tasks stored)

### Self-healing demo
```powershell
kubectl -n devops-mini delete pod -l app=task-api --wait=false
kubectl -n devops-mini get pods -w
```
Kubernetes recreates the pods; the Grafana "Pods up" panel dips and recovers.

### Scaling demo
```powershell
kubectl -n devops-mini scale deployment task-api --replicas=4
```
Prometheus discovers the new pods automatically (no config change).

## CI/CD on GitHub

1. Push this folder to a GitHub repo (branch `main`).
2. The **CI/CD** workflow runs on every push:
   - **test**: installs deps and runs pytest
   - **build**: builds the Docker image and pushes `ghcr.io/<owner>/task-api:<commit-sha>` and `:latest`
   - **deploy**: spins up a kind Kubernetes cluster, loads the image, applies `k8s/`, waits for rollout
   - **verify**: hits `/health`, creates a task, checks `/metrics`, and asks Prometheus that the targets are `up == 1`
3. A failed step stops the pipeline, so a broken build never gets deployed.

## Cleanup
```powershell
kubectl delete namespace devops-mini
kubectl delete clusterrole,clusterrolebinding devops-mini-prometheus
```

## Screenshots to attach for submission
1. GitHub Actions run with all 3 jobs green
2. `kubectl -n devops-mini get pods,svc`
3. `curl http://localhost:30080/tasks` output
4. Prometheus Targets page (UP) and Alerts page
5. Grafana "Task API Overview" dashboard with traffic
