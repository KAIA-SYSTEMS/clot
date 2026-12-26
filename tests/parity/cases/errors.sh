I=alpine:3.22
t() { echo "\$ $*" | tee /dev/stderr; "$@"; echo "code $?"; }
t docker run --rm --bogus $I
t docker rm $N-none
t docker rm -f $N-none
t docker start $N-none
t docker stop $N-none
t docker logs $N-none
t docker exec $N-none true
t docker wait $N-none
t docker port $N-none
t docker kill $N-none
t docker network rm $N-none
t docker volume rm $N-none
t docker cp $N-none:/x .
t docker run --rm --network $N-none $I true
t docker run --rm -v relative/path:/x:bogus $I true
t docker run --rm -v $N-r:relative $I ls -d /relative
t docker run --rm --restart always --rm $I true
t docker run --rm --name "bad name" $I true
t docker run -d --name $N-x $I sleep 60 >/dev/null
t docker run -d --name $N-x $I sleep 60
t docker rm $N-x
t docker exec $N-x nosuch
t docker exec -w /nowhere $N-x pwd
t docker port $N-x 80
t docker rename $N-x $N-y
t docker stop -t 0 $N-y
t docker exec $N-y true
t docker kill $N-y
t docker rm $N-y
