#!/bin/sh
set -eu

REPO_PATH=/home/wiki/web
GIT_BRANCH="${GIT_BRANCH:-master}"
LOCK_DIRECTORY=/tmp/dockuwiki-backup.lock

if ! mkdir "$LOCK_DIRECTORY" 2>/dev/null; then
    echo "Backup already running; skipping" >&2
    exit 0
fi
trap 'rmdir "$LOCK_DIRECTORY" 2>/dev/null || true' EXIT HUP INT TERM

cd "$REPO_PATH"
if [ ! -d .git ]; then
    echo "Backup skipped: $REPO_PATH is not a Git repository" >&2
    exit 0
fi

echo "Backing up wiki at $(date -u +%Y-%m-%dT%H:%M:%SZ)"
git add -A
if ! git diff --cached --quiet; then
    git commit -m "autocommit $(date -u +%Y-%m-%dT%H:%M:%SZ)"
fi
git pull --rebase origin "$GIT_BRANCH"
git push origin "$GIT_BRANCH"
