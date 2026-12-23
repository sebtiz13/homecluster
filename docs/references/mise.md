# Mise

This repository uses [Mise](https://mise.jdx.dev/) to manage tool versions and
project commands:

- Tool versions are pinned in [`mise.toml`](/mise.toml)
- Commands (tasks) live in [`.mise/tasks/`](/.mise/tasks/) and can be listed
  with `mise tasks ls`

## Installed tools

- [Python](https://www.python.org/) (3.15 is not supported by Ansible)
- [uv](https://github.com/astral-sh/uv)
- [mkcert](https://github.com/FiloSottile/mkcert)
- [jq](https://stedolan.github.io/jq/)
- [yq](https://mikefarah.gitbook.io/yq)
- [kubectl](https://kubernetes.io/docs/reference/kubectl/)
- [Flux](https://fluxcd.io/flux/cmd/)

> **NOTE**: `argon2` are not managed by Mise and must be installed manually
> (see the [prerequisites](../installation/production/prerequisites.md)).
> `mise run setup` checks that they are present.

## Environment variables

The following variables are defined in `mise.toml` and used by the tasks:

<!-- markdownlint-disable MD013 -->

| Variable       | Purpose                                                                   |
| -------------- | ------------------------------------------------------------------------- |
| `TZ`           | Timezone for the cluster                                                  |
| `ANSIBLE_DIR`  | Location of the Ansible playbooks                                         |
| `OUT_DIR`      | Generated artifacts (kubeconfigs, VMs)                                    |
| `KUBECONFIG`   | Reference to kubeconfig (⚠️ NEED to have `salamandre` and `baku` context) |
| `GIT_REPO_URL` | URL of the git repository                                                 |

<!-- markdownlint-restore -->

The Python virtual environment is created automatically at `ansible/.venv`.

## Commands reference

> [!IMPORTANT]
> All mise command run on `development` environment by default. To run on prod
> you MUST add `-P prod` on mise command (like `mise -P prod run`).

### Initialization

Initialize the environment (install Python dependencies, Ansible collections,
create required directories):

```sh
mise run init
```

> `init` runs the `setup` task (checks that `argon2` are installed) and the
> hidden `ensure-dirs` task (creates the required `out/` directories).

### Credentials

Fill required credentials for the environment. Existing values are kept, only
missing ones are asked:

```sh
mise run credentials:init
```

> [!NOTE]
> You can run it with `--force` flag to re define values (blank value keep the
> old one).

Retrieve an admin credential:

```sh
mise run credentials:get <application>
```

> Available `<application>` values: `openbao`, `zitadel`, `nextcloud`, `forgejo`,
> `vaultwarden`, `litellm`, `openwebui`, `grafana` and `seaweedfs`.

### Cluster

#### All-in-one (recommended)

Generate credentials and deploy the full cluster:

```sh
# Development
mise run cluster:deploy [--host <host>]
# Prod
mise -P prod run cluster:deploy [--host <host>]
```

It runs the following steps in order:

1. `credentials:init`
2. `vm:create` (development only)
3. `vm:wait` (development only)
4. `node:setup`
5. `cluster:bootstrap`
   1. `apps:flux:bootstrap` (on each machine)
   2. `apps:openbao:bootstrap` (on `salamandre`)
   3. `apps:zitadel:bootstrap` (on `salamandre`)
   4. `apps:zitadel:new-oidc` (on `salamandre`)
   5. `apps:openbao:config-oidc` (on `salamandre`)
   6. `apps:vaultwarden:bootstrap` (on `salamandre`)
   7. `apps:forgejo:bootstrap` (on `salamandre`)

#### Step by step

Each command accepts an optional `--host <host>` flag to target a single node
(`salamandre` or `baku`, default: `all`).

<!-- markdownlint-disable MD013 -->

| Step | Command                      | Description                                              |
| :--: | ---------------------------- | -------------------------------------------------------- |
|  1   | `mise run node:setup`        | Upgrade the OS and prepare the machine (ZFS, Kubernetes) |
|  2   | `mise run cluster:bootstrap` | Bootstrap the cluster (deploy and configure apps)        |
|  ⚠️  | `mise run cluster:nuke`      | **Destructive** - delete Kubernetes and all applications |

<!-- markdownlint-restore -->

Aliases: `node:setup` is also available as `node:update`.

### Common operations

#### Update a node

To upgrade the OS and Kubernetes on one or all nodes:

```sh
# All nodes
mise run node:setup

# Single node
mise run node:setup --host <hostname>
```

### Virtual machines (development only)

VMs are managed with [libvirt](https://libvirt.org/) on the `sebtiz13` network.
Each command (except `vm:ssh`) accepts an optional `--host <host>` flag to
target a single VM (`salamandre` or `baku`, default: `all`).

| Command                  | Description                                    |
| ------------------------ | ---------------------------------------------- |
| `mise run vm:create`     | Create one or all VMs                          |
| `mise run vm:start`      | Start one or all VMs                           |
| `mise run vm:stop`       | Stop one or all VMs                            |
| `mise run vm:wait`       | Waiting one or all VMs for SSH beein available |
| `mise run vm:ssh <host>` | SSH connect to an VM                           |
| `mise run vm:destroy`    | **Destructive** - destroy one or all VMs       |

> [!NOTE]
>
> - `vm:create` and `vm:destroy` ask for the sudo password. On a first run
> - `vm:create` creates the root CA (`out/vms/rootCA.pem`).

### Backup

Trigger a manual backup (see [Backup & Restore](./backup-restore.md#manual-backup)
for details):

```sh
mise run backup:create [--global-kubeconfig] [-f, --full]
```

### Testing

Validate all kustomize manifests under `kubernetes/`:

```sh
mise run test:kustomize
```

### Cleanup

Remove the development environment (dev kubeconfigs, credentials and VMs):

```sh
mise run cleanup
```
