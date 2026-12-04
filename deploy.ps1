# One-command local run on Docker Desktop Kubernetes: test -> build -> deploy -> smoke test.
# 'Continue' because docker/kubectl write progress to stderr; failures are checked via $LASTEXITCODE
$ErrorActionPreference = 'Continue'
$tag = "task-api:" + (Get-Date -Format 'yyyyMMddHHmmss')
Set-Location $PSScriptRoot

Write-Host "==> Build image $tag"
docker build -t $tag app
if ($LASTEXITCODE) { throw 'build failed' }

Write-Host "==> Run unit tests inside the image"
docker run --rm $tag python -m pytest -q -p no:cacheprovider
if ($LASTEXITCODE) { throw 'tests failed' }

Write-Host "==> Deploy to Kubernetes"
kubectl apply -f k8s/app.yaml
kubectl apply -f k8s/monitoring.yaml
kubectl -n devops-mini set image deployment/task-api task-api=$tag
kubectl -n devops-mini rollout status deployment/task-api --timeout=120s
if ($LASTEXITCODE) { kubectl -n devops-mini rollout undo deployment/task-api; throw 'rollout failed, rolled back' }

kubectl -n devops-mini rollout status deployment/prometheus --timeout=180s
kubectl -n devops-mini rollout status deployment/grafana --timeout=180s

Write-Host "==> Expose services on localhost (works for both kind and classic Docker Desktop Kubernetes)"
Get-CimInstance Win32_Process -Filter "Name='kubectl.exe'" | Where-Object CommandLine -match 'port-forward' | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
foreach ($fwd in @('svc/task-api 30080:80', 'svc/prometheus 30090:9090', 'svc/grafana 30030:3000')) {
    Start-Process kubectl -ArgumentList "-n devops-mini port-forward $fwd" -WindowStyle Hidden
}
Start-Sleep 5

Write-Host "==> Smoke test + generate some traffic"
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
