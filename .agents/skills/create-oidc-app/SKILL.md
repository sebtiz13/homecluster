---
name: create-oidc-app
description: >-
  Creates a Zitadel OIDC application via Ansible (oidc_access role) and stores
  its clientID and clientSecret in OpenBao. Use when the user asks to add OIDC
  authentication or create a Zitadel Developer/Public app for an application.
---

# Create OIDC Application

Follow this procedure whenever registering a new OIDC application in Zitadel
and storing its credentials in OpenBao via Ansible.

## 1. Determine OIDC Application Details

Clarify or confirm the following details before editing files:

1. **Target Cluster (OpenBao secret location)**:
   - `salamandre`: stored at `salamandre/data/<path_name>/oidc`
   - `baku`: stored at `baku/data/<path_name>/oidc`
2. **Zitadel Project**:
   - `zitadel_dev_project_id` (**Developer apps**): internal/admin/infrastructure tools (e.g. `Kubernetes`, `Grafana`, `LiteLLM`).
   - `zitadel_pub_project_id` (**Public apps**): user-facing services (e.g. `Forgejo`, `Nextcloud`).
3. **Application Name & Path**:
   - `name`: Display name in Zitadel (e.g. `LiteLLM`, `Forgejo`).
   - `path_name`: Kebab-case identifier used in the OpenBao path `<cluster>/data/<path_name>/oidc`.
4. **URLs & Redirect URIs**:
   - External URL (e.g. `https://<app>.{{ domain_name }}`).
   - `redirect_uris`: OIDC callback URL(s) required by the app.
   - `post_logout_redirect_uris`: Optional logout redirect URL(s) (or `[]`).

### When in Doubt, Ask

If the target cluster, Zitadel project (`Developer apps` vs `Public apps`),
`path_name`, or `redirect_uris` is unclear, **ask the user** before proceeding.

## 2. Ask for Confirmation

Before modifying any files, present a concise summary and **ask the user for confirmation**:
- Zitadel project (`zitadel_dev_project_id` vs `zitadel_pub_project_id`)
- App `name`, `path_name`, and OpenBao path (`<cluster>/data/<path_name>/oidc`)
- `external_urls` entry to add (if any) in `ansible/host_vars/salamandre.yaml`
- `redirect_uris` and `post_logout_redirect_uris`
- Ansible file to update (`ansible/tasks/s_apps/oidc.yaml`)

## 3. Register External URL (if needed)

If the application is hosted on a `{{ domain_name }}` subdomain, add it to
`external_urls` in [salamandre.yaml](../../../ansible/host_vars/salamandre.yaml):

```yaml
external_urls:
  ...
  <path_name>: https://<subdomain>.{{ domain_name }}
```

## 4. Add OIDC Application in Ansible

Edit [oidc.yaml](../../../ansible/tasks/s_apps/oidc.yaml) and add the entry under
the appropriate task (`Zitadel | Create salamandre oidc access` or
`Zitadel | Create baku oidc access`):

```yaml
    - name: <AppName>
      path_name: <path_name>
      project_id: "{{ zitadel_dev_project_id }}" # or zitadel_pub_project_id
      redirect_uris:
        - "{{ external_urls.<path_name> }}/<callback-path>"
      post_logout_redirect_uris: []
```

The `oidc_access` role (`ansible/roles/oidc_access/tasks/main.yaml`) will:
1. Create the OIDC application in Zitadel (or refresh its client secret if it already exists).
2. Store `clientID` and `clientSecret` in OpenBao at `<cluster>/data/<path_name>/oidc`.

## 5. Validate

- Ensure any Kubernetes `ExternalSecret` consuming the OIDC credentials references `key: <cluster>/<path_name>/oidc` (without `/data/`), which exposes `clientID` and `clientSecret`.
