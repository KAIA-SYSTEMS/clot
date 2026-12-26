I=alpine:3.22
docker volume create $N-v; docker volume create --label a=b $N-w
docker run --rm -v $N-v:/data $I sh -c 'echo kept > /data/f'
docker run --rm -v $N-v:/data:ro $I sh -c 'cat /data/f; touch /data/x'; echo "code $?"
docker volume ls --filter name=$N; docker volume ls -q --filter label=a=b --filter name=$N
docker volume ls --filter name=$N --format '{{.Name}} {{.Driver}} {{.Labels}}'
docker run --rm -v $N-e:/etc $I cat /etc/alpine-release
docker run --rm -v $N-e:/x $I sh -c 'ls /x | wc -l; stat -c "%a %u:%g" /x/shadow'
docker run --rm -v $N-n:/etc:nocopy $I sh -c 'ls /etc | grep -v -e hosts -e hostname -e resolv.conf -e mtab | wc -l'
docker create --name $N-c -v $N-v:/data $I true >/dev/null
docker volume rm $N-v; echo "code $?"
docker rm $N-c; docker volume rm $N-v $N-none; echo "code $?"
mkdir -p $T/dir; echo host > $T/dir/f; echo one > $T/one
docker run --rm -v $T/dir:/d -v $T/one:/one:ro $I sh -c 'cat /d/f /one; echo back > /d/g; echo no > /one'; cat $T/dir/g; stat -c %U $T/dir/g | grep -c .
docker run --rm --mount type=bind,src=$T/dir,dst=/d,readonly $I touch /d/z; echo "code $?"
docker run --rm --mount type=bind,src=$T/none,dst=/d $I true; echo "code $?"
docker run --rm -v $T/made/deep:/d $I true; ls $T/made
docker run --rm -v $T:/t $I rm -r /t/made
