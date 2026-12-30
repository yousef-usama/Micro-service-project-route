# Evidence

`local/` was captured before the first push.

| File | Shows |
|---|---|
| `local/docker-health.json` | `GET /api/health` is `ok` for every service on Docker Compose |
| `local/kubernetes.txt` | Pods, autoscalers and policies on a local cluster, and 25 of 25 NetworkPolicy checks |
| `local/pipeline-act.txt` | The pull request pipeline passing under `act` |
| `local/scan-reports/` | Trivy reports per image (all severities), and the known-vulnerable image the gate rejects |
| `local/screenshots/` | The app during the browser tests |
