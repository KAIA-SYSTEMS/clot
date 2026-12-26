I=alpine:3.22
docker run -d --name $N-a -e X=1 -w /tmp $I sleep 60 >/dev/null
docker exec $N-a sh -c 'pwd; echo $X; echo err >&2; exit 4'; echo "code $?"
docker exec -e X=2 -e Y=3 -w /etc -u nobody $N-a sh -c 'pwd; echo $X$Y; id -un'
head -c 3000000 /dev/urandom > $T/in; docker exec -i $N-a cat < $T/in | cmp - $T/in && echo same
for i in 1 2 3 4 5; do docker exec $N-a echo $i > $T/$i & done; wait; cat $T/1 $T/2 $T/3 $T/4 $T/5
docker exec $N-a cat < $T/in | wc -c
docker exec -d $N-a touch /tmp/later; sleep 0.3; docker exec $N-a ls /tmp
docker exec -t $N-a tty
docker exec -it $N-a true; echo "code $?"
docker exec $N-a; echo "code $?"
docker exec $N-a sh -c 'kill -TERM $$'; echo "code $?"
