# only: clot (a build would leave its cache in the real Docker, which this must not prune)
# What the everyday build in build.sh doesn't touch. A review found each of these wrong once.
I=alpine:3.22
export BUILDKIT_PROGRESS=plain
build() { timeout 20 docker build "$@" >/dev/null 2>../err; echo "code $?"; }
cached() { grep -c CACHED ../err; }
mkdir -p ctx/sub ctx/big; cd ctx
echo one-$N > sub/file; echo hidden-$N > sub/ignored; ln -s sub alias
echo 'sub/ignored' > .dockerignore

echo "--- what .dockerignore leaves out stays out, behind a link and in a mount too"
cat > Dockerfile <<'E'
FROM alpine:3.22
COPY alias /copied
RUN --mount=type=bind,target=/ctx ls -A /ctx /ctx/sub > /seen
RUN --mount=type=bind,source=alias,target=/ctx cat /ctx/file >> /seen
CMD ["sh", "-c", "ls -A /copied; cat /seen"]
E
build -t $N-a .; docker run --rm $N-a
echo hidden-again > sub/ignored; build -t $N-a .; cached
echo two >> sub/file; build -t $N-a .; cached; docker run --rm $N-a | tail -2

echo "--- a file that changes during the build doesn't end up under another one's sum"
cat > Slow <<'E'
FROM alpine:3.22
COPY big /big
CMD ["cat", "/big/file"]
E
cat > ../hold.py <<'E'
# Holds the locks of all build steps for a second, so that the build waits between looking at the files and copying them.
import fcntl, os, resource, time
resource.setrlimit(resource.RLIMIT_NOFILE, (8192, resource.getrlimit(resource.RLIMIT_NOFILE)[1]))
dir = os.environ["CLOT_RUN"] + "/steps"
os.makedirs(dir, exist_ok=True)
held = [open(f"{dir}/{i:03x}", "a") for i in range(4096)]
for f in held: fcntl.flock(f, fcntl.LOCK_EX)
open("../held", "w").close()
time.sleep(1)
E
echo original-$N > big/file
python3 ../hold.py & until test -e ../held; do sleep 0.05; done
build -f Slow -t $N-b . & sleep 0.5; echo changed > big/file; wait
docker run --rm $N-b
echo original-$N > big/file; build -f Slow -t $N-b .; docker run --rm $N-b

echo "--- files to a folder make no image"
printf "FROM scratch\nCOPY sub /sub\n" > Files
build -f Files -t $N-a --output type=local,dest=../out .; ls ../out/sub; docker image inspect -f '{{.Config.Cmd}}' $N-a | cut -c1-8

echo "--- one stage without the cache"
cat > Two <<'E'
FROM alpine:3.22 AS old
RUN echo old > /old
FROM alpine:3.22 AS new
RUN cat /proc/sys/kernel/random/uuid > /new
FROM scratch
COPY --from=old /old /
COPY --from=new /new /
E
build -f Two -t $N-c .; build -f Two -t $N-c .; cached; build -f Two -t $N-c --no-cache-filter new .; cached

echo "--- a WORKDIR is there without a RUN"
printf "FROM $I AS a\nWORKDIR /made/$N/here\nFROM $I\nCOPY --from=a /made /copied\nWORKDIR /etc\nCMD find /copied\n" > Dir
build -f Dir -t $N-c .; docker run --rm $N-c; docker run --rm -w / $N-c stat -c '%n %U %a' /copied/$N/here

echo "--- stages that wait for themselves, and one lock taken twice"
printf "FROM scratch AS a\nCOPY --from=a /x /x\n" > Circle; build -f Circle .; grep -o 'circular.*' ../err
printf "ARG S=a\nFROM $I AS a\nFROM $I\nARG S=a\nCOPY --from=\$S /etc/motd /\n" > Name; build -f Name .
cat > Locks <<'E'
FROM alpine:3.22
RUN --mount=type=cache,id=parity-lock,sharing=locked,target=/a --mount=type=cache,id=parity-lock,sharing=locked,target=/b touch /a/x && ls /b
E
build -f Locks .

echo "--- a build that is stopped leaves neither its secret nor its processes"
S=47.$$
cat > Stop <<E
FROM alpine:3.22
USER nobody
RUN --mount=type=secret,id=word sleep $S
E
echo very-secret > ../word
docker build -f Stop --secret id=word,src=../word . >/dev/null 2>&1 & pid=$!
sleep 1; pgrep -cf "sleep $S"; ls -d $CLOT_RUN/build-* | wc -l
kill $pid; wait $pid; echo "code $?"; sleep 0.3; pgrep -cf "sleep $S"; ls -d $CLOT_RUN/build-* 2>/dev/null | wc -l
docker build -f Stop --secret id=word,src=../word . >/dev/null 2>&1 & pid=$!
sleep 1; { kill -9 $pid; wait $pid; } 2>/dev/null; sleep 0.3; pgrep -cf "sleep $S"
build -f Files . ; ls -d $CLOT_RUN/build-* 2>/dev/null | wc -l

echo "--- what prune is asked to keep"
docker create --name $N-keep --label keep=$N $I true >/dev/null; docker create --name $N-go --label go=$N $I true >/dev/null
docker network create --label keep=$N $N-net >/dev/null
docker network prune -f --filter label!=keep=$N >/dev/null; docker network ls -q --filter name=$N | wc -l
docker builder prune -f --filter type=source.local; echo "code $?"
docker builder prune -f --max-used-space 1gb 2>/dev/null; echo "code $?"
docker system prune -f --filter nonsense=1; echo "code $?"
docker ps -a --filter name=$N --format '{{.Names}}' | sort
docker image rm $N-a $N-b $N-c >/dev/null
