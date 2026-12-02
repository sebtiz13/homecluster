---
name: create-openbao-secret
description: >-
  Generates application secrets in .mise/tasks/credentials/generate and injects
  them into OpenBao via Ansible (openbao_secret role). Use when the user asks to
  generate, add, or store secrets for an application in OpenBao.
---

# Create OpenBao Secret

Follow this procedure whenever generating credentials and storing them in OpenBao
through Ansible.

## 1. Determine Secret Details

Clarify or confirm the following details before editing files:

1. **Cluster**: `salamandre` (`ansible/tasks/s_apps/secrets.yaml`) or `baku`
   (`ansible/tasks/b_apps/secrets.yaml`).
2. **Application & Tag**: `<app>` (kebab-case, used as Ansible `tags: <app>`).
3. **OpenBao Path(s)**:
   - OpenBao KV v2 API path in Ansible: `<cluster>/data/<app>/<subpath>` (e.g. `salamandre/data/litellm/database`).
   - Corresponding Kubernetes `ExternalSecret` `key`: `<cluster>/<app>/<subpath>` (without `/data/`).
4. **Keys & Generation Strategy**:
   - **Generated & persisted locally** (preferred for DB passwords, master keys, admin passwords): add to `.mise/tasks/credentials/generate` under `admin_passwords.yaml` (loaded as `admin_passwords` in Ansible) or as a dedicated file in `$CREDS_FOLDER`.
   - **Ephemeral / Ansible-only**: use `lookup('ansible.builtin.password', '/dev/null', ...)` directly in `secrets.yaml` only if the secret never needs to be read outside OpenBao.

### When in Doubt, Ask

If the cluster, OpenBao path, secret keys, or generation strategy is unclear,
**ask the user** before proceeding.

## 2. Ask for Confirmation

Before modifying any files, present a concise summary and **ask the user for confirmation**:
- Cluster (`salamandre` or `baku`)
- Secret path(s) in OpenBao (`<cluster>/data/<app>/...`) and keys
- Generation entries to add in `.mise/tasks/credentials/generate`
- Ansible file to update (`ansible/tasks/s_apps/secrets.yaml` or `ansible/tasks/b_apps/secrets.yaml`)

## 3. Add Secret Generation

Edit [generate](../../../.mise/tasks/credentials/generate):

- For structured application credentials stored in `admin_passwords.yaml`, use `insert_value`:
  ```bash
  insert_value "$FILE" .<cluster>.<app>.<key> "$(pwgen -cn 32 1)"
  ```
  - Use `pwgen -cn 32 1` when the value must be URL-safe (e.g. database passwords interpolated into connection strings) or prefixed (e.g. `"sk-$(pwgen -cn 32 1)"`).
  - Use `$(randpw 16)` or `$(randpw 32)` for general admin passwords.
- For standalone token/key files in `$CREDS_FOLDER`:
  ```bash
  FILE="$CREDS_FOLDER/<app>_<token>"
  if [ ! -e "$FILE" ]; then
    touch "$FILE"
    openssl rand -hex 20 > "$FILE"
  fi
  ```

## 4. Add OpenBao Injection Task

Edit `ansible/tasks/s_apps/secrets.yaml` (for `salamandre`) or
`ansible/tasks/b_apps/secrets.yaml` (for `baku`) using the `openbao_secret` role:

### Single secret
```yaml
- name: OpenBao | Fill <app> application secrets # noqa: var-naming[no-role-prefix]
  ansible.builtin.include_role:
    name: openbao_secret
  tags: <app>
  vars:
    path: <cluster>/data/<app>/<subpath>
    data:
      <key>: "{{ admin_passwords.<cluster>.<app>.<key> }}"
```

### Multiple secrets (loop)
```yaml
- name: OpenBao | Fill <app> application secrets # noqa: var-naming[no-role-prefix]
  ansible.builtin.include_role:
    name: openbao_secret
  tags: <app>
  vars:
    path: "<cluster>/data/<app>/{{ item.item }}"
    data: "{{ item.data }}"
  loop_control:
    label: "{{ item.item }}"
  loop:
    - item: database
      data:
        username: <app>
        password: "{{ admin_passwords.<cluster>.<app>.database }}"
    - item: app
      data:
        master_key: "{{ admin_passwords.<cluster>.<app>.master_key }}"
```

## 5. Validate

- Run `bash -n .mise/tasks/credentials/generate` to verify shell syntax.
- Verify that any Kubernetes `ExternalSecret` consuming the secret references `<cluster>/<app>/<subpath>` (without `/data/`).
