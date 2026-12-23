path "salamandre/data/+" {
  capabilities = [ "read" ]
}
path "salamandre/metadata/+" {
  capabilities = [ "list" ]
}

path "baku/data/+" {
  capabilities = [ "read" ]
}
path "baku/metadata/+" {
  capabilities = [ "list" ]
}

##
# Allow Read/Write on all secrets
##
path "salamandre/data/+/*" {
  capabilities = [ "create", "read", "update" ]
}
path "salamandre/metadata/+/*" {
  capabilities = [ "create", "read", "update", "list" ]
}

path "baku/data/+/*" {
  capabilities = [ "create", "read", "update" ]
}
path "baku/metadata/+/*" {
  capabilities = [ "create", "read", "update", "list" ]
}

# Exception: add "db-super-user" on root
path "salamandre/data/db-super-user" {
  capabilities = [ "create", "read", "update" ]
}
path "salamandre/metadata/db-super-user" {
  capabilities = [ "create", "read", "update", "list" ]
}

# Exception: Disable modifying/deleting any "ovh" secrets (read-only enforced)
path "salamandre/data/+/ovh" {
  capabilities = [ "read" ]
  denied_parameters = { "*" = [] }
}
path "salamandre/metadata/+/ovh" {
  capabilities = [ "read", "list" ]
  denied_parameters = { "*" = [] }
}

##
# Allow Read/Write/Delete on TLSs
##
path "salamandre/data/tls/*" {
  capabilities = [ "create", "read", "update", "delete" ]
}
path "salamandre/metadata/tls/*" {
  capabilities = [ "create", "read", "update", "delete", "list" ]
}
