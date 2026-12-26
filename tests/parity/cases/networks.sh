I=alpine:3.22
docker network create $N-n; docker network create --internal -l a=b $N-i; docker network create $N-n; echo "code $?"
docker network ls --filter name=$N --format '{{.Name}} {{.Driver}} {{.Scope}} {{.Internal}}'
docker run -d --name $N-s --network $N-n --network-alias web $I nc -lk -p 80 -e echo hello >/dev/null
sleep 0.5
docker run --rm --network $N-n $I sh -c "nc $N-s 80 </dev/null; nc web 80 </dev/null; nslookup -type=a nosuch.invalid | tail -2 | grep -c NXDOMAIN"
docker run --rm $I ping -c1 -W1 $N-s 2>&1; echo "code $?"
docker run --rm --network container:$N-s $I sh -c 'nc 127.0.0.1 80 </dev/null; hostname | wc -c'
docker run --rm --network $N-i $I sh -c 'ip route | grep -c default'
docker run --rm --network $N-n $I sh -c 'ip route | grep -c default; cat /etc/resolv.conf | grep nameserver'
# The gateway keeps its hardware address while other containers come and go, or open connections would hang.
gateway() { docker exec $N-s sh -c 'arping -c1 -I eth0 $(ip route | sed -n "s/default via \([^ ]*\).*/\1/p")' | sed -n 's/.*\[\(.*\)\].*/\1/p'; }
before=$(gateway); for i in 1 2 3 4 5; do docker run -d --rm --name $N-m$i --network $N-n $I sleep 60 >/dev/null; done
[ "$before" = "$(gateway)" ]; echo "same ${#before} $?"; docker rm -f $N-m1 $N-m2 $N-m3 $N-m4 $N-m5
docker network rm $N-n 2>&1 | sed 's/id:.*//'; docker rm -f $N-s; docker network rm $N-n $N-i
docker run --rm --network host $I sh -c 'ip -o link | wc -l' | awk '{print ($1 > 2)}'
