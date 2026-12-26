#!/usr/bin/env python3
"""Runs the same scripts on Docker and on clot and compares what they print.

usage: tests/parity/run.py [-v] [--write] [name ...]

Each file in cases/ is a shell script. `$N` starts every name it makes, and nothing else may be touched: Docker here is the
one the user works with. Containers, networks and volumes whose names start with `$N` are removed at the end.
A script says `# only: clot` when Docker's side isn't run; then its expected output is beside it in <name>.out, which --write
makes anew from what clot prints. Read it before you keep it."""
import concurrent.futures, difflib, os, re, subprocess, sys, tempfile, uuid

HERE = os.path.dirname(os.path.abspath(__file__))
TOP = os.path.dirname(os.path.dirname(HERE))
CLOT = os.path.join(TOP, "target/clot")
ROOT = os.environ.get("CLOT_ROOT", os.path.join(TOP, "target/parity/root"))
RUN = os.environ.get("CLOT_RUN", os.path.join(TOP, "target/parity/run"))

def clean(text, names):
    """Takes out what differs from run to run."""
    for n in names: text = text.replace(n, "N")
    text = re.sub(r"\b[0-9a-f]{64}\b", "ID64", text)
    text = re.sub(r"\b[0-9a-f]{12}\b", "ID12", text)
    text = re.sub(r"\d{4}-\d\d-\d\d[T ]\d\d:\d\d:\d\d(\.\d+)?(Z| [-+]\d{4} \S+)?", "TIME", text)
    text = re.sub(r"\b[a-z]+_[a-z]+\d?\b(?=\s*$)", "NAME", text, flags=re.M)
    text = re.sub(r":(3[2-9]|[4-6]\d)\d{3}\b", ":PORT", text)
    # Told apart on purpose: Docker names each of its programs in an error, and repeats a command's usage.
    text = text.replace("failed to create task for container: failed to create shim task: OCI runtime create failed: runc create failed: unable to start container process: error during container init: ", "")
    text = re.sub(r"^(Usage: .*\n\n|exit status 1\n)", "", text, flags=re.M)
    text = re.sub(r"Less than a second|\d+ seconds?\b", "TIMES", text)
    return "\n".join(re.sub(r" +", " ", l).rstrip() for l in text.splitlines())

def play(script, clot):
    name = "par" + uuid.uuid4().hex[:8]
    with tempfile.TemporaryDirectory(prefix="parity") as dir:
        env = dict(os.environ, N=name, T=dir)
        if clot:
            os.makedirs(dir + "/bin")
            os.symlink(CLOT, dir + "/bin/docker")
            env.update(PATH=dir + "/bin:" + env["PATH"], CLOT_ROOT=ROOT, CLOT_RUN=RUN)
        else:
            # Never pull into the user's Docker: a missing image is an error to see.
            env["PATH"] = "/usr/bin:/bin"
        def docker(*a): return subprocess.run(["docker", *a], env=env, capture_output=True, text=True).stdout.split()
        try:
            r = subprocess.run(["bash", script], env=env, cwd=dir, capture_output=True, text=True, timeout=120, errors="replace")
            out = f"{r.stdout}--- stderr\n{r.stderr}--- exit {r.returncode}"
        except subprocess.TimeoutExpired as e:
            out = f"TIMED OUT\n{(e.stdout or b'').decode()}\n{(e.stderr or b'').decode()}"
        finally:
            mine = docker("ps", "-aq", "--filter", "name=" + name)
            if mine: docker("rm", "-fv", *mine)
            for kind in ("network", "volume"):
                mine = docker(kind, "ls", "-q", "--filter", "name=" + name)
                if mine: docker(kind, "rm", *mine)
        return clean(out, [dir, name])

def case(name):
    script = os.path.join(HERE, "cases", name + ".sh")
    if "# only: clot" in open(script).read():
        got = play(script, True)
        if "--write" in sys.argv: open(script[:-3] + ".out", "w").write(got + "\n")
        return name, open(script[:-3] + ".out").read().rstrip(), got
    with concurrent.futures.ThreadPoolExecutor() as two:
        a, b = two.submit(play, script, False), two.submit(play, script, True)
        return name, a.result(), b.result()

def images_missing():
    """Both sides need the images the cases name, and this must not add any to the user's Docker."""
    names = set()
    for f in os.listdir(HERE + "/cases"): names |= set(re.findall(r"^I=(\S+)", open(f"{HERE}/cases/{f}").read(), re.M))
    return [n for n in names if subprocess.run(["/usr/bin/docker", "image", "ls", "-q", n], capture_output=True).stdout == b""]

def main():
    if images_missing(): sys.exit(f"pull these into Docker first: {images_missing()}")
    verbose = "-v" in sys.argv
    names = [a for a in sys.argv[1:] if not a.startswith("-")] or sorted(f[:-3] for f in os.listdir(HERE + "/cases") if f.endswith(".sh"))
    bad = 0
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        for name, want, got in pool.map(case, names):
            same = want == got
            bad += not same
            print(("ok   " if same else "DIFF ") + name)
            if verbose and same: print(got)
            if not same: print("\n".join(difflib.unified_diff(want.splitlines(), got.splitlines(), "docker", "clot", lineterm="", n=1)))
    print(f"{len(names) - bad} of {len(names)} the same")
    sys.exit(bad > 0)

main()
