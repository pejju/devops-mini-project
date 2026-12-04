# One-command local run on Docker Desktop Kubernetes: test -> build -> deploy -> smoke test.
$ErrorActionPreference = 'Stop'
$tag = "task-api:" + (Get-Date -Format 'yyyyMMddHHmmss')
Set-Location $PSScriptRoot

Write-Host "==> Build image $tag"
docker build -t $tag app
if ($LASTEXITCODE) { throw 'build failed' }

Write-Host "==> Run unit tests inside the image"
docker run --rm $tag python -m pytest -q
if ($LASTEXITCODE) { throw 'tests failed' }

Write-Host "==> Deploy to Kubernetes"
kubectl apply -f k8s/app.yaml
kubectl apply -f k8s/monitoring.yaml
kubectl -n devops-mini set image deployment/task-api task-api=$tag
kubectl -n devops-mini rollout status deployment/task-api --timeout=120s
if ($LASTEXITCODE) { kubectl -n devops-mini rollout undo deployment/task-api; throw 'rollout failed, rolled back' }

Write-Host "==> Smoke test + generate some traffic"
Start-Sleep 3
Invoke-RestMethod http://localhost:30080/health
1..20 | ForEach-Object {
    Invoke-RestMethod -Method Post -Uri http://localhost:30080/tasks -ContentType 'application/json' -Body "{`"title`":`"task $_`"}" | Out-Null
    Invoke-RestMethod http://localhost:30080/tasks | Out-Null
}
try { Invoke-RestMethod -Method Post -Uri http://localhost:30080/tasks -ContentType 'application/json' -Body '{}' } catch { }

kubectl -n devops-mini get pods,svc
Write-Host ""
Write-Host "API:        http://localhost:30080"
Write-Host "Prometheus: http://localhost:30090"
Write-Host "Grafana:    http://localhost:30030  (dashboard: DevOps Mini Project > Task API Overview)"
