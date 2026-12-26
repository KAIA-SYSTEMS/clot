# clot

Docker's commands without Docker: no daemon and no root. One small binary runs containers, Compose projects and image builds
on Linux. It is written in [Blood](https://github.com/anomalyco/blood) and grew from [bpack](https://github.com/anomalyco/bpack)
by Anomaly, whose Dockerfile parser and image code it still uses.

Put it first in PATH under the name `docker`, and scripts that call `docker` and `docker compose` run unchanged. Under the name
`podman` it does the same for scripts written for rootless Podman.

**Unaudited, and made purely for fun and tests.** Nobody has reviewed its security. It runs the test suites it was built for, on
x86-64 Linux. Don't use it in production, for programs you don't trust, or for data you have no copy of.

## Speed

| | Docker | clot | |
|---|---:|---:|---:|
| `run --rm alpine true` | 192 ms | 9.4 ms | 20x |
| `run -d -p …` | 113 ms | 8.7 ms | 13x |
| `exec` | 40 ms | 2.0 ms | 20x |
| `stop` | 87 ms | 1.7 ms | 51x |
| 20 × `run --rm` at once | 1,213 ms | 102 ms | 12x |
| `compose down` | 369 ms | 64 ms | 5.7x |
| `compose up --wait` | 1.93 s | 1.29 s | 1.5x |
| pgbench inside a container | 19.6k tps | 21.3k tps | about equal |

Medians, same images, taking turns on one Ryzen 9 7900X with Docker 29.10.2. The Compose project is Postgres, Redis and an app.
`benchmarks/speed.py` measures it on your computer.

What runs inside a container isn't faster: it's the same kernel. The time saved is Docker's own work around it. Part of it is a
choice: clot doesn't force each small record to disk, so losing power can lose the last seconds of them.

## Install

Needs x86-64 Linux with cgroups v2 and systemd, `newuidmap` (package `shadow` or `uidmap`), `pasta` (package `passt`) and Blood 0.0.23.

```sh
./install.sh             # ~/.local/bin/clot, and a systemd unit that brings containers back after a reboot
./install.sh --docker    # the same, and `docker` means clot for this user
./install.sh --podman    # the same, and `podman` means clot for this user
./install.sh --remove    # undo; containers and images stay
```

On Ubuntu 24.04 two things are in the way:

- Its `pasta` is too old; clot needs one from August 2024 or later. This puts one where clot looks first:
  ```sh
  git clone https://passt.top/passt && make -C passt pasta && install -D passt/pasta ~/.local/lib/clot/pasta
  ```
- It doesn't let programs without root make namespaces. `sudo sysctl kernel.apparmor_restrict_unprivileged_userns=0` allows that,
  for every program and until the next restart.

Images live in `~/.local/share/clot` (`CLOT_ROOT`). clot can't see Docker's own containers, images and volumes, and doesn't
touch them; both can run side by side.

## What it does

- Containers: `run`, `create`, `start`, `stop`, `restart`, `kill`, `pause`, `exec`, `attach`, `logs`, `cp`, `ps`, `inspect`,
  `top`, `stats`, `port`, `wait`, `rename`, `rm`; health checks, restart policies, limits, published ports.
- Compose: `up`, `run`, `down`, `ps`, `logs`, `exec` and the rest; variables, several files, profiles, `--wait`.
- Images: `pull`, `build` (stages in parallel, cache by content, secrets, cache mounts, heredocs), `tag`, `rmi`, `save`, `load`, prunes,
  `system df`.
- Networks and volumes, with names looked up at 127.0.0.11 as with Docker. Volumes in memory (`--opt type=tmpfs`).
- From Podman: `--userns=keep-id`, `--network pasta:…`, `container exists`, `image exists`, `rm --depend`, `rm -t`, `unshare`.

## Where it differs from Docker

- What isn't supported fails and says so by name. The main ones: `push`, `login`, `history`, the socket API, Swarm,
  `extends` and `include` in Compose files, `ADD` of URLs and of archives packed with xz or bzip2.
- Root in a container is you on the host, not root. Files a container writes to your folders as root are yours.
- A user 1000 that an image defines itself (node, bun) can't write to your folders. `-u "$(id -u):$(id -g)"` works for images
  without such a user, and `--userns=keep-id:uid=1000,gid=1000` for those with one. That one copies the image once with other owners.
- An image that was built here gets another id when it's saved and loaded: only then does it get real digests.
- A volume in memory keeps its files until it's removed or the computer restarts, also while no container uses it.
- Build steps use the host's network.

## Work on it

`docs/DESIGN.md` says how it works, `docs/CALLERS.md` what has to work, `AGENTS.md` how to build and test. `tests/parity` runs the
same scripts on Docker and on clot and compares what they print.

## License

MIT, see [LICENSE](LICENSE). [NOTICE](NOTICE) names what comes from others. clot isn't made or endorsed by Docker, Inc.
