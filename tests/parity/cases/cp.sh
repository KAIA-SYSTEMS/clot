I=alpine:3.22
docker run -d --name $N-a $I sleep 60 >/dev/null
mkdir -p $T/d/sub; echo a > $T/d/f; echo b > $T/d/sub/g; ln -s f $T/d/l; chmod 750 $T/d/sub
docker cp -q $T/d $N-a:/tmp; docker cp -q $T/d $N-a:/new; docker cp -q $T/d/. $N-a:/opt; docker cp -q $T/d/f $N-a:/tmp/named
docker exec $N-a sh -c 'cd /tmp; find . | sort; ls /new /opt; cat named; stat -c "%u:%g %a" d/sub; readlink d/l'
docker cp -q $N-a:/etc/alpine-release $T/r; cat $T/r; docker cp -q $N-a:/tmp/d $T/back; ls $T/back; docker cp -q $N-a:/tmp/d $T/back; ls $T/back
docker cp -q $N-a:/none $T; echo "code $?"
docker cp -q $T/none $N-a:/; echo "code $?"
docker cp -q $T/f $N-a:/no/such/; echo "code $?"
docker cp $T/d $T/e; echo "code $?"
docker stop -t 0 $N-a >/dev/null; docker cp -q $T/d/f $N-a:/late; docker cp -q $N-a:/late $T/late; cat $T/late
docker diff $N-a | grep -v /root | sort | head -5
