#!/usr/bin/env bash
# Checks on the local kind cluster that each control blocks or allows what it should.
set -euo pipefail

cd "$(dirname "$0")/../.."

failures=0

k() {
  kubectl --context kind-baseline "$@"
}

pass() {
  echo "PASS  $1"
}

fail() {
  echo "FAIL  $1"
  failures=$((failures + 1))
}

retry() {
  local attempt
  for attempt in $(seq 1 30); do
    if "$@"; then
      return 0
    fi
    sleep 2
  done
  echo "gave up after ${attempt} attempts: $*" >&2
  return 1
}

rejected() {
  local expected=$1 output
  shift
  if output=$("$@" 2>&1); then
    return 1
  fi
  grep -q -- "$expected" <<<"$output"
}

check() {
  local name=$1
  shift
  if "$@"; then
    pass "$name"
  else
    fail "$name"
  fi
}

can_i() {
  local expected=$1 answer
  shift
  answer=$(k auth can-i "$@" 2>/dev/null || true)
  [[ $answer == "$expected" ]]
}

seccomp_added() {
  local profile
  profile=$(k apply -n demo --dry-run=server -f tests/e2e/no-seccomp-pod.yaml \
    -o 'jsonpath={.spec.securityContext.seccompProfile.type}')
  [[ $profile == RuntimeDefault ]]
}

echo "Waiting for policies to become active"
retry rejected disallow-latest-tag \
  k apply -n demo --dry-run=server -f tests/policies/bad/disallow-latest-tag.yaml

for file in tests/policies/bad/*.yaml; do
  policy=$(basename "$file" .yaml)
  namespace=demo
  if [[ $policy == disallow-default-namespace ]]; then
    namespace=default
  fi
  check "policy blocks: $policy" \
    retry rejected "$policy" k apply -n "$namespace" --dry-run=server -f "$file"
done

check "policies allow compliant resources" \
  k apply -n demo --dry-run=server -f tests/policies/good.yaml
check "pod security blocks privileged pods" \
  rejected PodSecurity k apply -n demo --dry-run=server -f tests/e2e/privileged-pod.yaml
check "seccomp profile is added" retry seccomp_added

check "exec into production is blocked" \
  retry rejected restrict-exec k exec -n demo deploy/web -- /agnhost --help
check "break-glass can exec" \
  k exec -n demo --as=oncall --as-group=platform-breakglass deploy/web -- /agnhost --help

k delete -n demo --ignore-not-found -f tests/e2e/network-clients.yaml
k apply -n demo -f tests/e2e/network-clients.yaml
check "network policy allows web to api" \
  k wait -n demo --for='jsonpath={.status.phase}=Succeeded' pod/client-allowed --timeout=120s
check "network policy blocks other pods" \
  k wait -n demo --for='jsonpath={.status.phase}=Failed' pod/client-blocked --timeout=120s
k delete -n demo -f tests/e2e/network-clients.yaml

k apply -f tests/e2e/default-deny-namespace.yaml
check "default deny is generated" \
  retry k get networkpolicy -n generated-test generated-default-deny
k delete -f tests/e2e/default-deny-namespace.yaml

check "developers can read logs" \
  can_i yes get pods --subresource=log -n demo --as=dev --as-group=app-developers
check "developers cannot read secrets" \
  can_i no get secrets -n demo --as=dev --as-group=app-developers
check "ci can deploy" \
  can_i yes create deployments.apps -n demo --as=ci --as-group=ci-deployers
check "ci cannot change rbac" \
  can_i no create rolebindings.rbac.authorization.k8s.io -n demo --as=ci --as-group=ci-deployers
check "auditors cannot read secrets" \
  can_i no get secrets -A --as=auditor --as-group=security-auditors

if ((failures > 0)); then
  echo "$failures checks failed"
  exit 1
fi
echo "All checks passed"
