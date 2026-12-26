KYVERNO_CHART := 3.10.0
FALCO_CHART := 9.2.2
FALCO_IMAGE := falcosecurity/falco:0.45.2
CONTEXT := kind-baseline
MANIFESTS := admission examples namespace-baseline policies rbac secrets tests
CRD_SCHEMAS := https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json

.PHONY: tools lint test scan falco-test cluster install falco e2e clean

tools:
	brew bundle

lint:
	yamllint --strict .
	shellcheck tests/e2e/run.sh
	kubeconform -strict -summary -schema-location default -schema-location '$(CRD_SCHEMAS)' \
		-ignore-filename-pattern 'kustomization\.yaml$$' \
		-ignore-filename-pattern 'kyverno-(test|values)\.yaml$$' \
		$(MANIFESTS)
	gitleaks dir . --no-banner

test:
	kyverno test tests/policies

scan:
	trivy config --skip-dirs tests --severity HIGH,CRITICAL .
	trivy config --skip-dirs tests --severity CRITICAL --exit-code 1 --quiet .

falco-test:
	docker run --rm -v "$(CURDIR)/runtime:/rules:ro" $(FALCO_IMAGE) falco --validate /rules/baseline-rules.yaml

cluster:
	kind create cluster --config cluster/kind.yaml --wait 180s

install:
	helm upgrade --install kyverno kyverno --repo https://kyverno.github.io/kyverno/ \
		--kube-context $(CONTEXT) --namespace kyverno --create-namespace --version $(KYVERNO_CHART) \
		--values policies/kyverno-values.yaml --set admissionController.replicas=1 --wait --timeout 10m
	kubectl --context $(CONTEXT) apply -k policies/enforce
	kubectl --context $(CONTEXT) apply -k rbac
	kubectl --context $(CONTEXT) apply -f examples/demo/namespace.yaml
	kubectl --context $(CONTEXT) wait -n demo --for=create serviceaccount/default --timeout 60s
	kubectl --context $(CONTEXT) apply -k examples/demo
	kubectl --context $(CONTEXT) apply -f admission
	kubectl --context $(CONTEXT) wait -n demo --for=condition=Available deployment --all --timeout 180s

falco:
	helm upgrade --install falco falco --repo https://falcosecurity.github.io/charts \
		--kube-context $(CONTEXT) --namespace falco --create-namespace --version $(FALCO_CHART) \
		--values runtime/falco-values.yaml \
		--set-file 'customRules.baseline-rules\.yaml=runtime/baseline-rules.yaml' --wait --timeout 10m

e2e:
	tests/e2e/run.sh

clean:
	kind delete cluster --name baseline
