#!/usr/bin/env bash
# Deletes the whole production environment, including the shop's data. Asks first.
#   TF_STATE_BUCKET=<bucket> ./scripts/cluster-down.sh
# Terraform does not know the load balancer, disks, DNS records and certificate that
# the controllers created. They have to go first, while the controllers still run.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${TF_STATE_BUCKET:?}" "${TF_VAR_admin_principal_arn:?}" "${TF_VAR_api_allowed_cidrs:?}"
export AWS_REGION=${AWS_REGION:-eu-north-1} AWS_PAGER="" KUBECONFIG="$HOME/.kube/microshop-eks"
read -r -p 'This deletes the cluster and all shop data. Type "delete microshop" to continue: ' answer
[ "$answer" = "delete microshop" ] || { echo "stopped"; exit 1; }
k() { kubectl --context microshop-eks "$@"; }

if k -n argocd get application root >/dev/null 2>&1; then
  # The root application has no finalizer: deleting it stops Argo CD from
  # recreating the others, which are then deleted one by one.
  k -n argocd delete application root --wait
  for app in microshop certificate; do
    k -n argocd delete application "$app" --ignore-not-found --wait --timeout=10m
  done
  k -n microshop delete pvc --all --wait --timeout=5m
fi

leftovers() {
  aws elbv2 describe-load-balancers --query "LoadBalancers[?VpcId=='$1'].LoadBalancerArn" --output text
  aws ec2 describe-volumes --filters Name=tag:Project,Values=microshop Name=tag-key,Values=kubernetes.io/created-for/pvc/name \
    --query 'Volumes[].VolumeId' --output text
  # DNS records of the shop. Those of other projects in the zone are not listed.
  aws route53 list-resource-record-sets --hosted-zone-id "$zone" \
    --query "ResourceRecordSets[?contains(Name, '$host')].Name" --output text
}
prod=infra/terraform/envs/prod
terraform -chdir=$prod init -input=false -lockfile=readonly -backend-config="bucket=$TF_STATE_BUCKET" >/dev/null
vpc=$(terraform -chdir=$prod output -raw vpc_id)
host=$(terraform -chdir=$prod output -raw shop_host)
zone=$(aws route53 list-hosted-zones-by-name --dns-name "${host#*.}" --max-items 1 --query 'HostedZones[0].Id' --output text)
for _ in $(seq 1 30); do
  left=$(leftovers "$vpc" | tr -d '[:space:]')
  [ -n "$left" ] || break
  sleep 10
done
[ -z "$left" ] || { echo "still there, delete these first:"; leftovers "$vpc"; exit 1; }

terraform -chdir=$prod destroy -input=false -auto-approve # confirmed above
echo "Resources that still have the Project=microshop tag (the state bucket and pipeline roles stay):"
aws resourcegroupstaggingapi get-resources --tag-filters Key=Project,Values=microshop \
  --query 'ResourceTagMappingList[].ResourceARN' --output text | tr '\t' '\n'
