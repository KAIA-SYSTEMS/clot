# only: clot (what scripts written for Podman use, and Docker doesn't have)
I=alpine:3.22
docker pull -q $I >/dev/null
t() { echo "\$ $*"; docker "$@" </dev/null > said 2>&1; code=$?; sed -E 's/ [A-Z][a-z]{2} +[0-9]+ +[0-9:]+ / DATE /' said; echo "code $code"; }
W=$T/mine; mkdir $W; echo hi > $W/f
owner() { [ "$(stat -c %u $1)" = "$(id -u)" ] && echo "$(basename $1) is the caller's" || echo "$(basename $1) belongs to someone else"; }

echo "--- keep-id"
t run --rm --userns=keep-id:uid=2000,gid=2000 -v $W:/w --tmpfs /t $I sh -c 'id; ls -ln /w; touch /w/new; touch /etc/x; ls -ldn / /etc /root /t /dev; cat /proc/self/uid_map'
owner $W/new
t run --rm --userns=keep-id -v $W:/w $I sh -c 'touch /w/mine; [ "$(stat -c %u /w/f)" = "$(id -u)" ] && echo same'
owner $W/mine
t run --rm --userns=keep-id:uid=2000,gid=2000 --user 0 -v $W:/w $I sh -c 'id -u; ls -ln /w/f; touch /w/root'
owner $W/root
docker run -d --init --name $N-k --userns=keep-id:uid=2000,gid=2000 -v $N-v:/data/deep $I sleep 100 >/dev/null
t exec $N-k sh -c 'id -u; touch /data/deep/a && ls -ln /data/deep'
t exec -u root $N-k sh -c 'id -u; chown 2000: /data /root; kill -0 1 && echo may signal; grep CapEff /proc/self/status'
t exec $N-k touch /data/b
docker cp -q $W/f $N-k:/tmp/f; t exec -u root $N-k ls /tmp/f
for u in --userns=keep-id --userns=host; do t run --rm $u --network container:$N-k $I sh -c 'ip -o -4 addr show eth0 | wc -l'; done
t exec -u root $N-k ls -lnd /etc/passwd
docker restart -t 0 $N-k >/dev/null; t exec $N-k id -u
t run --rm --userns=keep-id:uid=70000 $I true
t run --rm --userns=auto $I true

echo "--- exists, rm"
t container exists $N-k; t container exists $N-no; t image exists $I; t image exists $N-no
docker run -d --name $N-g --network container:$N-k $I sleep 100 >/dev/null
t rm -f -t 0 --depend $N-k; t container exists $N-g
t rm --ignore $N-k; t rm $N-k

echo "--- pasta"
serve='while true; do printf "HTTP/1.0 200 OK\r\n\r\nhello\n" | nc -l -s 127.0.0.1 -p 80; done'
docker run -d --name $N-p --network pasta:--ipv4-only,--host-lo-to-ns-lo -p 127.0.0.1::80 $I sh -c "$serve" >/dev/null
sleep 0.5; curl -s -m 5 http://$(docker port $N-p 80/tcp)/
t run --rm --network pasta:--ipv4-only $I sh -c 'ip route | grep -c default'
t run --rm --network pasta:--mtu,9000 $I true

echo "--- volumes in memory, and unnamed ones"
t volume create --opt type=tmpfs --opt device=tmpfs --opt o=size=8m $N-t
docker run -d --name $N-1 -v $N-t:/x $I sh -c 'echo shared > /x/f; sleep 100' >/dev/null; sleep 0.3
t run --rm -v $N-t:/y $I sh -c 'df -h /y | tail -1; cat /y/f; head -c 9000000 /dev/zero > /y/big'
t volume rm $N-t; docker rm -f $N-1 >/dev/null; t volume rm -f $N-t
t volume create --opt type=nfs $N-t
v=$(docker inspect -f '{{(index .Mounts 0).Name}}' $(docker run -d --name $N-a -v /data $I sleep 100))
docker volume ls -q --filter label=com.docker.volume.anonymous | grep -c $v
docker rm -fv $N-a >/dev/null

echo "--- a slice"
docker run -d --name $N-s --cgroup-parent clotparity.slice --memory 64m $I sleep 100 >/dev/null
pid=$(docker inspect -f '{{.State.Pid}}' $N-s)
grep -o '/clotparity.slice/clot-' /proc/$pid/cgroup; t exec $N-s cat /sys/fs/cgroup/memory.max
docker restart -t 0 $N-s >/dev/null; t pause $N-s; t unpause $N-s
t unshare nsenter -t $(docker inspect -f '{{.State.Pid}}' $N-s) -n ip -o -4 addr show eth0 | grep -c eth0
docker rm -f $N-s >/dev/null; systemctl --user stop clotparity.slice
t run --rm --cgroup-parent /x $I true
t unshare id -u; t unshare false
