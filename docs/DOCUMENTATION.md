# Microshop: containers, Kubernetes, CI/CD and security

Live on AWS EKS for a few days from 2026-12-31: <https://shop.yousef-usama-cloud.click> ([screenshots](evidence/README.md#live-on-aws))

- [1. Architecture and design decisions](#1-architecture-and-design-decisions)
- [2. Run with Docker](#2-run-with-docker)
- [3. Run on Kubernetes](#3-run-on-kubernetes)
- [4. Secrets](#4-secrets)
- [5. Private registry](#5-private-registry)
- [6. Pipeline and security tooling](#6-pipeline-and-security-tooling)
- [7. Docker vs Kubernetes](#7-docker-vs-kubernetes)
- [8. Changes to existing files](#8-changes-to-existing-files)
- [9. Known limits](#9-known-limits)
- [10. GitOps and monitoring](#10-gitops-and-monitoring)
- [11. AWS infrastructure](#11-aws-infrastructure)
- [12. Running on EKS](#12-running-on-eks)
- [13. Evidence](#13-evidence)
- [14. Use of AI](#14-use-of-ai)

## 1. Architecture and design decisions

```
            only public entry point
Browser ───────► gateway :8080 ──┬─► user-service :3001 ─────────┐
                (serves the SPA) ├─► product-service :3002 ◄─┐   ├─► Postgres :5432
                                 ├─► order-service :3003 ────┘   │   (one database per service)
                                 └─► notification-service :3004 ─┘
                 all five services ─► Redis :6379 (cache, rate limits, event stream)
```

The services' code is unchanged. These are the decisions made around it.

| Decision | Why |
|---|---|
| One `docker/Dockerfile` for all five services | They have the same shape. One file means hardening can't drift between them. |
| Distroless Node 24 base image | No shell or package manager, and it runs as a non-root user. |
| Patched Postgres and Redis images | The official images had fixable HIGH/CRITICAL findings. Ours apply pending fixes and remove `gosu`, which is only needed when starting as root. |
| Startup loader (`docker/load-secrets.js`) | The services only read environment variables. The loader reads secret files and sets the variables inside its own process, so they never appear in a manifest or in `docker inspect`. |
| The loader also waits for Redis | If a service's **first** Redis connection attempt fails, the app's client never reconnects after a later outage, and the pod stays unready until it is restarted. We found this by killing Redis in the cluster. Starting the service only once Redis answers avoids it without changing the app. `scripts/test-recovery.sh` checks it. |
| Helm chart | The same templates serve local and cloud clusters. Only the values differ. |
| Readiness uses `/health`, liveness uses a TCP check | `/health` also checks Postgres and Redis. As a liveness probe it would restart every service during a database outage. |
| `init-db` init container (`docker/init-db.js`) | Services create tables and seed products at startup without a lock. This makes replicas do it one at a time, so any replica count is safe on an empty database. |
| notification-service is a StatefulSet | Its Redis consumer name contains the hostname. A stable name lets a replaced pod recover events it had not acknowledged. |
| `preStop` sleep of 8 seconds | The app exits immediately on SIGTERM. The delay lets traffic move away first. |
| Autoscaling on an absolute CPU value | CPU requests are small on purpose, so a percentage target would trigger too early. |

### Hardening

Both platforms: non-root users, read-only root filesystem, all Linux capabilities dropped, no privilege escalation, CPU and memory limits, base images pinned by digest.

Kubernetes adds the `restricted` Pod Security Standard on the namespace, the `RuntimeDefault` seccomp profile and no service account token in any pod.

## 2. Run with Docker

Needs Docker with Compose v2, `openssl` and `bash`.

```bash
./scripts/generate-secrets.sh        # creates ./secrets (gitignored)
docker compose up --build -d --wait
curl http://localhost:8080/api/health
```

Open http://localhost:8080. Sign in as `admin@shop.local` with the password from `cat secrets/admin_password`.

Only the gateway publishes a port. Everything else is on an internal network with no route from the host or to the internet.

**Run the tests.** They check Postgres, Redis and product-service directly, so a test-only override opens those ports on `127.0.0.1`:

```bash
docker compose -f docker-compose.yml -f docker-compose.test.yml up -d --build --wait
./scripts/test-stack.sh              # sets the generated credentials, then runs scripts/test.sh
```

For the browser tests as well: `cd tests && npm i --no-save playwright && npx playwright install chromium`.

**Use the registry images instead of building:**

```bash
docker login ghcr.io -u <github-user>          # token with read:packages
export IMAGE_TAG=<git commit SHA>
docker compose pull && docker compose up -d --no-build --wait
```

**Stop:** `docker compose down` keeps the data. Adding `-v` deletes it.

## 3. Run on Kubernetes

Needs `kubectl`, `helm` and a cluster **whose network plugin enforces NetworkPolicies**. Minikube's default one silently ignores them, so use Calico:

```bash
minikube start -p microshop --cni=calico --memory=3200 --kubernetes-version=v1.36.0 \
  --addons=ingress,metrics-server
kubectl -n ingress-nginx rollout status deployment/ingress-nginx-controller --timeout=5m
```

The second command waits for the ingress controller. Without it, the installation can fail.

**1. Create the namespace and secrets.** The token file holds a GitHub token with only `read:packages`.

```bash
GHCR_USER=<github-user> GHCR_TOKEN_FILE=<path> ./scripts/generate-secrets.sh --k8s
```

**2. Install.**

```bash
helm install microshop deploy/helm/microshop -n microshop \
  -f deploy/helm/microshop/values-local.yaml \
  --set image.tag=<git commit SHA> --wait
```

With plain `kubectl`: replace `helm install` with `helm template` (same arguments, without `--wait`) and pipe it into `kubectl apply -n microshop -f -`.

**3. Open it**, either way:

```bash
kubectl -n microshop port-forward svc/gateway 8080:8080      # http://localhost:8080
# or through the Ingress:
minikube -p microshop tunnel                                 # then map microshop.local to 127.0.0.1
```

**4. Test it.**

```bash
./scripts/test-k8s.sh                 # scripts/test.sh through temporary port-forwards
./scripts/test-network-policies.sh    # tries real connections between pods
./scripts/test-recovery.sh            # Redis outage test, interrupts the shop for about a minute
```

### NetworkPolicies

Everything is denied by default, in both directions. Only this is allowed:

| From | To | Port |
|---|---|---:|
| Ingress controller | gateway | 8080 |
| gateway | the four backend services | 3001–3004 |
| order-service | product-service | 3002 |
| four backend services | Postgres | 5432 |
| all five services | Redis | 6379 |
| all pods | cluster DNS | 53 |

The chart derives service rules from the `calls` list in `values.yaml`, so URLs and policies stay in step.

### Workloads

| Workload | Kind | Replicas |
|---|---|---|
| gateway | Deployment | 2, up to 4 |
| user-, product-, order-service | Deployment | 2, up to 3 |
| notification-service | StatefulSet | 2 |
| Postgres, Redis | StatefulSet | 1 |

## 4. Secrets

| Secret | Mounted by |
|---|---|
| `db_password` | four backend services, Postgres |
| `redis_password` | five services, Redis |
| `jwt_secret` | gateway, user-service |
| `internal_token` | five services |
| `admin_password` | user-service |

- `generate-secrets.sh` creates each one with 256 random bits. It never overwrites existing secrets without `--force`.
- **Docker** mounts them with Compose `secrets:`. **Kubernetes** stores them in a Secret, mounted as read-only files. Each service gets only the keys it needs.
- `secrets/` is in `.gitignore`. `.dockerignore` is an allow-list, so secrets can't enter an image by accident.
- The pipeline scans the full git history (gitleaks) and every image (Trivy) for secrets.

**Rotation.** Restart the workloads after changing `jwt_secret`, `internal_token` or `redis_password`. Two need more:

- `db_password`: Postgres only reads it on first start. Run `ALTER USER app PASSWORD '…'` first.
- `admin_password`: the app doesn't update an existing admin. Changing the secret affects new databases only.

### In production

Kubernetes Secrets are only base64-encoded, so the source of truth should be elsewhere.

| Option | How it works | Good fit |
|---|---|---|
| **External Secrets Operator** | Copies values from a cloud secret manager into Kubernetes Secrets | Teams on one cloud. **Our choice**, with AWS Secrets Manager. |
| Sealed Secrets | Encrypted secrets live in git and only the cluster can decrypt them | Small teams without a secret manager |
| HashiCorp Vault | Central server with short-lived, generated credentials | Large or multi-cloud organisations that can operate it |

Also enable encryption at rest for etcd, and restrict who can read Secrets with RBAC.

## 5. Private registry

Images are stored privately in GitHub Container Registry: `ghcr.io/yousef-usama/microshop-<name>:<git commit SHA>`. There are seven: the five services, plus our patched Postgres and Redis. `latest` is never used, and the chart refuses to render without a tag.

- **Pipeline:** pushes with the built-in `GITHUB_TOKEN`, then checks that an anonymous pull is **refused**.
- **Docker:** `docker login ghcr.io`, then `docker compose pull`.
- **Kubernetes:** the `ghcr-pull` image pull secret, created by `generate-secrets.sh --k8s`.
- **TLS:** GHCR is only served over HTTPS.

**First-time setup.** A package that a workflow creates from a public repository is public, and GitHub does not let you make a public package private again. This happened on our first run: the pipeline's privacy check failed, and we deleted the packages and created them again. For a new package:

1. Push the first image from your own machine, with a token that has `write:packages`. The package is then private.
2. In the package settings, under **Manage Actions access**, add this repository with the **Write** role, so the pipeline can update it.

The pipeline checks each image right after pushing it, and all seven again at the end, by asking GHCR for access without logging in.

Verify a signature:

```bash
cosign verify ghcr.io/yousef-usama/microshop-gateway:<sha> \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-identity-regexp '^https://github.com/yousef-usama/Micro-service-project-route/'
```

## 6. Pipeline and security tooling

```
secret scan ┐             ┌─► integration tests ┐
lint        ├─► build ────┤                     ├─► push, sign, SBOM ─► deploy to Kubernetes ─► release
dependencies┘             └─► image scan gate ──┘       (main branch only)
CodeQL runs separately.
```

| Job | What it does |
|---|---|
| Secret scan | gitleaks over the full git history |
| Lint | hadolint, actionlint, `helm lint`, kubeconform, kube-linter |
| Dependency scan | Trivy on every `package-lock.json` |
| Build | All images once, for amd64 and arm64, saved as files |
| Integration tests | Starts Compose, checks that only the gateway is published, runs `scripts/test.sh` including browser tests |
| Image scan gate | Trivy on every image and platform. Fails on fixable HIGH/CRITICAL findings. |
| Push | Pushes **the same files** that were tested and scanned, signs them with cosign and attaches an SBOM |
| Deploy | Creates a temporary Kubernetes cluster, pulls the private images with an `imagePullSecret`, installs the chart and runs `scripts/test.sh` including browser tests |
| Release | Commits the tested image tag to `values-prod.yaml`. Argo CD deploys it from there |

- **Proof that the gate works:** every run also scans a known-vulnerable image and fails unless the gate rejects it. [Pull request 4](https://github.com/yousef-usama/Micro-service-project-route/pull/4) shows the real pipeline blocking a vulnerable image.
- **Credentials:** the only one used is the built-in `GITHUB_TOKEN`. Test secrets are generated per run.
- **Supply chain:** every action and tool image is pinned to a hash. Each job gets only the permissions it needs.
- **Updates:** Dependabot proposes weekly updates for npm, Docker images and actions.

### Test the workflows locally

```bash
actionlint
./scripts/ci/act.sh        # runs the pipeline in Docker with act
```

`act` can't reproduce CodeQL uploads, keyless signing or the push to GHCR. It also can't pass artifacts between jobs with the current artifact actions ([nektos/act#6114](https://github.com/nektos/act/issues/6114)), so jobs share one folder instead. Those parts run only on GitHub.

## 7. Docker vs Kubernetes

| | Docker Compose | Kubernetes |
|---|---|---|
| Best for | Development, tests, one small server | Production, several machines |
| Definition | `docker-compose.yml` | Helm chart |
| Machines | One | Many |
| Replicas | One per service here | At least two, autoscaled |
| Self-healing | Restarts a crashed container | Also replaces unhealthy or lost pods and stops routing to unready ones |
| Updates | Recreates containers, brief downtime | Rolling, with `helm rollback` |
| Traffic isolation | Networks: everything on `backend` can talk | NetworkPolicies: per service and port |
| Entry point | Published port 8080 | Ingress, with TLS where configured |
| Secrets | Files mounted from the host | Secret objects, access controlled by RBAC |
| Security rules | Set per container | Also enforced for the namespace |
| Private registry | `docker login` | `imagePullSecret` |
| Storage | Local volumes | PersistentVolumeClaims |
| Complexity | Low | High |

## 8. Changes to existing files

**`tests/ui.test.js`, two small fixes.** No assertion was removed or loosened.

1. The admin password is now generated, and this browser test had the demo password hardcoded, so it would always fail. Without `ADMIN_PASSWORD` it behaves as before. `tests/e2e.test.js` already uses the same pattern.

   ```diff
   -  await page.fill('input[name=password]', 'admin123');
   +  await page.fill('input[name=password]', process.env.ADMIN_PASSWORD || 'admin123');
   ```

2. The page shows "Order placed" before it reloads the product list, and the test read the stock straight after that message. It failed whenever the reload took slightly longer. It now waits for the expected stock, as the same test already did after cancelling an order.

   ```diff
   -  await page.waitForFunction((n) => {
   +  await page.waitForFunction(([n, s]) => {
        const el = [...document.querySelectorAll('.product')].find((p) => p.textContent.includes(n));
   -    return el && el.querySelector('.stock').textContent;
   -  }, name);
   +    return el && parseInt(el.querySelector('.stock').textContent, 10) === s;
   +  }, [name, before - 2]);
   ```

**`scripts/*.sh`:** made executable, as the README's commands expect. Contents unchanged.

**`README.md`:** an overview at the top, and the Docker section uses generated secrets instead of the demo password.

**`frontend/index.html`, one line of text:** the login page showed the demo password `admin123`, which does not work on Docker or Kubernetes because the password is generated there. It now refers to the README. Only `scripts/run-local.sh`, which runs without Docker, still uses the demo password by default.

Nothing under `services/` or `shared/` was changed, and no behaviour in `frontend/`.

## 9. Known limits

- Postgres and Redis run as single instances, without backups.
- On AWS, a renewed certificate is not imported into ACM again: the ACM controller does not notice the new content. This environment runs for a few days and the certificate lasts for months. For a permanent one, let ACM issue the certificate, because it also renews it.
- All backend services share one Postgres user, following the original `init.sql`.
- Demo passwords (`admin123`, `app_password`) still appear in the original README, tests and `run-local.sh`. They were in the repository already, and neither the Docker nor the Kubernetes stack accepts them.
- The reviewer needs to be given access to pull the private images. Building locally with `docker compose up --build` works without it.

## 10. GitOps and monitoring

Argo CD keeps a cluster equal to what is in git. It is used on AWS ([section 12](#12-running-on-eks)) and can be rehearsed on minikube:

```bash
./scripts/generate-secrets.sh --k8s
KUBE_CONTEXT=<context> REPO_URL=<repository> REVISION=<branch> ENVIRONMENT=rehearsal ./scripts/argocd-bootstrap.sh
```

`ENVIRONMENT` selects `values-<environment>.yaml`. For the rehearsal, set `image.tag` in `values-rehearsal.yaml` on a test branch first. The default, `prod`, is for AWS.

| Path | Content |
|---|---|
| `scripts/argocd-bootstrap.sh` | Installs Argo CD and the root application. Run once from a laptop, so the pipeline needs no admin access to the cluster |
| `deploy/argocd/apps/` | The applications. On AWS the controllers come first, then monitoring, then the shop |
| `deploy/argocd/values/` | Settings of the installed charts: monitoring and the AWS controllers |
| `deploy/helm/microshop/monitoring/` | Dashboard, alerts and the exporter's queries |

- **Deploy:** commit to git. Argo CD applies it within about two minutes.
- **Roll back:** `git revert` the release commit. This starts no pipeline, so the old version stays until the next release. Running an old pipeline again does not replace a newer version.
- **Manual changes are undone.** A deleted deployment was back after 3 seconds.
- **Give the database images their own tags** (`postgres.tag`, `redis.tag`). Otherwise every shop release restarts them.

### Dashboard and alerts

The dashboard has a business half (revenue, orders, cancellations, customers, top products, stock) and a system half (nodes, CPU, memory, pods, restarts, databases, Argo CD). Alerts cover restart loops, a node or service being down, unprocessed events, missing metrics and low stock. They are shown in Prometheus only; no email or chat is configured.

`metrics-exporter` reads the business numbers with its own Postgres account. That account is read-only and limited to the columns it needs: it cannot read names, emails, password hashes or notifications. Only Prometheus can reach the exporter.

Grafana and Argo CD are not public:

```bash
kubectl -n monitoring port-forward svc/monitoring-grafana 3000:80
kubectl -n monitoring get secret grafana-admin -o jsonpath='{.data.password}' | base64 -d
kubectl -n argocd port-forward svc/argocd-server 8081:80
```

To fill the dashboard, `scripts/demo-orders.mjs` places orders and prints the totals to expect.

## 11. AWS infrastructure

The Terraform code for the AWS version. The production environment was created with it on 2026-12-31.

| Path under `infra/terraform/` | Content |
|---|---|
| `bootstrap/` | Run once from a laptop: state bucket, GitHub OIDC provider and two pipeline roles |
| `envs/prod/` | The production environment, made of module calls |
| `modules/vpc` | Network in two zones: public subnets for the load balancer, private ones for the node |
| `modules/eks` | Cluster, one node, add-ons and administrator access |
| `modules/irsa-role` | An AWS role that exactly one Kubernetes service account can use |
| `modules/secrets` | Empty secret containers. Values never pass through Terraform |
| `modules/route53-access` | Policies that can change only the `shop` records |
| `modules/state-backend`, `modules/github-oidc` | Used by `bootstrap/` |

- **State** is in a private, versioned S3 bucket with S3-native locking.
- **No AWS keys in GitHub.** The pipeline gets short-lived tokens through OIDC. Pull requests from this repository get a read-only role. The role for changes works only from the `production` environment, which allows only `main` and needs the owner's approval for each run.
- **Another project shares this AWS account.** The roles for changes, load balancers, certificates and DNS are limited to this project's tag, network or host name. The remaining gaps are noted next to the policies.
- **The Kubernetes API** accepts only the administrator's address, and the pipeline has no access inside the cluster.
- **One node**, to stay within the budget. Replicas survive a crashed pod, but not the loss of the node.

### Terraform pipeline

`.github/workflows/terraform.yml` runs when the Terraform code changes. It is separate from `ci.yml` because it needs different permissions and should not rebuild the images.

| Job | Checks |
|---|---|
| Validate | Formatting, `terraform validate` and `tflint` |
| Security scan | Checkov. First it must reject `tests/insecure-example`, which proves the scan can fail |
| Module tests | `terraform test` with a mocked AWS: who can use each role, what stays private, and the limits that protect the budget |
| Plan | After the other three pass, a plan against the real AWS account with the read-only role. Pull requests only, not from forks |

The first three run without an AWS account. The same checks run locally:

```bash
./scripts/ci/terraform.sh validate
./scripts/ci/terraform.sh checkov
./scripts/ci/terraform.sh test
```

Each Checkov exception is written next to its resource with the reason. Mocked tests cannot show whether AWS accepts the configuration. That needs a real plan and apply.

### Applying a change

`.github/workflows/terraform-apply.yml` is started by hand from `main` and waits for approval.

1. Run it with the action `plan`. The run's summary lists every change and a plan ID, such as `50/0/0-0123456789ab`: the add/change/destroy counts and a hash of the planned values.
2. Run it with the action `apply` and that ID. It makes a new plan and applies nothing if the ID is different. The ID does not cover the private values from GitHub Secrets: the account, the administrator and the allowed addresses.

The logs are public, so they show only resource names and counts. Account IDs and IP addresses are hidden in error messages. The script logs in to AWS itself, because the official login action prints an ID from which the account ID can be decoded.

## 12. Running on EKS

The production cluster has been running since 2026-12-31. It took 12 minutes to create, and the shop's pods were ready about 3 minutes after `cluster-up.sh` started.

### Start

1. Create the infrastructure ([Applying a change](#applying-a-change)).
2. Run this once from the administrator's laptop. The token file holds a GitHub token with only `read:packages`.

```bash
GHCR_USER=<github-user> GHCR_TOKEN_FILE=<path> TF_STATE_BUCKET=<bucket> ./scripts/cluster-up.sh
```

It uploads the secrets to AWS Secrets Manager and installs Argo CD. Argo CD installs the rest from git, in this order:

| Step | Application | Purpose |
|---|---|---|
| 1 | cert-manager | Requests the certificate from Let's Encrypt |
| 2 | aws-load-balancer-controller, external-dns, external-secrets, acm-controller | Create the load balancer and the DNS record, copy the secrets, import the certificate |
| 3 | platform | Disk type and the three secrets |
| 4 | monitoring | Prometheus and Grafana |
| 5 | certificate, microshop | The shop with its certificate |

### Certificate

An AWS load balancer can only use certificates that are stored in AWS Certificate Manager (ACM):

1. cert-manager gets the certificate from Let's Encrypt with a DNS challenge.
2. External Secrets splits it into certificate, chain and key, because ACM wants them separately.
3. The ACM controller imports them. The load balancer finds the certificate by host name.

Let's Encrypt issues only a few production certificates per week, so the setup was proven with `environment: staging` in `deploy/helm/certificate/values.yaml` first. Browsers do not trust those. Only the production certificate goes to ACM, so the shop has no load balancer until the switch. If the load balancer does not appear within a few minutes after that, restart its controller: it waits longer after every failed attempt.

### Stop

```bash
TF_STATE_BUCKET=<bucket> TF_VAR_admin_principal_arn=<ARN> TF_VAR_api_allowed_cidrs='["<address>/32"]' ./scripts/cluster-down.sh
```

This deletes the cluster and all shop data. Terraform does not know the load balancer, disks and DNS records that the controllers created. The script therefore removes the shop first, waits until they are gone, and then runs `terraform destroy`. If it stops halfway, run it again.

## 13. Evidence

Screenshots of every checkpoint: [`docs/evidence`](evidence/README.md).

What failed along the way, with screenshots, causes and fixes: [`docs/FAILURES.md`](FAILURES.md).

## 14. Use of AI

I used Claude Code heavily. It wrote most of the configuration, scripts, tests and documentation in this fork. Its commits name it as co-author.

What I decided: the EKS and Argo CD design, the AWS services, the budget, separate Terraform state with S3 locking, and the rules it had to follow: test everything locally first, never expose account details, and document every failure. I approved each merge into `main` and the creation of the AWS environment.

The work was checked with the tests, scans, automated code reviews and screenshots in this repository, not only by reading it.
