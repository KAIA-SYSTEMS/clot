# What must work unchanged

What real projects call, collected from the scripts and test suites clot was built for. When in doubt about what to build first
or how exact to be, this list decides.

## Commands

- `run -d -p 127.0.0.1::5432`: only the id on stdout, image entrypoint with other arguments, `port` right after
- `run --rm`, then `rm -f` on it all the same
- `ps --filter label=... --format` with `.Ports` and `.Label "x"`
- `exec` and `exec -i` with binary data, several at once, end of input, stderr apart from stdout
- `inspect` of many at once with `{{json .Config.Labels}}`, and `{{json .Labels}}` on volumes and networks; filters on a label
  being there
- `build -q -t IMAGE -` with the Dockerfile on stdin and no context
- `buildx build --target web --output type=local,...` and `--load`

## Compose

- Profiles, chosen services, names like `<project>-<service>-1`, `up` again for other services of the same project
- `stop`, of chosen services too, keeping volumes
- `${VAR:?message}`, `${VAR:-default}`, `$$`
- Images by digest, services found by name, read-only bind mounts of relative files, YAML lists over several lines
- `build` together with `image`, restart policy, command as text and as list, CMD and CMD-SHELL health checks
- `--project-directory`, `--env-file`, `-f`, `-p`, and which environment wins
- `ps -aq SERVICE`, `ps -q SERVICE`, `down -v --remove-orphans`
- Project `name` in the file, volumes with a `name` of their own

## Dockerfiles

- Several COPY sources; a quoted heredoc RUN with a cache and a secret mount (bare `required`), shell traps, a link that must
  survive
- `FROM base` more than once, `--chown=user:group` looked up in the target image, several sources with `--from`
- `FROM scratch`, ARG declared again in a stage, ENV and LABEL expansion, args a RUN reads without its text changing
- TARGETARCH and friends, `COPY --chmod`
- COPY of a folder into one that exists merges the two
- `ADD` of a `.tar.gz`

## Scripts written for rootless Podman

- `run -d --init --userns=keep-id:uid=2000,gid=2000 --network=pasta:--ipv4-only` with folders of the host, then
  `exec -u root NAME chown user: ...`
- `rm -f -t 1 --depend`, `container exists`
- `create`/`run` with `--network pasta:--ipv4-only,--host-lo-to-ns-lo`, `--tmpfs`, several `-p 127.0.0.1::PORT`; servers with
  `--network container:X` that listen on 127.0.0.1
- `run --rm --interactive --init --network host --userns=keep-id` with a protocol on descriptors 3 and 4
- A volume in memory shared by containers: `volume create --opt type=tmpfs --opt device=tmpfs --opt o=size=...`
- `unshare nsenter -t PID -n sysctl`, `inspect --format {{.State.Pid}}`
- `save -m -o`, `load -i`, `load -q`
- `run --cgroup-parent X.slice --network host`
- `volume ls --quiet --filter dangling=true --filter label=com.docker.volume.anonymous`

## Known not to work

A `docker` command from inside `unshare -r`. There is no daemon to ask, and the kernel lets nobody out of a user namespace.
