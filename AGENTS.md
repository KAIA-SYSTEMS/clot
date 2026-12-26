# Working on clot

Read `docs/DESIGN.md` first, and `docs/CALLERS.md` for what has to work. Then `blood guide list`; the topics language, effects,
ownership, ffi, std and traps are worth your time. Blood is new: don't guess syntax. Look at `lib/core`, `lib/bpack`, or Blood's
own packages in `pkg/` (`./build.sh --deps-only` fetches them).

- Build with `./build.sh`, check with `blood --no-color check --all-errors lib/yours`, test with `blood --no-color test lib/yours`.
- The sandbox tests run real containers: `tests/rootfs.sh` once (Alpine in `target/rootfs`). A test program has threads, so fork
  first and call `sandbox.enter` in the child, as `lib/sandbox/sandbox_tests.blood` does.
- `tests/parity/run.py` runs the same scripts on Docker and on clot and compares what they print. Behaviour a user can see gets
  a case there. It uses your real Docker, touches only names of its own and never pulls into it.
- Set `CLOT_ROOT` and `CLOT_RUN` to folders under `target/` for every run, so your own containers are left alone. Stop your
  holder when you finish: its pid is the first word of `$CLOT_RUN/holder`.
- Tests sit beside the code, for behaviour that can break. Never weaken a test to pass it.
- Simple code: small functions, plain names, no layers "for later", no compatibility shims. Comments say why, not what.
- All C functions are in `lib/core/sys.blood`, with their symbols in its `package.blood`.
