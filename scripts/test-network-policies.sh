#!/usr/bin/env bash
# Checks the NetworkPolicies with real connection attempts between running pods.
# The expected results follow the traffic table in docs/DOCUMENTATION.md.
set -uo pipefail
JS='const s=require("net").connect({host:process.argv[1],port:+process.argv[2],timeout:3000});
const done=(r)=>{console.log(r);process.exit()};
s.on("connect",()=>done("open"));s.on("timeout",()=>done("blocked"));s.on("error",()=>done("blocked"));'
export JS

probe() { # source-app open|blocked host port
  local pod result verdict=FAIL
  pod=$(kubectl -n microshop get pod -l "app.kubernetes.io/name=$1" --field-selector=status.phase=Running -o name | head -1)
  result=$(kubectl -n microshop exec "$pod" -c "$1" -- /nodejs/bin/node -e "$JS" "$3" "$4" 2>/dev/null)
  [ "$result" = "$2" ] && verdict=PASS
  echo "$verdict $1 -> $3:$4 ${result:-no result} (expected $2)"
}
export -f probe

results=$(xargs -P 6 -L 1 bash -c 'probe "$@"' _ <<'T'
gateway open user-service 3001
gateway open product-service 3002
gateway open order-service 3003
gateway open notification-service 3004
gateway open redis 6379
gateway blocked postgres 5432
gateway blocked 1.1.1.1 443
user-service open postgres 5432
user-service open redis 6379
user-service blocked product-service 3002
user-service blocked gateway 8080
product-service open postgres 5432
product-service blocked order-service 3003
order-service open product-service 3002
order-service open postgres 5432
order-service blocked user-service 3001
order-service blocked 1.1.1.1 443
notification-service open postgres 5432
notification-service open redis 6379
notification-service blocked user-service 3001
T
)

# A pod in another namespace must not reach anything.
outside=$(kubectl -n default run netpol-outsider --rm -i --restart=Never --quiet --image=busybox:1.37 -- sh -c '
  for t in gateway:8080 user-service:3001 product-service:3002 postgres:5432 redis:6379; do
    if nc -z -w 3 "${t%:*}.microshop" "${t#*:}"; then echo "FAIL outside pod -> $t open (expected blocked)"
    else echo "PASS outside pod -> $t blocked (expected blocked)"; fi
  done')

all=$(printf '%s\n%s\n' "$results" "$outside" | sort)
echo "$all"
passed=$(grep -c '^PASS' <<<"$all")
echo "$passed of 25 checks passed"
[ "$passed" -eq 25 ]
