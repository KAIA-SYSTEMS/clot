#!/usr/bin/env python3
"""The same commands on Docker and on clot, taking turns; prints medians in milliseconds.

usage: benchmarks/speed.py commands|compose|traffic

Needs ./build.sh first, and the images alpine:3.22, postgres:17-alpine and redis:7-alpine in your Docker: it never pulls into
it. Everything it makes there starts with a name of its own and is removed at the end. clot gets a folder under target/."""
import atexit, os, shutil, signal, socket, statistics, subprocess, sys, tempfile, time, uuid

TOP = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
IMAGE, IMAGES = "alpine:3.22", ("alpine:3.22", "postgres:17-alpine", "redis:7-alpine")
NAME = "spd" + uuid.uuid4().hex[:6]
TMP = tempfile.mkdtemp(prefix=NAME)
os.mkdir(TMP + "/bin")
os.symlink(TOP + "/target/clot", TMP + "/bin/docker")
RUN = TOP + "/target/bench/run"
os.makedirs(RUN, exist_ok=True)
ENV = {
    "docker": dict(os.environ, PATH="/usr/bin:/bin"),
    "clot": dict(os.environ, PATH=TMP + "/bin:" + os.environ["PATH"], CLOT_ROOT=TOP + "/target/bench/root", CLOT_RUN=RUN),
}
COMPOSE = """services:
  db:
    image: postgres:17-alpine
    environment: {POSTGRES_PASSWORD: x}
    tmpfs: [/var/lib/postgresql/data]
    healthcheck: {test: [CMD, pg_isready, -h, 127.0.0.1, -U, postgres], interval: 1s, start_interval: 100ms, start_period: 30s}
  cache:
    image: redis:7-alpine
    tmpfs: [/data]
  app:
    image: alpine:3.22
    command: sleep 1000
    init: true
    depends_on: {db: {condition: service_healthy}, cache: {condition: service_started}}
"""

def call(side, *args, check=True):
    r = subprocess.run(["docker", *args], env=ENV[side], capture_output=True, text=True, cwd=TMP)
    if check and r.returncode: raise SystemExit(f"{side} {' '.join(args)}: {r.stderr}")
    return r.stdout

def timed(f):
    start = time.perf_counter()
    f()
    return (time.perf_counter() - start) * 1000

def nothing(side): pass

def bench(name, times, f, before=nothing, after=nothing):
    got = {"docker": [], "clot": []}
    for i in range(times + 1):
        for side in (("docker", "clot") if i % 2 else ("clot", "docker")):
            before(side)
            t = timed(lambda: f(side))
            after(side)
            if i: got[side].append(t)  # the first round only warms up
    docker, clot = (statistics.median(got[s]) for s in ("docker", "clot"))
    print(f"{name:34} docker {docker:8.1f}   clot {clot:8.1f}   {docker / clot:5.1f}x", flush=True)

def many(side, count):
    runs = [subprocess.Popen(["docker", "run", "--rm", "--name", f"{NAME}-m{i}", IMAGE, "true"], env=ENV[side]) for i in range(count)]
    if any([r.wait() for r in runs]): raise SystemExit(f"{side}: a run failed")

def sleeper(name): return lambda side: call(side, "run", "-d", "--init", "--name", f"{NAME}-{name}", IMAGE, "sleep", "1000")

def commands():
    bench("run --rm alpine true", 20, lambda s: call(s, "run", "--rm", "--name", f"{NAME}-r", IMAGE, "true"))
    bench("run -d with a published port", 10,
          lambda s: call(s, "run", "-d", "--init", "--name", f"{NAME}-p", "-p", "127.0.0.1::80", IMAGE, "sleep", "1000"),
          after=lambda s: call(s, "rm", "-f", f"{NAME}-p"))
    for side in ENV: sleeper("e")(side)
    bench("exec", 20, lambda s: call(s, "exec", f"{NAME}-e", "true"))
    bench("ps", 20, lambda s: call(s, "ps"))
    bench("stop", 10, lambda s: call(s, "stop", f"{NAME}-s"), before=sleeper("s"), after=lambda s: call(s, "rm", f"{NAME}-s"))
    bench("20 x run --rm at once", 5, lambda s: many(s, 20))

def compose():
    up = lambda s: call(s, "compose", "-p", NAME, "up", "-d", "--wait")
    down = lambda s: call(s, "compose", "-p", NAME, "down", "-v", "-t", "5")
    bench("compose up --wait", 5, up, after=down)
    bench("compose down", 5, down, before=up)

def receive(port, size):
    with socket.create_connection(("127.0.0.1", port)) as c:
        buffer = bytearray(1 << 20)
        while size > 0:
            n = c.recv_into(buffer)
            if not n: raise SystemExit("the stream ended early")
            size -= n

def traffic():
    for side in ENV:
        call(side, "run", "-d", "--name", f"{NAME}-n", "-p", "127.0.0.1::5000", IMAGE, "sh", "-c", "while :; do nc -l -p 5000 </dev/zero; done")
        port = int(call(side, "port", f"{NAME}-n", "5000").rsplit(":", 1)[1])
        time.sleep(0.7)
        speeds = []
        for _ in range(5):
            speeds.append(2000 / timed(lambda: receive(port, 2 << 30)))
            time.sleep(0.3)
        print(f"port to host, GiB/s    {side:7} {statistics.median(speeds):8.2f}", flush=True)
        call(side, "rm", "-f", f"{NAME}-n")
    for side in ENV:
        db = f"{NAME}-g"
        call(side, "run", "-d", "--name", db, "-e", "POSTGRES_PASSWORD=x", "--tmpfs", "/var/lib/postgresql/data", "postgres:17-alpine")
        while subprocess.run(["docker", "exec", db, "pg_isready", "-h", "127.0.0.1"], env=ENV[side], capture_output=True).returncode: time.sleep(0.2)
        call(side, "exec", db, "pgbench", "-U", "postgres", "-i", "-q", "-s", "5", "postgres")
        rates = []
        for _ in range(3):
            out = call(side, "exec", db, "pgbench", "-U", "postgres", "-c", "4", "-j", "2", "-T", "5", "postgres")
            rates.append(float(next(l for l in out.splitlines() if l.startswith("tps")).split()[2]))
        print(f"pgbench inside, tps    {side:7} {statistics.median(rates):8.0f}", flush=True)
        call(side, "rm", "-fv", db)

def clean():
    for side in ENV:
        call(side, "compose", "-p", NAME, "down", "-v", "-t", "0", check=False)
        mine = call(side, "ps", "-aq", "--filter", "name=" + NAME, check=False).split()
        if mine: call(side, "rm", "-fv", *mine, check=False)
    try: os.kill(int(open(RUN + "/holder").read().split()[0]), signal.SIGTERM)
    except (FileNotFoundError, ProcessLookupError): pass
    shutil.rmtree(TMP)

PARTS = {"commands": commands, "compose": compose, "traffic": traffic}
if len(sys.argv) != 2 or sys.argv[1] not in PARTS: raise SystemExit(__doc__)
open(TMP + "/compose.yaml", "w").write(COMPOSE)
atexit.register(clean)
for image in IMAGES:
    if call("clot", "image", "inspect", image, check=False).strip() in ("", "[]"): call("clot", "pull", "-q", image)
PARTS[sys.argv[1]]()
