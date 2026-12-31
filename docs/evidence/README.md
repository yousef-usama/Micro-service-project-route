# Evidence

Terminal screenshots show commands running live in a browser-based terminal, with the date and time of each run. App screenshots come from the browser tests.

Screenshots of failures are in [`docs/FAILURES.md`](../FAILURES.md), each with its cause and fix.

## Docker

### Strong random secrets are generated and ignored by git

![Strong random secrets are generated and ignored by git](screenshots/docker-01-generate-secrets.png)

### The whole system starts and every container is healthy

![The whole system starts and every container is healthy](screenshots/docker-02-compose-up.png)

### `GET /api/health` returns `ok` for every service

![GET /api/health returns ok for every service](screenshots/docker-03-health.png)

### Only the gateway is reachable

![Only the gateway is reachable](screenshots/docker-04-only-gateway-reachable.png)

### Non-root, read-only, no capabilities, restart policy

![Non-root, read-only, no capabilities, restart policy](screenshots/docker-05-hardening.png)

### Admin login works with the generated password only

![Admin login works with the generated password only](screenshots/docker-06-admin-login.png)

### No secret in container settings, logs or image layers

![No secret in container settings, logs or image layers](screenshots/docker-07-no-secrets-in-images.png)

### `scripts/test.sh` passes

![scripts/test.sh passes](screenshots/docker-08-test-suite.png)

## Kubernetes

### All components run, with 2 replicas per service

![All components run, with 2 replicas per service](screenshots/k8s-01-pods-running.png)

### `GET /api/health` returns `ok` through the Ingress

![GET /api/health returns ok through the Ingress](screenshots/k8s-02-health-through-ingress.png)

### Only the gateway is exposed

![Only the gateway is exposed](screenshots/k8s-03-only-gateway-exposed.png)

### NetworkPolicies, tested with real connections

![NetworkPolicies, tested with real connections](screenshots/k8s-04-network-policies.png)

### Insecure pods are rejected

![Insecure pods are rejected](screenshots/k8s-05-pod-security.png)

### Kubernetes Secret, with no value in the manifests

![Kubernetes Secret, with no value in the manifests](screenshots/k8s-06-secrets.png)

### `scripts/test.sh` passes

![scripts/test.sh passes](screenshots/k8s-07-test-suite.png)

### Three replicas start on an empty database and seed it once

![Three replicas start on an empty database and seed it once](screenshots/k8s-08-first-start.png)

### Recovery from losing Postgres, Redis and a consumer

![Recovery from losing Postgres, Redis and a consumer](screenshots/k8s-09-recovery.png)

### Autoscaling under load

![Autoscaling under load](screenshots/k8s-10-autoscaling.png)

### Gateways survive repeated Redis outages

![Gateways survive repeated Redis outages](screenshots/k8s-11-redis-outage.png)

### The app on Kubernetes, signed in as admin

![The app on Kubernetes, signed in as admin](screenshots/k8s-12-app-on-kubernetes.png)

## Private registry

### Seven private images, tagged with the commit SHA

![Seven private images, tagged with the commit SHA](screenshots/registry-01-private-images.png)

### Pulling works only after logging in

![Pulling works only after logging in](screenshots/registry-02-login-required.png)

### Every image is signed by the pipeline

![Every image is signed by the pipeline](screenshots/registry-03-signature.png)

## Pipeline and security

### The pull request pipeline passes locally under `act`

![The pull request pipeline passes locally under act](screenshots/pipeline-01-act.png)

### The pull request pipeline passes on GitHub

![The pull request pipeline passes on GitHub](screenshots/pipeline-02-github-pull-request.png)

### The `main` pipeline passes on GitHub, from scans to deployment

![The main pipeline passes on GitHub, from scans to deployment](screenshots/pipeline-03-github-main.png)

### It deploys from the private registry and passes all 24 tests on Kubernetes

![It deploys from the private registry and passes all 24 tests on Kubernetes](screenshots/pipeline-04-github-deploy.png)

### A pull request with a vulnerable image is blocked

![A pull request with a vulnerable image is blocked](screenshots/pipeline-05-github-vulnerable-image.png)

### The scan gate's log for that pull request

![The scan gate's log for that pull request](screenshots/pipeline-06-github-gate-log.png)

### No secret in the git history

![No secret in the git history](screenshots/security-01-gitleaks.png)

### Dockerfile, workflow and Kubernetes linters

![Dockerfile, workflow and Kubernetes linters](screenshots/security-02-hadolint-kube.png)

### All seven images pass the vulnerability gate

![All seven images pass the vulnerability gate](screenshots/security-03-trivy-all-images.png)

### Full scan report for one image

![Full scan report for one image](screenshots/security-04-trivy-report.png)

### A known-vulnerable image is rejected

![A known-vulnerable image is rejected](screenshots/security-05-vulnerable-image-rejected.png)

## GitOps and monitoring

From the rehearsal on minikube. See [failures 9 to 11](../FAILURES.md) for what went wrong on the way.

### Argo CD manages the cluster from git

![Argo CD manages the cluster from git](screenshots/gitops-04-argocd-apps.png)

### Everything the shop consists of, in sync

The commit author's email address is hidden in this screenshot.

![Everything the shop consists of, in sync](screenshots/gitops-05-argocd-tree.png)

### A broken release does not replace the running pods

![A broken release does not replace the running pods](screenshots/gitops-03-broken-release.png)

### `git revert` brings every pod back

![git revert brings every pod back](screenshots/gitops-06-rollback.png)

### Dashboard with real orders

The orders come from `scripts/demo-orders.mjs` and the test suite. Each demo run changed the numbers by exactly the totals it printed. Three panels had no data here: Argo CD was switched off for this half of the rehearsal, autoscaling was off, and minikube does not report volume usage.

![Dashboard with real orders](screenshots/gitops-01-dashboard.png)

### The low stock alert fires

![The low stock alert fires](screenshots/gitops-02-low-stock-alert.png)

## AWS infrastructure

The first three checks run without an AWS account. The account ID is hidden in the screenshots.

### Terraform is formatted and valid

![Terraform is formatted and valid](screenshots/terraform-01-validate.png)

### Checkov rejects an insecure example and passes the real code

![Checkov rejects an insecure example and passes the real code](screenshots/terraform-02-checkov.png)

### Module tests pass

![Module tests pass](screenshots/terraform-03-tests.png)

### The bootstrap resources exist, and the state bucket is private

![The bootstrap resources exist, and the state bucket is private](screenshots/terraform-04-bootstrap.png)

### The production environment needs approval and allows only main

![The production environment needs approval and allows only main](screenshots/terraform-05-environment.png)

### The production plan

The ID in the first line identifies this exact plan. The apply workflow accepts no other.

![The production plan](screenshots/terraform-06-plan.png)

## EKS

### Rehearsal without AWS

Argo CD installs the platform on a local test cluster. `acm-controller` and `platform` need real AWS access, so they are not healthy here, and the shop waits for them.

![Argo CD applications on the test cluster](screenshots/eks-01-gitops-rehearsal.png)

### Certificate path

A test certificate authority stands in for Let's Encrypt. The certificate is split into the three parts that ACM needs, and they match.

![The certificate and its parts](screenshots/eks-02-certificate-parts.png)

### Running on EKS

Everything is installed. Only the shop is still "Progressing": it gets its load balancer with the production certificate.

![Applications on EKS](screenshots/eks-03-applications.png)

![The shop's pods and secrets on EKS](screenshots/eks-04-pods.png)

### Staging certificate

![The staging certificate from Let's Encrypt](screenshots/eks-05-staging-certificate.png)

### Network rules

All 25 checks pass on EKS.

![Network rules on EKS](screenshots/eks-06-network-policies.png)

## Live on AWS

<https://shop.yousef-usama-cloud.click>, with real orders placed through the public address. All 24 app tests also passed through it.

### Shop

![Login page](screenshots/live-01-login.png)

![Creating an account](screenshots/live-02-register.png)

![Products and cart](screenshots/live-03-shop.png)

![An order](screenshots/live-04-orders.png)

![Notifications](screenshots/live-05-notifications.png)

![A cancelled order](screenshots/live-06-order-cancelled.png)

![Admin page](screenshots/live-07-admin.png)

The first two pictures still show the original text with the demo password. The live shop never accepted that password, and the text has been corrected since.

### Grafana

![The dashboard with real orders](screenshots/live-08-grafana.png)

The figures match the database: 33 confirmed orders worth $2,916 and 8 cancelled ones.

### Prometheus

The low stock alert is correct: the tests sell out some products on purpose.

![Alerts](screenshots/live-09-prometheus-alerts.png)

### Argo CD

![All applications are healthy and in sync](screenshots/live-10-argocd.png)

![The shop, deployed from the pipeline's release commit](screenshots/live-11-argocd-shop.png)

### GitHub

![The full pipeline on main, up to the release](screenshots/live-12-github-pipeline.png)

![The approved Terraform apply](screenshots/live-13-github-terraform-apply.png)

![The release commit that Argo CD deploys](screenshots/live-14-github-release-commit.png)

![Merged pull requests](screenshots/live-15-github-pull-requests.png)

## The app in Docker

### Shop

![Shop](screenshots/app-01-shop.png)

### Order placed

![Order placed](screenshots/app-02-order-placed.png)

### Notifications

![Notifications](screenshots/app-03-notifications.png)

### Order cancelled

![Order cancelled](screenshots/app-04-order-cancelled.png)

### Admin page

![Admin page](screenshots/app-05-admin.png)
