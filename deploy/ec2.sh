#!/usr/bin/env bash
set -euo pipefail

commit="$1"
[[ "$commit" =~ ^[0-9a-f]{40}$ ]]
repo=https://github.com/ritikbhvisko123/aws-trail.git
service=aws-trail-api
backup=aws-trail-api-previous
image="aws-trail:$commit"

exec 9>/var/lock/aws-trail-deploy.lock
flock 9

branch_head=$(git ls-remote --exit-code "$repo" refs/heads/master)
if [[ "${branch_head%%$'\t'*}" != "$commit" ]]; then
    echo "Skipping $commit because master has advanced."
    exit 0
fi

if [[ "$(docker inspect --format '{{.Config.Image}} {{.State.Running}}' "$service" 2>/dev/null)" == "$image true" ]] \
    && curl --fail --silent --max-time 3 http://127.0.0.1:8000/ >/dev/null; then
    echo "$commit is already running."
    exit 0
fi

source_dir=$(mktemp -d)
trap 'rm -rf -- "$source_dir"' EXIT
git -C "$source_dir" init --quiet
git -C "$source_dir" fetch --quiet --depth=1 "$repo" "$commit"
git -C "$source_dir" checkout --quiet --detach FETCH_HEAD
docker build --tag "$image" "$source_dir"

# A leftover backup may be the only working container after an interrupted deployment.
if docker container inspect "$backup" >/dev/null 2>&1; then
    echo "Found $backup. Resolve the interrupted deployment before retrying." >&2
    exit 1
fi

has_backup=false
if docker container inspect "$service" >/dev/null 2>&1; then
    docker rename "$service" "$backup"
    has_backup=true
    if ! docker stop "$backup"; then
        docker rename "$backup" "$service"
        exit 1
    fi
fi

if docker run -d --restart unless-stopped --name "$service" \
    --publish 127.0.0.1:8000:8000 "$image"; then
    for attempt in {1..20}; do
        if curl --fail --silent --max-time 2 http://127.0.0.1:8000/ >/dev/null; then
            if "$has_backup"; then docker rm "$backup"; fi
            echo "Deployed $commit."
            exit 0
        fi
        sleep 2
    done
fi

echo "New container failed the health check. Restoring the previous container if available." >&2
if docker container inspect "$service" >/dev/null 2>&1; then
    docker logs --tail 20 "$service" >&2
    docker rm -f "$service"
fi
if "$has_backup"; then
    docker rename "$backup" "$service"
    docker start "$service"
fi
exit 1
