# Mise

This repository uses [Mise](https://mise.jdx.dev/) to manage tool versions and
project commands:

- Tool versions are pinned in [`mise.toml`](/mise.toml)
- Commands (tasks) live in [`.mise/tasks/`](/.mise/tasks/) and can be listed
  with `mise run --help`

## Installed tools

- [Python](https://www.python.org/) (3.15 is not supported by Ansible)
- [uv](https://github.com/astral-sh/uv)
- [mkcert](https://github.com/FiloSottile/mkcert)
- [jq](https://stedolan.github.io/jq/)
- [yq](https://mikefarah.gitbook.io/yq)
- [jwt](https://github.com/mike-engel/jwt-cli)
- [kubectl](https://kubernetes.io/docs/reference/kubectl/)
- [Flux](https://fluxcd.io/flux/cmd/)

> **NOTE**: `openSSL`, `argon2` and `pwgen` are not managed by Mise and must be
> installed manually (see the [prerequisites](../installation/production/prerequisites.md)).
> `mise run setup` checks that they are present.

## Environment variables

The following variables are defined in `mise.toml` and used by the tasks:

<!-- markdownlint-disable MD013 -->

| Variable         | Value       | Purpose                                             |
| ---------------- | ----------- | --------------------------------------------------- |
| `VM_DOMAIN_NAME` | `local.vm`  | Default domain of the development environment       |
| `ANSIBLE_DIR`    | `./ansible` | Location of the Ansible playbooks                   |
| `OUT_DIR`        | `./out`     | Generated artifacts (kubeconfigs, credentials, VMs) |

<!-- markdownlint-restore -->

The Python virtual environment is created automatically at `ansible/.venv`.

## Commands reference

### Initialization

Initialize the environment (install Python dependencies, Ansible collections,
create required directories):

```sh
mise run init
```

> `init` runs the `setup` task (checks that `pwgen`, `openssl` and `argon2` are
> installed) and the hidden `ensure-dirs` task (creates the required `out/` directories).

### Credentials

Generate admin credentials for an environment. Existing values are kept, only
missing ones are generated:

```sh
mise run credentials:generate <environment>
```

> [!NOTE]
> On a first run the task asks for two Discord Webhook URLs (alerts and watchdog).

Retrieve an admin credential:

```sh
mise run credentials:get <environment> <application>
```

Available `<application>` values: `openbao`, `zitadel`, `nextcloud`, `forgejo`,
`vaultwarden`, `seaweedfs`, `grafana`.

### Cluster

#### All-in-one (recommended)

Generate credentials and deploy the full cluster:

```sh
mise run cluster:deploy <environment> [domain] [--host <host>]
```

It runs the following steps in order:

1. `credentials:generate`
2. `vm:create` (development only)
3. `node:setup`
4. `cluster:bootstrap`
5. `cluster:configure`

> `<domain>` is required in production, optional in development (defaults to `local.vm`).

#### Step by step

Each command accepts an optional `--host <host>` flag to target a single node
(`salamandre` or `baku`, default: `all`).

<!-- markdownlint-disable MD013 -->

| Step | Command                                             | Description                                              |
| :--: | --------------------------------------------------- | -------------------------------------------------------- |
|  1   | `mise run node:setup <environment> [domain]`        | Upgrade the OS and prepare the machine (ZFS, Kubernetes) |
|  2   | `mise run cluster:bootstrap <environment> [domain]` | Deploy Flux and CA certificates                          |
|  3   | `mise run cluster:configure <environment> [domain]` | (Re)configure cluster applications                       |
|  ⚠️  | `mise run cluster:nuke <environment>`               | **Destructive** - delete Kubernetes and all applications |

<!-- markdownlint-restore -->

Aliases: `node:setup` is also available as `node:update`, and `cluster:configure`
as `cluster:reconfigure`.

> [!TIP]
> `<environment>` and `[domain]` can also be provided with the `ENVIRONMENT` and
> `DOMAIN_NAME` environment variables instead of arguments.

### Common operations

#### Update a node

To upgrade the OS and Kubernetes on one or all nodes:

```sh
# All nodes
mise run node:setup <environment>

# Single node
mise run node:setup <environment> --host <hostname>
```

#### Rotate / update credentials

To regenerate credentials (only dynamic ones like database passwords) and
reapply the configuration:

```sh
# All nodes
mise run cluster:configure <environment>

# Single node
mise run cluster:configure <environment> --host <hostname>
```

### Virtual machines (development only)

VMs are managed with [libvirt](https://libvirt.org/) on the `sebtiz13` network.
Each command accepts an optional
`--host <host>` flag to target a single VM (`salamandre` or `baku`, default: `all`).

| Command               | Description                              |
| --------------------- | ---------------------------------------- |
| `mise run vm:create`  | Create one or all VMs                    |
| `mise run vm:start`   | Start one or all VMs                     |
| `mise run vm:stop`    | Stop one or all VMs                      |
| `mise run vm:destroy` | **Destructive** - destroy one or all VMs |

> [!NOTE]
> `vm:create` and `vm:destroy` ask for the sudo password. On a first run,
> `vm:create` creates the root CA (`out/vms/rootCA.pem`) and asks for the SSH
> public key to embed in the VMs (default `~/.ssh/id_ed25519.pub`).

### Backup

Trigger a manual backup (see [Backup & Restore](./backup-restore.md#manual-backup)
for details):

```sh
mise run backup:create [-f --full] <environment>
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
