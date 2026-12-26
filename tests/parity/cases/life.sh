I=alpine:3.22
F='{{.Names}} {{.State}} {{.Image}} {{.Command}} {{.Label "k"}}'
docker create --name $N-a -l k=v $I sh -c 'echo started; trap "echo bye; exit 3" TERM; while :; do sleep 0.1; done'
docker ps -a --filter name=$N --format "$F"
docker start $N-a
docker ps --filter name=$N --format "$F"
sleep 0.5
docker pause $N-a; docker ps --filter name=$N --format '{{.State}} {{.Status}}'; docker unpause $N-a
docker stop $N-a; docker wait $N-a
docker ps -a --filter name=$N --format '{{.State}} {{.Status}}'
docker start $N-a; sleep 0.3; docker restart -t 1 $N-a; sleep 0.3; docker kill -s KILL $N-a; docker wait $N-a
docker logs $N-a
docker rm $N-a
docker ps -a --filter name=$N -q
docker run -d --rm --name $N-b $I sleep 60; docker rm -f $N-b; docker ps -a --filter name=$N -q
docker run --name $N-c $I sh -c 'echo one; sleep 0.1; echo two >&2; sleep 0.1; echo three'
docker logs --tail 1 $N-c; docker logs $N-c 2>/dev/null; docker logs -t $N-c 2>&1 | sort
docker start -a $N-c
docker rm $N-c $N-none
docker run -d --name $N-d --restart on-failure:2 $I false >/dev/null; sleep 3; docker ps -a --filter name=$N-d --format '{{.Status}}'
