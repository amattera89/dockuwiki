#!/bin/sh
set -eu

WIKI_HOME=/home/wiki
SSH_DIRECTORY="${WIKI_HOME}/.ssh"
REPO_PATH="${WIKI_HOME}/web"
SSH_PORT="${SSH_PORT:-22}"
GIT_BRANCH="${GIT_BRANCH:-master}"

if [ -z "${SSH_DOMAIN:-}" ]; then
    echo "Need to set SSH_DOMAIN" >&2
    exit 1
fi
if [ -z "${REMOTE_URL:-}" ]; then
    echo "Need to set REMOTE_URL" >&2
    exit 1
fi
case "$SSH_PORT" in *[!0-9]*|'') echo "SSH_PORT must be numeric" >&2; exit 1;; esac
case "$SSH_DOMAIN" in -*|*[!A-Za-z0-9._:-]*) echo "SSH_DOMAIN contains invalid characters" >&2; exit 1;; esac

umask 077
mkdir -p "$SSH_DIRECTORY"
chmod 0700 "$SSH_DIRECTORY"

if [ ! -f "$SSH_DIRECTORY/id_ed25519" ] && [ ! -f "$SSH_DIRECTORY/id_rsa" ]; then
    echo "Generating a persistent Ed25519 deploy key"
    ssh-keygen -q -t ed25519 -N "" -f "$SSH_DIRECTORY/id_ed25519"
fi

if [ ! -s "$SSH_DIRECTORY/known_hosts" ]; then
    scan_file="$(mktemp "$SSH_DIRECTORY/known_hosts.XXXXXX")"
    trap 'rm -f "$scan_file"' EXIT HUP INT TERM
    attempt=1
    while ! ssh-keyscan -T 5 -p "$SSH_PORT" "$SSH_DOMAIN" >"$scan_file" 2>/dev/null; do
        if [ "$attempt" -ge 5 ]; then
            echo "Unable to retrieve the SSH host key after 5 attempts" >&2
            exit 1
        fi
        attempt=$((attempt + 1))
        sleep 2
    done

    if [ -n "${SSH_HOST_KEY_SHA256:-}" ]; then
        verified=false
        for actual in $(ssh-keygen -lf "$scan_file" -E sha256 | awk '{print $2}'); do
            if [ "$actual" = "$SSH_HOST_KEY_SHA256" ]; then
                verified=true
                break
            fi
        done
        if [ "$verified" != true ]; then
            echo "SSH host key fingerprint verification failed" >&2
            exit 1
        fi
    else
        echo "WARNING: trusting first-seen SSH host keys; mount known_hosts or set SSH_HOST_KEY_SHA256" >&2
    fi
    mv "$scan_file" "$SSH_DIRECTORY/known_hosts"
    chmod 0600 "$SSH_DIRECTORY/known_hosts"
    trap - EXIT HUP INT TERM
fi

public_key=""
for candidate in "$SSH_DIRECTORY/id_ed25519.pub" "$SSH_DIRECTORY/id_rsa.pub"; do
    if [ -f "$candidate" ]; then public_key="$candidate"; break; fi
done
echo ""
echo "WIKI SSH PUBLIC KEY (add this deploy key to the Git server):"
cat "$public_key"
echo ""

mkdir -p "$REPO_PATH"

set_perms() {
    find "$REPO_PATH" -type d -exec chmod 0750 {} +
    find "$REPO_PATH" -type f -exec chmod 0640 {} +
}

if [ ! -d "$REPO_PATH/.git" ]; then
    if [ -n "$(find "$REPO_PATH" -mindepth 1 -maxdepth 1 -print -quit)" ]; then
        echo "$REPO_PATH is not empty and is not a Git repository" >&2
        exit 1
    fi
    echo "Cloning wiki repository"
    git clone "$REMOTE_URL" "$REPO_PATH"
fi

if ! git -C "$REPO_PATH" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "$REPO_PATH was cloned but is not recognized as a Git working tree" >&2
    ls -la "$REPO_PATH" >&2
    exit 1
fi

git -C "$REPO_PATH" config --local user.email "wiki@localhost"
git -C "$REPO_PATH" config --local user.name "wiki"

if ! git -C "$REPO_PATH" rev-parse --verify HEAD >/dev/null 2>&1; then
    echo "Empty repository: installing verified DokuWiki ${DOKUWIKI_VERSION}"
    tar -xzf /opt/dokuwiki/dokuwiki.tgz -C "$REPO_PATH" --strip-components=1
    cp "$WIKI_HOME/gitignore" "$REPO_PATH/.gitignore"
    git -C "$REPO_PATH" checkout -B "$GIT_BRANCH"
    set_perms
    git -C "$REPO_PATH" add -A
    git -C "$REPO_PATH" commit -m "wiki created $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    git -C "$REPO_PATH" push -u origin "$GIT_BRANCH"
else
    git -C "$REPO_PATH" checkout "$GIT_BRANCH"
    git -C "$REPO_PATH" pull --ff-only origin "$GIT_BRANCH"
    mkdir -p \
        "$REPO_PATH/data/cache" \
        "$REPO_PATH/data/index" \
        "$REPO_PATH/data/locks" \
        "$REPO_PATH/data/tmp"
    set_perms
fi
