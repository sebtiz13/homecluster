# Repository architecture

## [Cluster](/kubernetes/)

### Available cluster

- `salamandre`
- `baku`

### Available project

- `base`: Reserved folder for **Flux**
- `config`: Public global configuration
- `crds`: Manage applications CRDs
- `core`: Core applications (required for other apps)
- `services`: Applications doesn't depend on each other

## [Documentation](/docs/)

This folder contains all documentation.

## [Provisioning](/ansible/)

Files for provisioning clusters.

## [Tasks](/.mise/)

[Mise](../mise.md) tasks that manage project commands.
