# Contributing to the OASM Helm chart

Thanks for helping improve the OASM Helm chart! This guide covers local
development and the verification workflow every change must pass.

## Prerequisites

- [helm](https://helm.sh) 3.8+
- [kubectl](https://kubernetes.io/docs/tasks/tools/)
- [docker](https://docs.docker.com/get-docker/)
- [k3d](https://k3d.io) — runs k3s inside Docker for local clusters

> If your user is not in the `docker` group, run `docker`/`k3d` commands with
> `sudo`. Keep `kubectl`/`helm` unprivileged by using the exported kubeconfig
> (`./.k3d-kubeconfig`) — the `Makefile` handles this for you.

## Repository layout

```
charts/oasm/            # the chart (self-contained, no external subchart deps)
  Chart.yaml
  values.yaml           # every component tunable under its own key (# -- helm-docs comments)
  templates/
    _helpers.tpl        # naming, labels, image tag, dependency hosts, waitFor
    _env.tpl            # shared env blocks (postgresEnv, coreApiEnv)
    secret.yaml         # postgres/redis/rustfs/apikey credentials
    <component>.yaml    # one file per component
    migration-job.yaml  # helm post-install/post-upgrade hook
    console-configmap.yaml  # templated nginx.conf
Makefile                # dev shortcuts (see `make help`)
README.md               # user-facing docs & parameters
```

## Local development & testing (k3d)

The `Makefile` spins up a local k3d cluster and verifies the chart end-to-end.
Run targets from the repo root:

| Target | Description |
|--------|-------------|
| `make help` | List all targets |
| `make lint` | `helm lint` + render for the default and external-db value sets |
| `make template` | Render manifests to stdout |
| `make cluster` | Create the k3d cluster `oasm` and export its kubeconfig to `./.k3d-kubeconfig` |
| `make install` | `helm upgrade --install` into namespace `oasm` |
| `make verify` | Full gate: lint + install + wait all pods Ready + assert `/api/health` = 200 (direct and via the console proxy) |
| `make status` | Show pods |
| `make logs` | Tail core-api and worker logs |
| `make clean` | Uninstall the release and delete its PVCs |
| `make reset` | `clean` then `install` (fresh reinstall) |
| `make cluster-delete` | Delete the k3d cluster |

Typical loop:

```bash
make cluster        # once per session
# ... edit chart ...
make verify         # after every change
make cluster-delete # when done
```

## Definition of "verified"

A change is ready to commit only when **all** of the following hold:

1. `helm lint` is clean.
2. `helm template` renders for the default values **and** for
   `postgres.enabled=false` (external DB) — `make lint` covers both.
3. A **fresh** `helm install` succeeds (test first-boot, not just upgrade):
   ```bash
   make reset
   ```
4. All pods reach `Ready`; core-api logs `Nest application successfully started`
   and `gRPC server is running on port 16276`.
5. `/api/health` returns `200` directly and through the console nginx proxy.
6. Worker logs show `Connected to remote execute stream` and heartbeats.

`make verify` automates 1, 2, 4, 5. Run `make reset` + `make logs` for 3 and 6.

### Known-OK behaviours (not failures)

- On a fresh install core-api may restart once or twice if it connects before
  the migration hook finishes creating the schema; it self-heals. The
  `wait-for` initContainers reduce but don't fully remove this race.
- Worker pods start and heartbeat even with the default
  `config.oasmCloudApiKey=change_me`; a real key is only needed for cloud
  features.

## Chart conventions

- **Self-contained** — no Bitnami/external subchart dependencies. New backing
  services are written as plain templates so versions stay pinnable.
- Every component is gated by `<component>.enabled`, has `resources`, and uses
  the shared label/selector helpers. Never hardcode names — use the
  `oasm.componentName` / `oasm.<svc>.fullname` helpers in `_helpers.tpl`.
- Bundled datastores (postgres/redis) must stay **disable-able** in favour of an
  external endpoint.
- Keep `values.yaml` commented with the `# --` (helm-docs) convention and 1:1
  traceable to the compose service it maps. After changing values, update the
  Parameters tables in `README.md` (or regenerate with
  `helm-docs --chart-search-root charts`).
- Bump `Chart.yaml`'s `version` (SemVer) on every chart change.

### Key wiring facts (do not "fix" without checking)

- The API HTTP port is **6277**, not 6276. The compose default is 6276 but
  `.env.example` and the nginx upstream both use 6277 → the chart uses 6277
  (`config.apiHttpPort`). The `6276` in compose is only the console host port.
- The console nginx upstream must point at the **core-api Service** name and
  `config.apiHttpPort` (templated in `console-configmap.yaml`).
- `worker` connects via **gRPC** to `core-api:16276`; `WORKER_API_KEY` reuses
  `OASM_CLOUD_APIKEY`.
- Migration runs as a **post-install/post-upgrade** hook (not `pre-*`) so the
  postgres StatefulSet exists first; an initContainer waits for postgres.

## Submitting changes

1. Branch from `main`.
2. Make the change and run `make verify` (+ `make reset` for first-boot).
3. Commit with a clear message; bump the chart `version` if templates/values
   changed.
4. Open a PR describing what changed and the verification output.
