# Kubernetes Security Baseline

- `cluster`: audit logging and encryption of Secrets
- `namespace-baseline`: quotas, RBAC, and default-deny network policies
- `rbac`: auditor and break-glass access
- `policies`: Kyverno policies, in audit or enforce mode
- `admission`: blocks exec into production pods
- `runtime`: Falco rules for threat detection
- `secrets`: AWS Secrets Manager and Azure Key Vault
- `supply-chain`: image scanning, signing, and SBOM

## Before you use it

- Needs Kubernetes 1.30 or later and Kyverno 1.17 or later. `runtime` needs Falco, and `secrets` needs External Secrets Operator.
- Names, accounts, and registries are examples. Replace them with your own.
- Start with `policies/audit`, and move to `policies/enforce` once the reports are clean.
- The load balancer policy is set for AWS. For Azure, change one line in `policies/base/kustomization.yaml`.

## Install Falco with the rules

```bash
helm repo add falcosecurity https://falcosecurity.github.io/charts
helm upgrade --install falco falcosecurity/falco --namespace falco --create-namespace \
  --values runtime/falco-values.yaml \
  --set-file 'customRules.baseline-rules\.yaml=runtime/baseline-rules.yaml'
```
