# clot: how it works

clot runs containers on Linux without root and without a daemon. The binary also answers to the name `docker`: the goal is that
scripts and test suites written for Docker run unchanged with it first in PATH. It is written in Blood 0.0.23 and grew from bpack.

## Processes

- **Holder:** one tiny sleeping process per `CLOT_RUN`. It owns the user namespace (0 = the user, 1..65536 = the /etc/subuid range,
  through `newuidmap`/`newgidmap`), a mount namespace and the *engine network namespace*. The first command that needs it starts it.
  Its mounts are recursive slaves of the host's, so disks mounted later show up.
- **Own systemd scope:** the holder starts through `systemd-run --user --scope -p Delegate=yes` when that works. In it are the
  cgroups `holder`, `monitors` and one per container id, for limits, `pause` (`cgroup.freeze` in `sandbox.cgroup`) and so that closing
  the terminal or agent that ran `clot` doesn't kill containers. `sandbox.fork` starts a process in `monitors`: moving one there later
  costs the kernel 10 ms. Without systemd everything stays where it was, and limits fail with a clear message.
- **Every engine command** calls `sandbox.enter`, which joins the holder's user and mount namespaces. It is then uid 0 there, so files
  in images, volumes and containers can have any owner. It stays in the host's network namespace and must be single-threaded.
- **Monitor:** one process per running container, holding an exclusive `flock` on `<container>/monitor.lock` for its whole life. A
  record that says Running without that lock is stale (crash or reboot) and reads as Exited 137. It owns the log pipes or the
  terminal, waits for process 1, calls `sandbox.finish` (clears the cgroup, reports out-of-memory kills), writes `state.json`, applies the restart policy, runs health checks and serves `attach.sock`.
- **Port forwarder:** one child of the monitor. It opens listeners in the host's network namespace *before* anything starts (so a taken
  port fails the start), then joins the engine network namespace and copies bytes to the container's address.
- **pasta:** one per holder, gives the engine network namespace outbound internet. Found as `$CLOT_PASTA`, then
  `~/.local/lib/clot/pasta`, then in PATH. It accepts any source address, so there is no address translation and no firewall. Networks are kept
  apart by routing: each bridge has its own routing table with its own subnet and the way out (or no way out, for an internal
  network). This computer's own loopback is 169.254.1.2 from inside, which is what `host-gateway` means;
  containers that don't ask for `host-gateway` have no route to it.
- **Names:** the container asks 127.0.0.11, as with Docker. Its monitor opened that socket inside the container's network namespace and
  answers from the state files: container names, hostnames, aliases and short ids on the networks they share. The rest goes to `--dns`
  or the host's servers, from the host's own namespace. A container with only internal networks gets no outside names.

- **After a reboot** nothing runs by itself: `clot boot`, which `install.sh` has systemd run, starts what Docker's daemon would,
  going by the restart policy and whether someone had stopped it (`engine.comes_back`).

Nothing else runs. With no containers, `clot` may leave only the holder and pasta.

**Locks and death:** `flock` belongs to the open file, so every child must close the monitor's lock (the container and the forwarder
included), or a dead monitor looks alive. Process 1 and the forwarder set PR_SET_PDEATHSIG to SIGKILL and then check that their parent
is still there: no monitor, no container.

## Files

    $CLOT_ROOT  (~/.local/share/clot)
      images/tags/<name>           an image under one of its names ('/' written as '%'), or under its id when it has none
             blobs/sha256/         manifests, configs and packed layers, as they came from a registry
             layers/<short>/fs     one unpacked layer, with `size`, and `unsafe` until it's flushed to disk
             layers/<short>.<uid>.<gid>/fs   the same for `keep_id`: root and that user have changed places
             cache/<key>           what one build step made
             tmp/                  work in progress; its lock (`images.hold`) keeps `sweep` away
      containers/<id>/config.json  core.Container, written once
                      state.json   core.State, replaced atomically
                      lock         held while someone changes this container (create, start, stop, remove)
                      monitor.lock held by the monitor; its text is the last exit code, which `wait` reads once it gets the lock
                      log log.1 log.2   records of "<ns> <o|e> <length>\n" and then the raw bytes; 10 MB each
                      attach.sock  how everyone talks to the monitor; the messages are in lib/monitor/stream.blood
                      upper/ work/ overlay layers; hosts hostname resolv.conf
      names/<name>                 holds the id; `core.lock_names` makes names unique
      volumes/<name>/volume.json, _data/
      networks/<name>
    $CLOT_RUN   (/run/user/<uid>/clot)   holder pid file, sockets, locks
      net/<network>/<ip>           a leased address: created with O_EXCL, holds the container id. Gone after a reboot, like the bridges

`CLOT_ROOT` and `CLOT_RUN` give a fully separate engine. Every test uses its own pair.

## Starting a container (monitor.launch)

1. Take the container lock; `sandbox.fork` the monitor, which takes `monitor.lock` and calls `setsid`.
2. `net.listen` opens the published ports. `net.write_files` writes hosts, hostname and resolv.conf.
3. `sandbox.start` forks process 1 into new mount, pid, net, ipc and uts namespaces (`host`/`none`/`container:` change the net part), and
   builds the root: overlay of `Container.root` and `upper`, volumes, binds, tmpfs, /proc, /sys, /dev, then `pivot_root`.
4. `net.attach` puts a veth pair between the container and each bridge and returns the addresses.
5. `sandbox.release` opens the gate. Process 1 drops capabilities, sets no_new_privs and seccomp, changes user and runs the command.
   A CLOEXEC pipe reports an exec failure as 126 or 127.
6. The monitor writes Running, tells the launcher, and forks the port forwarder.

With `network_mode` host, sysfs can't be mounted (the user namespace doesn't own that network); bind the host's /sys read-only instead.

`core.lock_container` is the container lock. Hold it around `monitor.launch`, `monitor.run` (until its `started` callback) and
`monitor.destroy`; never around `monitor.stop` or `wait`. With `auto_remove` the monitor takes that lock itself to call `monitor.destroy`,
and only then lets go of `monitor.lock`, so `docker run --rm` and `stop` return once the container is really gone.

`stop`, `kill` and `pause` are requests to the monitor, the parent of process 1, so a signal can't hit a process that inherited the number.
Only the monitor writes `state.json`; if the disk refuses it, it tries again each second.

`stop` sends the signal and the seconds to wait in one request, and the monitor keeps that deadline itself (`kill_at`). So a `docker stop`
that is killed halfway still ends the container. A signal that ends a container ends its restarts too, also between two of them.

Each running container has a keeper, a tiny child of the monitor. When the monitor lets go of a pipe or dies, the keeper kills the container
(the kernel's "die with the parent" stops working when a program changes user). It also holds the last reference to the mounts, because
unmounting an overlay flushes its whole disk, up to a second, and this way nobody waits. `--rm` containers mount with `volatile`, which skips
the flush. If the holder dies, every monitor ends its container: the next command starts a new holder, with other namespaces.

A removal that was interrupted leaves `containers/.gone-<id>`, and a creation a folder without `config.json`. `monitor.tidy` clears both up,
except those whose lock someone holds. `create` calls it.

A process whose user is the caller's own number (`-u "$(id -u):$(id -g)"`), in a container with folders of the host and an
image that has no such user, gets a user namespace in which that number and 0 have changed places. It then owns the host's
files, as with Docker. The price: the image's root-owned files look like its own too. An image that does have a user 1000
(node, bun) keeps it apart from the caller, so there such a user can't write to the host's folders; root in the container can.

`--userns=keep-id` (`Container.keep_id`) says it outright: this user in the container is the caller. Such a container gets a user namespace
of its own, in which that number and 0 have changed places, and which owns all its other namespaces. Process 1 waits at its gate until the
monitor has written the map. Since the image's files are owned by numbers on the disk, the container runs from a copy of each layer in which
the owners have changed places too (`images.root_for`), made once. Only root of the whole computer could have the kernel do that without a
copy. `exec` joins that user namespace. What `docker cp` puts there goes through `sandbox.on_disk`. A user namespace has no rights over a network
that was there before, so with `--network container:` a helper joins that first and then starts process 1 (`clone_beside`).

`--network pasta:…` is an ordinary place on the default bridge. With `--host-lo-to-ns-lo` the port forwarder joins the container's own network
and connects to 127.0.0.1 there (`ports_to_loopback`), for programs that listen on nothing else.

`--cgroup-parent x.slice`: the monitor asks systemd for a scope of its own in that slice, and the container's cgroup lies in there. The file
`cgroup` in the container's folder says where. The scope ends with the monitor.

A volume in memory (`Volume.tmpfs`) is a tmpfs mounted at its `_data` in the holder's mount namespace, by whoever needs it first.

Health checks run exactly when Docker runs them. Looking earlier was tried: PostgreSQL's setup phase then counts as ready.

## Creating and removing a container

`config.json` is what makes a container exist: `create` writes it last, in one step, and `destroy` hides the folder first. Everything else
without it is a leftover. `create`:

1. Hold the images (`images.hold`) until the end. Find the image and merge its config.
2. Make the container's folder and hold its lock. Create its volumes. A new, empty volume (named or not) is filled now from the image's
   folder at that path, that folder's own owner and mode included, like Docker's; a file lock on the volume makes that happen once, and the
   mark `half-filled` makes the next container do it again if this one was killed halfway.
   `sandbox.open_root(p, c, false)` in a forked child shows the image's files.
3. With `core.lock_names` held: refuse a name whose id has a `config.json`, write `state.json`, the name, and then `config.json`.

Locks are taken in this order: images, container, volumes, names. Any number of `create`s share the lock of the volumes; removing a volume
takes it alone, so a volume can't disappear between being found and being used. Never wait for a container to end while holding any of them.
`rm -f` takes the container's lock, reads again whether it runs, and if so lets go, stops it and starts over.

## Building

Our own builder in `lib/images`; bpack gives the Dockerfile parser (`bpack.instructions`, heredocs). A step runs as a container without a
`config.json`, so nobody sees it, with `sandbox.start`, `release` and `finish`. Its `upper` folder, whose whiteouts and opaque marks are
already the ones `layers/` uses, becomes the new layer by a rename. No tar is made. So a layer built here has an id of its own
(`core.new_id`) where a pulled one has its diff id, and `Record.blobs` doesn't list it; `save` packs it (`archive.blood`), and only then is
  there a digest. So the image has another id in the archive.

- Before the rename: every process of the step is gone, the mounts are released, and what only the mounts needed (empty /proc, /sys, /dev,
  /etc/hosts and the like, places of secrets and caches) is taken out again. Then the same `unsafe` mark and flush as for pulled layers.
- The cache key covers all a step can see: the parent layers, the instruction with its heredocs, env, user, folder, shell, platform, the build
  args in scope, and the content, mode and owner of what is copied or bound. Secrets count by id only, never by value.
- One lock per key, and look again once you have it: parallel builds do a step once.
- `sweep` keeps what `cache/` names, and does nothing if it can't read one of the records. Cache mounts live outside `tmp/`. A prune leaves
  a cache that a build is using.
- Files can change while they are copied. COPY notes each file's inode and time of change when it makes the sum, looks again after copying,
  and starts over if they differ, five times at most. Else the cache would keep the wrong content under that sum. A bind mount of the
  context is a copy made the same way, without what `.dockerignore` leaves out.
- Each step has a keeper (`sandbox.guard`), like a container: a build that is killed leaves no step running. The build's private folder,
  with its secrets, is locked while the build lives; the next build deletes the ones nobody holds.
- `ADD` looks into a file to see whether it's an archive. What `unpack.blood` does for layers it does there too, except that `.wh.` names mean
  nothing. `load` unpacks the whole archive that way first, and then each layer in it as if it had been pulled.
- `--output type=local` makes no image. A step has the network of the host.

## Compose

Labels are Docker's (`com.docker.compose.project`, `.service`, `.container-number`, `.oneoff`, `.config-hash`, `.project.working_dir`,
`.project.config_files`, `.volume`, `.network`). A container is recreated when the service's hash or its image's id changed. `up` with
service names touches only those and what they depend on. Work in parallel is done in forked children, since entering the sandbox needs
a process with one thread.

## Rules

- **Security defaults are Docker's:** its default capability set, its seccomp profile, no_new_privs when asked, masked and read-only /proc
  paths. Never leak a descriptor into a container. Open paths inside a container root with `openat2` and `RESOLVE_IN_ROOT`: a container
  can swap a symlink at any time. `core.open_in` does it, with the retry the kernel asks for.
- **Output is an interface.** Names, ids, messages, exit codes and stdout/stderr choice match Docker's; `tests/parity` runs the same script on
  both and compares. A `docker` command or flag clot doesn't support fails with its name. It never ignores one silently.
- **Published ports** follow the Compose file or flag exactly, like Docker, including 0.0.0.0.
- **clot's own binary** is reachable from a container as /proc/<pid>/exe until the container's command replaces it, and for good with `--init`.
  Those processes keep capabilities the container lacks, so it can't open that file. Containers with SYS_PTRACE or `--privileged` can, and
  container root is the user, so installing clot turns on fs-verity for the binary (btrfs and ext4), which makes its bytes unchangeable.
- **Records aren't flushed** to disk one by one (2 ms each). Losing power can lose the last seconds of records, never damage an older one.
- **What stays has its own name.** Holder, monitors and `--init` overwrite the command line they were forked with (`core.be_called`): a
  `pkill -f` meant for a test's browser killed the monitor with it, and anybody could read `-e PASSWORD=` there.
- **Records first:** a crash at any line must leave something `rm -f` can clean.
- All C functions are in `lib/core/sys.blood`. Public functions that touch the machine say `needs { core.Host }`, or `images.Host` if they reach images.
- One error type crosses packages: `core.Failed`.
- No daemon, no config file, no plugins, no Swarm.

## Packages

| Package | Job |
|---|---|
| core | records, state files, system calls |
| sandbox | holder, namespaces, mounts, process 1, exec |
| net | bridges, veth, addresses, names, pasta, published ports |
| monitor | the per-container process, logs, health, attach, exec with terminals |
| images | pull, unpack, list, tag, remove, build; wraps bpack |
| engine | create, start, remove, volumes, cp: the verbs shared by the CLI and Compose |
| tmpl | Go templates and inspect JSON |
| compose | Compose files and projects |
| apps/clot | argument parsing and output: `verbs.blood` changes things, `views.blood` only reads |
