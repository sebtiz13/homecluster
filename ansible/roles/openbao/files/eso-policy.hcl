path "salamandre/*" {
  capabilities = [ "read" ]
}
path "salamandre/metadata/*" {
  capabilities = [ "list" ]
}

path "baku/*" {
  capabilities = [ "read" ]
}
path "baku/metadata/*" {
  capabilities = [ "list" ]
}

# Allow ESO to push and read TLSs
path "salamandre/data/tls/*" {
  capabilities = [ "create", "read", "update", "delete" ]
}
path "salamandre/metadata/tls/*" {
  capabilities = [ "create", "read", "update", "delete", "list" ]
}

# Allow ESO to push and read database
path "salamandre/data/db-super-user" {
  capabilities = [ "create", "read", "update" ]
}
path "salamandre/metadata/db-super-user" {
  capabilities = [ "create", "read", "update", "list"  ]
}
path "salamandre/data/+/database" {
  capabilities = [ "create", "read", "update" ]
}
path "salamandre/metadata/+/database" {
  capabilities = [ "create", "read", "update", "list"  ]
}
