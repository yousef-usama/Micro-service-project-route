# Failures and fixes

What went wrong while building this project, why, and how it was fixed. The failures in the screenshots are real, not staged. Two of the screenshots show output that was saved at the time, and say so. Times are UTC unless a screenshot shows the terminal's local time (UTC+2).

| # | Failure | Found by | Cause known? |
|---|---|---|---|
| 1 | [Official Postgres and Redis images fail the vulnerability gate](#1-official-postgres-and-redis-images-fail-the-vulnerability-gate) | Local image scan | Yes |
| 2 | [Browser tests fail on Kubernetes](#2-browser-tests-fail-on-kubernetes) | Local test run | Yes |
| 3 | [A gateway never recovers after a Redis outage](#3-a-gateway-never-recovers-after-a-redis-outage) | Local failure test | Yes |
| 4 | [CodeQL reports possible logging of secrets](#4-codeql-reports-possible-logging-of-secrets) | CodeQL | Yes |
| 5 | [The published images are public](#5-the-published-images-are-public) | Pipeline privacy check | Yes |
| 6 | [The deploy job silently skips the browser tests](#6-the-deploy-job-silently-skips-the-browser-tests) | Manual review | Yes |
| 7 | [The registry refuses a signed upload](#7-the-registry-refuses-a-signed-upload) | Pipeline | Likely |
| 8 | [The gateway image becomes public again](#8-the-gateway-image-becomes-public-again) | Manual check | No |
| 9 | [Grafana never becomes ready and slows the whole cluster](#9-grafana-never-becomes-ready-and-slows-the-whole-cluster) | GitOps rehearsal | Yes |
| 10 | [Argo CD does not apply the fix](#10-argo-cd-does-not-apply-the-fix) | GitOps rehearsal | Yes |
| 11 | [Notification service stays broken after a rollback](#11-notification-service-stays-broken-after-a-rollback) | Rollback test | Yes |
| 12 | [The product-service image becomes public](#12-the-product-service-image-becomes-public) | Pipeline privacy check | No |

## 1. Official Postgres and Redis images fail the vulnerability gate

**Where:** Local scan, 30 December

- **What happened:** The official images had 33 (Postgres) and 9 (Redis) fixable HIGH or CRITICAL findings, so the scan gate rejected them.
- **Cause:** The base images are published before the latest security updates. In Postgres, 30 of the findings are in `gosu`, a helper program we don't need.
- **Fix:** We build our own Postgres and Redis images, with the updates installed and `gosu` removed from Postgres. Both now pass the same gate as the services.

The gate rejects both official images:

![The gate rejects both official images](evidence/screenshots/failure-07-official-images.png)

## 2. Browser tests fail on Kubernetes

**Where:** Local cluster, 30 December

- **What happened:** 2 of the 3 browser tests failed, although stock was correct in the API.
- **Cause:** The page shows "placed" before it reloads the product list. The test read the stock in between, and got the old number. The second failure followed from the first, which had stopped before logging out.
- **Fix:** The test now waits for the new stock number before checking it. The check itself is unchanged. See [section 8](DOCUMENTATION.md#8-changes-to-existing-files).

2 of 3 browser tests fail (saved output):

![2 of 3 browser tests fail (saved output)](evidence/screenshots/failure-08-browser-tests.png)

## 3. A gateway never recovers after a Redis outage

**Where:** Local cluster, 30 December

- **What happened:** After Postgres, Redis and a consumer were killed, one gateway pod stayed at `0/1`. When repeated on purpose, both gateways got stuck, which takes the whole shop down until they are restarted. No orders were lost.
- **Cause:** If a service's first connection to Redis fails, the app's Redis client never reconnects after a later outage.
- **Fix:** The startup loader waits for Redis before it starts a service, so the app code stays unchanged. `scripts/test-recovery.sh` repeats the failure and passes.

One gateway pod stays at 0/1:

![One gateway pod stays at 0/1](evidence/screenshots/failure-06-redis-gateway-stuck.png)

After the fix, every gateway reconnects:

![After the fix, every gateway reconnects](evidence/screenshots/k8s-11-redis-outage.png)

## 4. CodeQL reports possible logging of secrets

**Where:** [Pull request 1](https://github.com/yousef-usama/Micro-service-project-route/pull/1), 30 December

- **What happened:** The CodeQL check failed with one high severity alert in `docker/load-secrets.js`.
- **Cause:** Error messages included the Redis host and port and the secrets folder, which come from environment variables. No secret value was ever logged.
- **Fix:** Those values were removed from the messages, and CodeQL closed the alert.

The CodeQL alert:

![The CodeQL alert](evidence/screenshots/failure-01-codeql-alert.png)

## 5. The published images are public

**Where:** [First run on `main`](https://github.com/yousef-usama/Micro-service-project-route/actions/runs/52864784080), 30 December

- **What happened:** The pipeline's privacy check found that `microshop-gateway` could be pulled without logging in. All seven images were public. They contained no secrets.
- **Cause:** A package that a workflow creates from a public repository is public, and GitHub does not let you make it private again.
- **Fix:** The packages were deleted and created again as private from a laptop, then the repository was given Write access. [Pull request 2](https://github.com/yousef-usama/Micro-service-project-route/pull/2) checks each image right after it is pushed. See [section 5](DOCUMENTATION.md#5-private-registry).

The failed run:

![The failed run](evidence/screenshots/failure-02-images-public-run.png)

The privacy check's error:

![The privacy check's error](evidence/screenshots/failure-02-images-public-log.png)

After the fix, a login is required:

![After the fix, a login is required](evidence/screenshots/registry-02-login-required.png)

## 6. The deploy job silently skips the browser tests

**Where:** [Run on `main`](https://github.com/yousef-usama/Micro-service-project-route/actions/runs/52870793327), 31 December

- **What happened:** The run was green, but only the 21 API tests had run against the cluster. We noticed it while reviewing the screenshots.
- **Cause:** `scripts/test.sh` skips the browser tests when Playwright is missing, and the deploy job didn't install it.
- **Fix:** [Pull request 3](https://github.com/yousef-usama/Micro-service-project-route/pull/3) installs Playwright there and makes the pipeline fail if the browser tests would be skipped.

Only 21 tests run:

![Only 21 tests run](evidence/screenshots/failure-03-browser-tests-skipped.png)

After the fix, all 24 tests run:

![After the fix, all 24 tests run](evidence/screenshots/pipeline-04-github-deploy.png)

## 7. The registry refuses a signed upload

**Where:** [Run on `main`](https://github.com/yousef-usama/Micro-service-project-route/actions/runs/52924907671), 31 December

- **What happened:** GHCR answered "access denied" while the software list (SBOM) for `microshop-postgres` was being attached. The run stopped before the Redis image and the deployment.
- **Cause:** **Not confirmed.** The same job had pushed and signed that image seconds earlier, and the repository still had Write access, so a brief GHCR fault is the most likely explanation. The next run hit a different GHCR error ("blob unknown to registry") that went away on a retry.
- **Fix:** [Pull request 6](https://github.com/yousef-usama/Micro-service-project-route/pull/6) tries registry uploads and signatures up to three times.

The failed run:

![The failed run](evidence/screenshots/failure-04-signing-refused-run.png)

The registry's error:

![The registry's error](evidence/screenshots/failure-04-signing-refused-log.png)

## 8. The gateway image becomes public again

**Where:** Found after the same run, 31 December

- **What happened:** `microshop-gateway` was private when the pipeline checked it at 07:44 UTC, and listed as public about three minutes later. The other six stayed private.
- **Cause:** **Unknown.** Nothing in the pipeline or scripts changes visibility, and nobody changed the setting on purpose. The account's security log shows no sign-in or new token at that time, but it doesn't record package changes, so it can't settle the question.
- **Fix:** The package was deleted and republished as private. [Pull request 6](https://github.com/yousef-usama/Micro-service-project-route/pull/6) makes the check stricter: it asks GHCR for anonymous access, which reveals a public package before its image can be downloaded, and it checks all seven images again at the end. A change after the pipeline has finished would still go unnoticed.

The gateway is listed as public (saved output):

![The gateway is listed as public (saved output)](evidence/screenshots/failure-05-gateway-public-again.png)

## 9. Grafana never becomes ready and slows the whole cluster

**Where:** GitOps rehearsal on minikube, 31 December

- **What happened:** Grafana stayed at `2/3` ready and used more than 3 CPU cores. The Kubernetes API began to time out, and Argo CD lost contact with its own components.
- **Cause:** The memory limit of 384 MB was too low for Grafana 13. It hit the limit 668,245 times without being killed, and spent its time freeing memory. The laptop made it worse: it could not keep the whole cluster in real memory.
- **Fix:** Grafana now has 768 MB and at most 1 CPU, and no longer downloads plugins at startup. An update replaces the old pod before starting the new one. It then became ready in 34 seconds. Unused alert rules and API server metrics are switched off to save memory.
- **Effect on the rehearsal:** Argo CD, the monitoring stack and the shop do not fit together on the laptop. Monitoring with the shop, and Argo CD with the shop, were tested separately. All three together are still to be tested on EKS.

Grafana hits its memory limit (`max 668245`) and is not ready:

![Grafana hits its memory limit and is not ready](evidence/screenshots/failure-09-grafana-memory.png)

## 10. Argo CD does not apply the fix

**Where:** GitOps rehearsal on minikube, 31 December

- **What happened:** The fix for failure 9 was in git, but Argo CD did not apply it.
- **Cause:** Argo CD installs things in order and waits for each to become healthy. By default it waits forever, and does not look at newer commits meanwhile. So the broken version blocked its own fix.
- **Fix:** A sync now stops after 10 minutes, and retries use the newest commit. Argo CD then ended the stuck sync by itself and started applying the fixed commit.

Git has the fix, but Argo CD is still waiting for the old commit `188b065`:

![Argo CD is still waiting for the old commit](evidence/screenshots/failure-10-argocd-stuck-sync.png)

## 11. Notification service stays broken after a rollback

**Where:** GitOps rehearsal on minikube, 31 December

- **What happened:** A broken release was deployed on purpose and undone with `git revert`. The shop kept answering and every other service recovered, but `notification-service` stayed on the broken image.
- **Cause:** A known Kubernetes limitation. By default a StatefulSet waits for a pod to become ready before replacing it, and a pod with a broken image never does.
- **Fix:** `podManagementPolicy: Parallel` in the Helm chart. In the repeated test, all pods were healthy 26 seconds after the revert. Its pods can now start at the same time. Kubernetes does not allow this change on an existing StatefulSet, so an older installation needs `kubectl -n microshop delete statefulset notification-service` once, before the upgrade. The data is in Postgres and is not affected.

Kubernetes wants the good image, but the pod still has the broken one:

![Kubernetes wants the good image, but the pod still has the broken one](evidence/screenshots/failure-11-statefulset-stuck.png)

After the fix, every pod is back on the good release:

![After the fix, every pod is back on the good release](evidence/screenshots/gitops-06-rollback.png)

## 12. The product-service image becomes public

**Where:** [Pipeline run on `main`](https://github.com/yousef-usama/Micro-service-project-route/actions/runs/52949718134) after pull request 8, 31 December

- **What happened:** The same as failure 8, with another image. `microshop-product-service` was private at 08:23 UTC, and public when the pipeline pushed to it at 10:45. The stricter check from failure 8 stopped the pipeline before the deployment.
- **Cause:** **Unknown.** GitHub's documentation says only an administrator of a package can change its visibility. The account owner checked the account and found nothing unusual, and nothing in the pipeline or scripts changes visibility.
- **Fix:** The package was deleted and republished as private. This does not remove the cause, so it could happen again. The pipeline would catch it on its next run.

One of the seven images is public, so the push job failed and the deployment was skipped:

![One of the seven images is public](evidence/screenshots/failure-12-product-service-public.png)

## A failure on purpose

[Pull request 4](https://github.com/yousef-usama/Micro-service-project-route/pull/4) removes the security updates from the Redis image to show that the pipeline blocks it. It was closed without merging.

![A pull request with a vulnerable image is blocked](evidence/screenshots/pipeline-05-github-vulnerable-image.png)
