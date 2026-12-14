# Post-installation

## Backup secrets

Save the following files to a safe location like a password manager (if you're using the sandbox, you can skip this step):

- `./out/kubeconfig/production.yaml` (contains the `salamandre` and `baku` node contexts)
- `./out/credentials/production/*`

## Admin credentials

Admin credentials can be retrieve with :

```sh
mise run credentials:get <environment> <application>
```
