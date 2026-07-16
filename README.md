# OASM Platform — Helm Chart

Helm chart to deploy the [Open Attack Surface Management (OASM)](https://github.com/oasm-platform)
platform on Kubernetes. It is the Kubernetes counterpart of the official
[oasm-docker](https://github.com/oasm-platform/oasm-docker) Docker Compose setup.

> OASM is an attack-surface / pentest platform intended for **authorized
> security pentests only**. This chart only packages and deploys the platform.

## Table of contents

- [Components](#components)
- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Using a values file](#using-a-values-file)
- [Common tasks](#common-tasks)
  - [Expose the console via Ingress](#expose-the-console-via-ingress)
  - [Use external Postgres / Redis](#use-external-postgres--redis)
  - [Pin image versions](#pin-image-versions)
  - [Scale the workers](#scale-the-workers)
- [Upgrading](#upgrading)
- [Uninstalling](#uninstalling)
- [Parameters](#parameters)
- [Contributing](#contributing)

## Components

| Component | Kind | Image | Purpose |
|-----------|------|-------|---------|
| `console` | Deployment | `oasm/oasm-console` | nginx SPA, proxies `/api/` to core-api |
| `core-api` | Deployment | `oasm/oasm-api` | main backend (HTTP `6277` + gRPC `16276`) |
| `worker` | Deployment ×3 | `oasm/oasm-worker` | scanning workers, connect over gRPC |
| `migration` | Job (hook) | `oasm/oasm-api` | runs TypeORM migrations on install/upgrade |
| `postgres` | StatefulSet | `postgres:17` | database (disable for external DB) |
| `redis` | StatefulSet | `redis:alpine` | cache/queue (disable for external Redis) |
| `rustfs` | StatefulSet | `rustfs/rustfs` | S3-compatible object storage |
| `geoip` | Deployment | `ghcr.io/l1ttps/geoip-proxy` | GeoIP proxy |

## Prerequisites

- Kubernetes 1.24+
- Helm 3.8+
- A default StorageClass (for the postgres/redis/rustfs/geoip PVCs)
- ~4 CPU / 4 GB RAM available for the full stack

## Installation

```bash
helm install oasm ./charts/oasm -n oasm --create-namespace \
  --set config.oasmCloudApiKey=<YOUR_KEY>
```

The install runs a database migration as a Helm post-install hook and returns
once it completes. Then reach the console:

```bash
kubectl port-forward -n oasm svc/oasm-console 8080:80
# open http://localhost:8080
```

> **Change the defaults before any real deployment.** `config.oasmCloudApiKey`,
> `postgres.auth.password`, `redis.password`, `rustfs.accessKey` and
> `rustfs.secretKey` all ship with placeholder values.

## Using a values file

For anything beyond a quick trial, keep your overrides in a file and pass it
with `-f`. Only set the keys you want to change — everything else falls back to
the chart defaults.

```yaml
# my-values.yaml
config:
  oasmCloudApiKey: s3cr3t-key
postgres:
  auth:
    password: a-strong-password
redis:
  password: another-strong-password
worker:
  replicaCount: 5
ingress:
  enabled: true
  className: nginx
  hosts:
    - host: oasm.example.com
      paths:
        - path: /
          pathType: Prefix
```

```bash
helm install oasm ./charts/oasm -n oasm --create-namespace -f my-values.yaml
```

## Common tasks

### Expose the console via Ingress

```bash
helm upgrade oasm ./charts/oasm -n oasm \
  --set ingress.enabled=true \
  --set ingress.className=nginx \
  --set ingress.hosts[0].host=oasm.example.com \
  --set ingress.hosts[0].paths[0].path=/ \
  --set ingress.hosts[0].paths[0].pathType=Prefix
```

The console's nginx also proxies `/api/` to core-api, so a single host serves
both the UI and the API.

### Use external Postgres / Redis

```bash
helm install oasm ./charts/oasm -n oasm --create-namespace \
  --set postgres.enabled=false \
  --set postgres.auth.externalHost=my-pg.internal \
  --set postgres.auth.externalPort=5432 \
  --set postgres.auth.username=oasm \
  --set postgres.auth.password=secret \
  --set postgres.auth.database=open_asm \
  --set redis.enabled=false \
  --set redis.urlOverride=redis://:pw@my-redis:6379/0
```

When `postgres.enabled=false`, `postgres.auth.externalHost` is **required**.
When `redis.enabled=false`, set `redis.urlOverride` to your Redis connection URL.

### Pin image versions

`global.imageTag` sets the tag for all first-party images (`console`, `core-api`,
`worker`, `migration`). Override a single component with its own `image.tag`:

```bash
helm upgrade oasm ./charts/oasm -n oasm \
  --set global.imageTag=v0.6.3 \
  --set worker.image.tag=v0.6.4-rc1
```

### Scale the workers

```bash
helm upgrade oasm ./charts/oasm -n oasm --set worker.replicaCount=5
```

## Upgrading

```bash
helm upgrade oasm ./charts/oasm -n oasm -f my-values.yaml
```

- The migration Job runs again on every upgrade (`post-upgrade` hook) and Helm
  waits for it to succeed before completing.
- Changing any credential (api key, DB/Redis passwords, RustFS keys) rolls the
  affected pods automatically via a `checksum/secret` annotation.
- Always review changes with a dry run first:
  `helm upgrade oasm ./charts/oasm -n oasm -f my-values.yaml --dry-run=server`.

## Uninstalling

```bash
helm uninstall oasm -n oasm
# PVCs are retained by design; delete them explicitly to wipe data:
kubectl delete pvc --all -n oasm
```

## Parameters

Tables below are grouped by component. Keys use dot-notation relative to the
chart root; pass them with `--set key=value` or in a values file. The source of
truth is [`values.yaml`](charts/oasm/values.yaml), whose `# --` comments follow
the [helm-docs](https://github.com/norwoodj/helm-docs) convention (regenerate
with `helm-docs --chart-search-root charts`).

### Global

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `global.imageTag` | string | `"latest"` | Tag for all first-party OASM images unless a component sets its own `image.tag`. |
| `global.imagePullSecrets` | list | `[]` | Image pull secrets applied to every workload. |
| `global.commonLabels` | object | `{}` | Extra labels added to every rendered object. |

### Shared config

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `config.oasmCloudApiKey` | string | `"change_me"` | OASM cloud API key; reused as the worker `WORKER_API_KEY`. **Change this.** |
| `config.apiHttpPort` | int | `6277` | HTTP port core-api listens on; the console nginx upstream targets it. |
| `config.apiGrpcPort` | int | `16276` | gRPC port workers connect to. |

### Console

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `console.enabled` | bool | `true` | Deploy the console. |
| `console.replicaCount` | int | `1` | Console replicas. |
| `console.image.repository` | string | `oasm/oasm-console` | Image repository. |
| `console.image.tag` | string | `""` | Image tag; falls back to `global.imageTag`. |
| `console.image.pullPolicy` | string | `IfNotPresent` | Image pull policy. |
| `console.service.type` | string | `ClusterIP` | Service type. |
| `console.service.port` | int | `80` | Service port. |
| `console.resources` | object | see values.yaml | Resource requests/limits. |
| `console.podAnnotations` | object | `{}` | Pod annotations. |
| `console.nodeSelector` | object | `{}` | Node selector. |
| `console.tolerations` | list | `[]` | Tolerations. |
| `console.affinity` | object | `{}` | Affinity rules. |

### Core API

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `coreApi.enabled` | bool | `true` | Deploy the core-api. |
| `coreApi.replicaCount` | int | `1` | core-api replicas. |
| `coreApi.image.repository` | string | `oasm/oasm-api` | Image repository. |
| `coreApi.image.tag` | string | `""` | Image tag; falls back to `global.imageTag`. |
| `coreApi.image.pullPolicy` | string | `IfNotPresent` | Image pull policy. |
| `coreApi.service.type` | string | `ClusterIP` | Service type (exposes http + grpc). |
| `coreApi.rustfs.endpoint` | string | `""` | Object-storage endpoint; defaults to `http://<release>-rustfs:9000`. |
| `coreApi.rustfs.accessKey` | string | `rustfsadmin` | Object-storage access key for the api. |
| `coreApi.rustfs.secretKey` | string | `rustfssecret` | Object-storage secret key for the api. |
| `coreApi.resources` | object | see values.yaml | Resource requests/limits. |
| `coreApi.podAnnotations` | object | `{}` | Pod annotations. |
| `coreApi.nodeSelector` | object | `{}` | Node selector. |
| `coreApi.tolerations` | list | `[]` | Tolerations. |
| `coreApi.affinity` | object | `{}` | Affinity rules. |

### Worker

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `worker.enabled` | bool | `true` | Deploy the workers. |
| `worker.replicaCount` | int | `3` | Worker replicas (scanning concurrency scales with this). |
| `worker.image.repository` | string | `oasm/oasm-worker` | Image repository. |
| `worker.image.tag` | string | `""` | Image tag; falls back to `global.imageTag`. |
| `worker.image.pullPolicy` | string | `IfNotPresent` | Image pull policy. |
| `worker.maxConcurrency` | int | `10` | Max concurrent jobs per worker. |
| `worker.toolPath` | string | `/app/oasm-tools` | Path where pentest tools are downloaded. |
| `worker.toolsVolumeSizeLimit` | string | `2Gi` | Size limit of the emptyDir at `worker.toolPath`. |
| `worker.resources` | object | see values.yaml | Resource requests/limits. |
| `worker.podAnnotations` | object | `{}` | Pod annotations. |
| `worker.nodeSelector` | object | `{}` | Node selector. |
| `worker.tolerations` | list | `[]` | Tolerations. |
| `worker.affinity` | object | `{}` | Affinity rules. |

### Migration

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `migration.enabled` | bool | `true` | Run the migration hook Job. |
| `migration.image.repository` | string | `oasm/oasm-api` | Image repository (same as core-api). |
| `migration.image.tag` | string | `""` | Image tag; falls back to `global.imageTag`. |
| `migration.image.pullPolicy` | string | `IfNotPresent` | Image pull policy. |
| `migration.backoffLimit` | int | `3` | Job retries before the release fails. |
| `migration.resources` | object | see values.yaml | Resource requests/limits. |

### Postgres

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `postgres.enabled` | bool | `true` | Deploy bundled PostgreSQL; `false` to use an external DB. |
| `postgres.image.repository` | string | `postgres` | Image repository. |
| `postgres.image.tag` | string | `"17"` | Image tag. |
| `postgres.image.pullPolicy` | string | `IfNotPresent` | Image pull policy. |
| `postgres.auth.username` | string | `postgres` | Database username. |
| `postgres.auth.password` | string | `postgres` | Database password (Secret). **Change this.** |
| `postgres.auth.database` | string | `open_asm` | Database name. |
| `postgres.auth.externalHost` | string | `""` | External DB host (required when `postgres.enabled=false`). |
| `postgres.auth.externalPort` | int | `5432` | External DB port. |
| `postgres.ssl` | bool | `false` | Connect to Postgres with SSL. |
| `postgres.persistence.enabled` | bool | `true` | Use a PVC (`false` = emptyDir). |
| `postgres.persistence.size` | string | `8Gi` | PVC size. |
| `postgres.persistence.storageClass` | string | `""` | StorageClass (empty = cluster default). |
| `postgres.persistence.accessMode` | string | `ReadWriteOnce` | PVC access mode. |
| `postgres.resources` | object | see values.yaml | Resource requests/limits. |

### Redis

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `redis.enabled` | bool | `true` | Deploy bundled Redis; `false` to use an external Redis. |
| `redis.image.repository` | string | `redis` | Image repository. |
| `redis.image.tag` | string | `alpine` | Image tag. |
| `redis.image.pullPolicy` | string | `IfNotPresent` | Image pull policy. |
| `redis.password` | string | `open_asm` | Redis password (Secret). **Change this.** |
| `redis.urlOverride` | string | `""` | Full `REDIS_URL` override; required when `redis.enabled=false`. |
| `redis.persistence.enabled` | bool | `true` | Use a PVC. |
| `redis.persistence.size` | string | `4Gi` | PVC size. |
| `redis.persistence.storageClass` | string | `""` | StorageClass (empty = cluster default). |
| `redis.persistence.accessMode` | string | `ReadWriteOnce` | PVC access mode. |
| `redis.resources` | object | see values.yaml | Resource requests/limits. |

### RustFS

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `rustfs.enabled` | bool | `true` | Deploy bundled RustFS object storage. |
| `rustfs.image.repository` | string | `rustfs/rustfs` | Image repository. |
| `rustfs.image.tag` | string | `latest` | Image tag. |
| `rustfs.image.pullPolicy` | string | `IfNotPresent` | Image pull policy. |
| `rustfs.accessKey` | string | `rustfsadmin` | Access key (Secret). **Change this.** |
| `rustfs.secretKey` | string | `rustfssecret` | Secret key (Secret). **Change this.** |
| `rustfs.port` | int | `9000` | Service/container port. |
| `rustfs.persistence.enabled` | bool | `true` | Use a PVC. |
| `rustfs.persistence.size` | string | `10Gi` | PVC size. |
| `rustfs.persistence.storageClass` | string | `""` | StorageClass (empty = cluster default). |
| `rustfs.persistence.accessMode` | string | `ReadWriteOnce` | PVC access mode. |
| `rustfs.resources` | object | see values.yaml | Resource requests/limits. |

### GeoIP

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `geoip.enabled` | bool | `true` | Deploy the GeoIP proxy. |
| `geoip.image.repository` | string | `ghcr.io/l1ttps/geoip-proxy` | Image repository. |
| `geoip.image.tag` | string | `latest` | Image tag. |
| `geoip.image.pullPolicy` | string | `IfNotPresent` | Image pull policy. |
| `geoip.port` | int | `4360` | Service/container port. |
| `geoip.persistence.enabled` | bool | `true` | Use a PVC. |
| `geoip.persistence.size` | string | `2Gi` | PVC size. |
| `geoip.persistence.storageClass` | string | `""` | StorageClass (empty = cluster default). |
| `geoip.persistence.accessMode` | string | `ReadWriteOnce` | PVC access mode. |
| `geoip.resources` | object | see values.yaml | Resource requests/limits. |

### Ingress

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `ingress.enabled` | bool | `false` | Create an Ingress for the console. |
| `ingress.className` | string | `""` | IngressClass name (empty = default class). |
| `ingress.annotations` | object | `{}` | Ingress annotations. |
| `ingress.hosts` | list | `[{host: oasm.local, paths: [{path: /, pathType: Prefix}]}]` | Hosts and paths. |
| `ingress.tls` | list | `[]` | TLS config (`{secretName, hosts}`). |

### ServiceAccount

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `serviceAccount.create` | bool | `true` | Create a ServiceAccount for all workloads. |
| `serviceAccount.name` | string | `""` | ServiceAccount name (generated when empty). |
| `serviceAccount.annotations` | object | `{}` | ServiceAccount annotations. |

## Contributing

Development setup, the `Makefile` targets, and the k3d verification workflow
live in [`CONTRIBUTING.md`](CONTRIBUTING.md). Run `make verify` before opening a
PR.

## License

Follows the upstream OASM project license.
