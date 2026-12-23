# Post-installation

## Backup secrets

> [!NOTE]
> If you're using the sandbox, you can skip this step.

Save the kubeconfig to a safe location like a password manager:
`./out/kubeconfig/production.yaml` (contains the `salamandre` and `baku` node contexts)

For credentials you can retrieve it with :
`fnox export -P prod`

## Admin credentials

Admin credentials can be retrieve with :

```sh
mise run credentials:get <application>
```
