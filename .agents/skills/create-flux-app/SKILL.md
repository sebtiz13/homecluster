---
name: create-flux-app
description: >-
  Creates a new Kubernetes application following the repository's Flux/Kustomize
  structure, targeting the right cluster, project, and environment directory
  from docs/references/architecture/repository.md. Use when the user asks to add,
  create, or adapt an application (or Helm manifest) into kubernetes/.
---

# Create Flux Application

Follow this procedure whenever creating a new application or adapting an existing
Helm/Kubernetes manifest into `kubernetes/`.

## 1. Determine Target Location

Read [repository.md](../../../docs/references/architecture/repository.md) if needed,
and determine the four placement dimensions:

1. **Project**:
   - `core`: Core or infrastructure applications required by other apps (e.g. `cert-manager`, `external-dns`, `database`, ...).
   - `services`: Independent applications that do not depend on each other (e.g. `nextcloud`, `forgejo`, `vaultwarden`, ...).
2. **Cluster**: `salamandre`, `baku`, or `common` (if shared across clusters).
3. **Environment**:
   - `base`: Shared across `dev` and `production` (referenced as `../base/<app>` from environment `kustomization.yaml` files).
   - `dev` or `production`: Environment-specific deployment (referenced as `<app>` from that environment's `kustomization.yaml`).
4. **Application & Namespace name**: Usually `<app>` for both (kebab-case).

### When in Doubt, Ask

If **any** of the project (`core` vs `services`), cluster (`salamandre` vs `baku`),
environment (`base` vs `dev` vs `production`), or namespace is unclear or not
explicitly stated by the user, **ask the user** where to place the application
before proceeding.

## 2. Ask for Confirmation

Before creating or modifying any files, present a concise summary of the plan
and **ask the user for confirmation**:
- Target directory: `kubernetes/<project>/<cluster>/<environment>/<app>`
- Namespace: `<namespace>`
- Parent `kustomization.yaml` file(s) to update
- Files to create (and whether an existing manifest/chart is being adapted)

Wait for the user's confirmation before writing files.

## 3. Create the Application Structure

Once confirmed, create the following files under
`kubernetes/<project>/<cluster>/<environment>/<app>/`:

### `<app>/kustomization.yaml`
```yaml
# vscode-kubernetes-tools: exclude
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
resources:
  - namespace.yaml
  - ks.yaml
```

### `<app>/namespace.yaml`
```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: <namespace>
```

### `<app>/ks.yaml`
```yaml
# yaml-language-server: $schema=https://raw.githubusercontent.com/fluxcd-community/flux2-schemas/main/kustomization-kustomize-v1.json
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata:
  name: <app>
  namespace: flux-system
spec:
  targetNamespace: <namespace>
  interval: 10m0s
  prune: true
  wait: true
  path: ./kubernetes/<project>/<cluster>/<environment>/<app>/app
  sourceRef:
    kind: GitRepository
    name: flux-system
```

### `<app>/app/kustomization.yaml`
```yaml
# vscode-kubernetes-tools: exclude
apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: <namespace>
resources:
  - helm-repository.yaml
  - helm-release.yaml
```
Add any extra manifests (e.g., `dnsendpoint.yaml`, `secret.yaml`) to `resources:`.

### `<app>/app/helm-repository.yaml`
```yaml
---
# yaml-language-server: $schema=https://raw.githubusercontent.com/fluxcd-community/flux2-schemas/main/helmrepository-source-v1.json
apiVersion: source.toolkit.fluxcd.io/v1
kind: HelmRepository
metadata:
  name: <app>
spec:
  # Include `type: oci` only when url starts with oci://
  interval: 24h
  url: <chart-repo-url>
```
Omit `metadata.namespace` because `app/kustomization.yaml` and `ks.yaml` set `<namespace>`.

### `<app>/app/helm-release.yaml`
```yaml
---
# yaml-language-server: $schema=https://raw.githubusercontent.com/fluxcd-community/flux2-schemas/main/helmrelease-helm-v2.json
apiVersion: helm.toolkit.fluxcd.io/v2
kind: HelmRelease
metadata:
  name: &name <app>
spec:
  releaseName: *name
  interval: 1h
  chart:
    spec:
      chart: <chart-name>
      version: "<chart-version>"
      sourceRef:
        kind: HelmRepository
        name: <app>
  values:
    # Adapted Helm values
```
Omit `metadata.namespace` here as well.

## 4. Register in Parent Kustomization

- If `<environment>` is `dev` or `production`, add `- <app>` to
  `kubernetes/<project>/<cluster>/<environment>/kustomization.yaml`.
- If `<environment>` is `base`, add `- ../base/<app>` to the confirmed target
  environment `kustomization.yaml` file(s) (`dev` and/or `production`).

## 5. Validate

Run `kustomize build` on `<app>`, `<app>/app`, and the updated parent environment
directory to verify the manifests render cleanly (or report if `kustomize` is not
available in the current environment).
