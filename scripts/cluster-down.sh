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

# Each request that fails stops the script. An error must not look like "nothing left".
leftovers() {
  aws elbv2 describe-load-balancers --query "LoadBalancers[?VpcId=='$vpc'].LoadBalancerArn" --output text || return 1
  aws ec2 describe-volumes --filters Name=tag:Project,Values=microshop Name=tag-key,Values=kubernetes.io/created-for/pvc/name \
    --query 'Volumes[].VolumeId' --output text || return 1
  # The shop's DNS records: its name, names below it, and ExternalDNS's ownership records.
  aws route53 list-resource-record-sets --hosted-zone-id "$zone" --query "ResourceRecordSets[?Name=='$host.' ||
    ends_with(Name, '.$host.') || (starts_with(Name, '_externaldns.') && ends_with(Name, '-$host.'))].Name" --output text || return 1
}

prod=infra/terraform/envs/prod
terraform -chdir=$prod init -input=false -lockfile=readonly -backend-config="bucket=$TF_STATE_BUCKET" >/dev/null

# "terraform destroy" removes the administrator's access before the cluster. So without
# it, an earlier run probably cleaned up already. The check below makes sure.
state=$(terraform -chdir=$prod state list)
if [[ $state == *aws_eks_access_policy_association* ]]; then
  aws eks update-kubeconfig --name microshop --alias microshop-eks >/dev/null
  # Every step can run again, so a stopped run can be repeated.
  argocd=$(k get crd applications.argoproj.io --ignore-not-found -o name)
  if [ -n "$argocd" ]; then
    # The root application has no finalizer: deleting it stops Argo CD from
    # recreating the others, which are then deleted one by one.
    for app in root microshop certificate; do
      k -n argocd delete application "$app" --ignore-not-found --wait --timeout=10m
    done
  fi
  k -n microshop delete pvc --all --wait --timeout=5m
else
  echo "no access to the cluster any more: only checking for leftovers"
fi

# Not from Terraform's outputs: a stopped "terraform destroy" can have removed them.
vpc=$(aws ec2 describe-vpcs --filters Name=tag:Project,Values=microshop --query 'Vpcs[0].VpcId' --output text)
host=$(sed -n 's/^host: //p' deploy/helm/certificate/values.yaml)
[ -n "$host" ] || { echo "no host in deploy/helm/certificate/values.yaml" >&2; exit 1; }
zone=$(aws route53 list-hosted-zones-by-name --dns-name "${host#*.}" --max-items 1 --query 'HostedZones[0].Id' --output text)
for _ in $(seq 1 30); do
  left=$(leftovers)
  [ -n "${left//[[:space:]]/}" ] || break
  sleep "${WAIT_SECONDS:-10}"
done
if [ -n "${left//[[:space:]]/}" ]; then
  echo "still there, nothing more was deleted:"
  echo "$left"
  echo "Without access to the cluster, restore it with the apply workflow, then run this again."
  exit 1
fi

terraform -chdir=$prod destroy -input=false -auto-approve # confirmed above
echo "Resources that still have the Project=microshop tag (the state bucket and pipeline roles stay):"
aws resourcegroupstaggingapi get-resources --tag-filters Key=Project,Values=microshop \
  --query 'ResourceTagMappingList[].ResourceARN' --output text | tr '\t' '\n'
