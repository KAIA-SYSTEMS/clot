# A program that is there and still can't run: its interpreter is missing, its first line is wrong, it's empty, a folder or not executable.
I=alpine:3.22
t() { echo "\$ $*" | tee /dev/stderr; "$@"; echo "code $?"; }
mkdir $T/b
printf '#!/no/such/shell\necho hi\n' > $T/b/lost
printf '#!/bin/sh\r\necho hi\r\n' > $T/b/windows
printf 'echo no first line\n' > $T/b/bare
: > $T/b/empty
printf '#!/bin/sh\necho hi\n' > $T/b/plain
mkdir $T/b/folder
chmod +x $T/b/lost $T/b/windows $T/b/bare $T/b/empty; chmod -x $T/b/plain
docker run -d --name $N-a -v $T/b:/b -e PATH=/b:/bin $I sleep 60 >/dev/null
for f in lost windows bare empty plain folder nosuch; do
  t docker run --rm -v $T/b:/b $I /b/$f
  t docker run --rm -v $T/b:/b -e PATH=/b:/bin $I $f
  t docker exec $N-a /b/$f
  t docker exec $N-a $f
done 2>&1 | sed "s#$T#T#g"
docker run --name $N-c -v $T/b:/b $I /b/lost; echo "code $?"
docker logs $N-c 2>&1; docker ps -a --filter name=$N-c --format '{{.Status}}' | cut -d' ' -f1-2
