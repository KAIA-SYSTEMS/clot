# only: clot (`load` would put images into the user's Docker; save needs no pull, so its archive is read here)
I=alpine:3.22
docker pull -q $I >/dev/null
t() { echo "\$ $*"; docker "$@" </dev/null 2>&1; echo "code $?"; }
cat > check.py <<'P'
import hashlib, json, sys, tarfile
# What another engine would check: every layer matches the config, which matches its name.
t = tarfile.open(sys.argv[1])
read = lambda n: t.extractfile(n).read()
for i in json.loads(read("manifest.json")):
    raw = read(i["Config"]); config = json.loads(raw)
    assert hashlib.sha256(raw).hexdigest() + ".json" == i["Config"]
    print(i["RepoTags"], len(i["Layers"]), "layers")
    for name, diff in zip(i["Layers"], config["rootfs"]["diff_ids"], strict=True):
        data = read(name)
        assert hashlib.sha256(data).hexdigest() + ".tar" == name
        if data[:2] == b"\x1f\x8b": import gzip; data = gzip.decompress(data)
        assert "sha256:" + hashlib.sha256(data).hexdigest() == diff
        if "-v" in sys.argv:
            import io
            for m in tarfile.open(fileobj=io.BytesIO(data)):
                if m.name.startswith("w"): print(" ", m.name, m.type.decode(), oct(m.mode), m.uid, m.gid, m.size, m.linkname, sorted(m.pax_headers))
P
mkdir ctx; cat > ctx/Dockerfile <<F
FROM $I
RUN apk add -q libcap-setcap 2>/dev/null; mkdir -p /w/old /w/gone && echo a > /w/old/a && echo b > /w/gone/b && echo c > /w/c
RUN rm -r /w/gone /w/c && rm -r /w/old && mkdir /w/old && echo new > /w/old/new && ln /w/old/new /w/hard && ln -s old/new /w/soft && mkfifo /w/pipe && cp /bin/busybox /w/cap && setcap cap_net_raw+ep /w/cap && chown 7:8 /w/old && chmod 4750 /w/hard
F
docker build -q -t $N-i ctx >/dev/null
look='cd /w; for f in $(find . | sort); do stat -c "%n %F %a %u:%g" $f; done; stat -c %h hard; readlink soft; cat old/new'
echo "--- save"
docker run --rm $N-i sh -c "$look" > before; cat before
docker save $N-i $I > two.tar; python3 -I check.py two.tar -v
docker save -o one.tar $N-i; python3 -I check.py one.tar
t save $N-none
echo "--- load"
main=$CLOT_ROOT; mainrun=$CLOT_RUN
export CLOT_ROOT=$T/root CLOT_RUN=$T/run
docker load < two.tar
docker run --rm $N-i sh -c "$look" | diff before - && echo same files
docker run --rm $I true && echo runs
docker save $N-i > again.tar; cmp <(python3 -I check.py one.tar -v) <(python3 -I check.py again.tar -v) && echo the same archive
docker load -q < again.tar
gzip -c two.tar | docker load -q
docker tag $I localhost/$N-x; docker rmi -f localhost/$N-x
docker images --format '{{.Repository}}:{{.Tag}}' | sort
docker save $(docker images -q --no-trunc $I) | docker load -q
echo nonsense | docker load; tar -cf - check.py | docker load
head -c 3000000 two.tar | docker load
# Its files belong to several users.
docker unshare rm -rf $T/root
kill $(cut -d' ' -f1 $CLOT_RUN/holder)
export CLOT_ROOT=$main CLOT_RUN=$mainrun

echo "--- ADD"
mkdir -p in/etc in/dir; echo hello > in/dir/f; echo x > in/.wh.x; ln -s f in/dir/l; tar --owner=5 --group=6 --numeric-owner -C in -czf ctx/a.tar.gz .
tar --owner=5 --group=6 --numeric-owner -C in -cf ctx/plain dir; gzip -c check.py > ctx/check.gz; tar -C in -cJf ctx/a.tar.xz dir; tar -C in -c .wh.x | zstd -q -o ctx/z.tar.zst
b() { printf "FROM $I\n$1\nRUN cd /x && for f in \$(find . | sort); do stat -c '%%n %%F %%a %%u:%%g' \$f; done\n" | docker build --progress plain --no-cache -f - ctx 2>&1 | sed '1,/RUN cd/d;/^exporting/d;/ DONE /d'; }
b "ADD a.tar.gz /x/"
b "ADD --chown=9:9 plain /x/deep"
b "ADD plain check.gz z.tar.zst /x/"
b "COPY a.tar.gz /x/"
printf "FROM $I\nADD a.tar.xz /x/\n" | docker build -q -f - ctx
docker rmi -f $N-i >/dev/null
