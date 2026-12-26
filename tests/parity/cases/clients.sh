# What happens to a container when the command that asked for something is killed, and to restarts when someone interferes.
I=alpine:3.22
state() { docker ps -a --filter name=$N-$1 --format '{{.Names}} {{.State}} {{.Status}}'; }
# Without the shell's own word about it.
end() { { kill -9 $1; wait $1; } 2>/dev/null; }
mkfifo $T/keys; sleep 20 > $T/keys & holds=$!
docker run -i --name $N-input $I sh -c 'cat; echo end of input' < $T/keys & client=$!
sleep 1; end $client; sleep 0.7; state input; docker logs $N-input; kill $holds
docker run -d --name $N-deaf $I sh -c 'trap "" TERM; while :; do sleep 0.1; done' >/dev/null
docker stop -t 2 $N-deaf & client=$!
sleep 0.5; end $client; state deaf; sleep 3; state deaf
docker run -d --name $N-back --restart always --stop-signal TERM $I sh -c 'trap "exit 4" HUP; while :; do sleep 0.1; done' >/dev/null
sleep 0.5; docker kill -s HUP $N-back; sleep 1.5; state back; docker kill $N-back; sleep 1; state back
docker run -d --name $N-loop --restart always $I false >/dev/null
sleep 2.5; docker kill $N-loop; sleep 2; state loop
