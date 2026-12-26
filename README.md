# Kubernetes Security Baseline

My list of Kubernetes security controls that I use at work, written as generic examples.

- `cluster`: audit logging and encryption of Secrets
- `namespace-baseline`: quotas, RBAC, and default-deny network policies
- `rbac`: auditor and break-glass access
- `policies`: Kyverno policies, in audit or enforce mode
- `admission`: blocks exec into production pods
- `runtime`: Falco rules for threat detection
- `secrets`: AWS Secrets Manager and Azure Key Vault
- `supply-chain`: image scanning, signing, and SBOM
- `examples/demo`: an app that passes every control

Run `make lint test` to check the files, or `make cluster install e2e` to try it on a local cluster.
