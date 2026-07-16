# OASM Platform — Helm Chart

Helm chart to deploy the [Open Attack Surface Management (OASM)](https://github.com/oasm-platform)
platform on Kubernetes. It is the Kubernetes counterpart of the official
[oasm-docker](https://github.com/oasm-platform/oasm-docker) Docker Compose setup.

> OASM is an attack-surface / pentest platform intended for **authorized
> security testing only**. This chart only packages and deploys the platform.

## Components

`console` (nginx SPA) · `core-api` (HTTP + gRPC backend) · `oasm-worker` (×3
scanners) · `migration` (TypeORM job) · `postgres` · `redis` · `rustfs`
(S3-compatible storage) · `geo-ip-database`.

## Requirements

- Kubernetes 1.24+
- Helm 3.8+
- A default StorageClass (for postgres/redis/rustfs/geoip PVCs)
- ~4 CPU / 4 GB RAM available for the full stack

## Install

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

Or enable the Ingress:

```bash
helm upgrade oasm ./charts/oasm -n oasm \
  --set ingress.enabled=true \
  --set ingress.hosts[0].host=oasm.example.com
```

## Common configuration (`values.yaml`)

| Key | Default | Description |
|-----|---------|-------------|
| `global.imageTag` | `latest` | Tag for all first-party OASM images |
| `config.oasmCloudApiKey` | `change_me` | OASM cloud API key (also worker key) |
| `config.apiHttpPort` | `6277` | core-api HTTP port (nginx upstream target) |
| `config.apiGrpcPort` | `16276` | core-api gRPC port (workers connect here) |
| `worker.replicaCount` | `3` | Number of scanning workers |
| `postgres.enabled` | `true` | Set `false` + `postgres.auth.externalHost` for an external DB |
| `redis.enabled` | `true` | Set `false` + `redis.urlOverride` for an external Redis |
| `ingress.enabled` | `false` | Expose the console via Ingress |

Every component has its own `enabled`, `image`, `resources`, and (for
datastores) `persistence` block. See `charts/oasm/values.yaml` for the full,
commented list.

### External datastores

```bash
helm install oasm ./charts/oasm -n oasm --create-namespace \
  --set postgres.enabled=false \
  --set postgres.auth.externalHost=my-pg.internal \
  --set postgres.auth.password=secret \
  --set redis.enabled=false \
  --set redis.urlOverride=redis://:pw@my-redis:6379/0
```

## Local development & testing (k3d)

The repo ships a `Makefile` that spins up a local [k3d](https://k3d.io) cluster
and verifies the chart end-to-end:

```bash
make cluster    # create k3d cluster + export kubeconfig to ./.k3d-kubeconfig
make verify     # lint + render + install + wait Ready + assert /api/health = 200
make logs       # tail core-api / worker
make clean      # uninstall the release
make cluster-delete
```

`make verify` is the gate to run **before committing** any chart change: it
lints, renders, installs on a local k3d cluster and asserts the whole stack is
healthy.

## License

Follows the upstream OASM project license.
