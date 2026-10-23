# DockuWiki

A non-root DokuWiki container with Nginx, PHP-FPM and hourly Git backups.

## Pinned software

- Base: `php:8.4.27-fpm-trixie` (Debian Trixie variant, explicit tag)
- PHP: `8.4.27`
- DokuWiki: `2026-07-14c` (`Mort` 57.3)
- DokuWiki SHA-256: `7e9b4dcb5ecb91a57f71b9b77dcec7bcf929959881464796611349ed1d183176`

DokuWiki 2026-07-14c declares PHP `>=8.2`. PHP 8.4 receives security support through
2028-12-31. PHP 8.4.27 meets the fixed-version threshold for CVE-2026-109618 and
CVE-2026-109619.

The base tag is fixed but not digest-pinned. Pinning a registry digest gives byte-for-byte
base selection, but also prevents rebuilt base images from delivering Debian fixes under the
same PHP tag. Production CI should resolve, review and periodically update the multi-arch
digest, for example `FROM php:8.4.27-fpm-trixie@sha256:...`.

## Build

```sh
./build.sh
```

The default creates `dockuwiki:2026-07-14c-php8.4.27` for local `linux/amd64` use.
The official PHP base and installed Debian packages support `linux/amd64` and `linux/arm64`:

```sh
PLATFORMS=linux/amd64,linux/arm64 \
OUTPUT_MODE=--push \
IMAGE_NAME=registry.example/dockuwiki:2026-07-14c-php8.4.27 \
./build.sh
```

DokuWiki version and checksum can be overridden together with `--build-arg`; never change
only one of them.

## Runtime

Required environment variables:

- `REMOTE_URL`: SSH Git remote containing the wiki
- `SSH_DOMAIN`: Git server hostname

Optional variables:

- `SSH_PORT` (default `22`)
- `GIT_BRANCH` (default `master`, preserving the legacy behavior)
- `SSH_HOST_KEY_SHA256`: expected `SHA256:...` SSH host-key fingerprint

If no private key exists, the first start creates an Ed25519 deploy key and prints only its
public key. Persist or mount `/home/wiki/.ssh`. For strict host authentication, mount a
pre-approved `known_hosts` file read/write at `/home/wiki/.ssh/known_hosts`, or set
`SSH_HOST_KEY_SHA256`. Without either, first use is explicitly trust-on-first-use.

Example:

```sh
docker run --rm --name dockuwiki \
  --read-only \
  --tmpfs /tmp:rw,noexec,nosuid,size=64m \
  -p 3000:3000 \
  -e REMOTE_URL=git@example.org:team/wiki.git \
  -e SSH_DOMAIN=example.org \
  -v dockuwiki-web:/home/wiki/web \
  -v dockuwiki-ssh:/home/wiki/.ssh \
  dockuwiki:2026-07-14c-php8.4.27
```

The container and all services run as UID/GID `10001`. The two mounted paths must be writable
by that identity. Files use mode `0640`, directories `0750`, and SSH material stricter modes.
The application listens on port `3000`; existing Services targeting port 3000 need no change.

## Health and Kubernetes

No Ingress is provided or required. Recommended pod settings (apply separately to the existing
workload after validating storage ownership):

```yaml
securityContext:
  runAsNonRoot: true
  runAsUser: 10001
  runAsGroup: 10001
  fsGroup: 10001
  seccompProfile:
    type: RuntimeDefault
containers:
  - name: dokuwiki
    ports:
      - name: http
        containerPort: 3000
    securityContext:
      allowPrivilegeEscalation: false
      capabilities:
        drop: ["ALL"]
      readOnlyRootFilesystem: true
    readinessProbe:
      httpGet: {path: /healthz, port: http}
      periodSeconds: 10
    livenessProbe:
      httpGet: {path: /healthz, port: http}
      initialDelaySeconds: 20
      periodSeconds: 30
    volumeMounts:
      - {name: tmp, mountPath: /tmp}
      - {name: web, mountPath: /home/wiki/web}
      - {name: ssh, mountPath: /home/wiki/.ssh}
volumes:
  - name: tmp
    emptyDir: {sizeLimit: 64Mi}
```

Use persistent volumes for `web` and `ssh`. A single replica is required because the Git
backup workflow is not a distributed lock. Existing volumes created with another UID need a
one-time ownership migration performed outside this image.

## Verification

```sh
docker build --pull --tag dockuwiki:test .
docker run --rm --entrypoint php dockuwiki:test -v
docker run --rm --entrypoint php dockuwiki:test -m
docker run --rm --entrypoint nginx dockuwiki:test -t
docker run --rm --entrypoint php-fpm dockuwiki:test -t
trivy image --severity HIGH,CRITICAL --ignore-unfixed=false dockuwiki:test
```

For an HTTP test, use an empty test remote and provide the SSH settings, then verify `/healthz`,
`/install.php`, a static asset, runtime UID/GID and graceful `docker stop --time 15` behavior.
Never use a production deploy key for this test.

## Rollback

Keep the previous immutable image tag or digest and its manifests. Roll back only the image
reference (`kubectl rollout undo deployment/<name>` when rollout history is available). Do not
delete or recreate the web/SSH persistent volumes. Before first production start, snapshot the
web volume or ensure the Git remote is fully pushed; DokuWiki/plugin upgrades may change data
that an older image cannot safely interpret.
