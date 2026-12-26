# only: clot (a prune would take the user's own things, and the engine dies here)
export CLOT_ROOT=$T/root CLOT_RUN=$T/run
I=alpine:3.22
t() { echo "\$ $*"; "$@" </dev/null 2>&1; echo "code $?"; }
write() { echo "head -c $1 /dev/zero > $2"; }
docker pull -q $I
docker run -d --name keep -v kept:/d $I sh -c "$(write 3000000 /d/x); exec sleep 100" >/dev/null
docker run --name gone $I sh -c "$(write 2000000 /x)"
docker run --name gone2 -v /anon $I sh -c "$(write 1000000 /anon/x)"
docker network create lonely >/dev/null; docker volume create unused >/dev/null
printf "FROM $I\nRUN --mount=type=cache,target=/c $(write 500000 /c/x); $(write 700000 /y)\n" | docker build -q -t built -
t docker system df --format '{{.Type}}: {{.TotalCount}} {{.Active}} {{.Size}} {{.Reclaimable}}'
t docker container prune
t docker container prune -f --filter until=1h
t docker container prune -f
t docker container prune -f
t docker network prune -f
t docker volume prune -f
t docker volume prune -af
t docker image prune -f
t docker image prune -af
t docker builder prune -f
docker rm -f keep >/dev/null
docker pull -q $I
t docker system prune -af --volumes
t docker volume ls -q
t docker container prune --volumes

echo "--- nothing that stays has the command line of who started it, and COPY from an image leaves no folder"
docker pull -q $I
printf "FROM $I\nCOPY --from=$I /etc/hostname /x\n" | docker build -q - >/dev/null; ls $CLOT_ROOT/containers | wc -l
docker run -d --init --name quiet -e SECRET=$N-hush $I sleep 100 >/dev/null
docker exec quiet sh -c 'echo ${SECRET#*-}; tr "\0" " " </proc/1/cmdline'; echo
pgrep -f "SECRET=$N-hush" | wc -l; docker rm -f quiet >/dev/null

echo "--- the engine dies, and the next command starts another"
docker pull -q $I
for i in 1 2 3 4 5; do kill $(cut -d' ' -f1 $CLOT_RUN/holder); docker run --rm $I ip route | grep -c default; done
kill $(cut -d' ' -f1 $CLOT_RUN/holder)
