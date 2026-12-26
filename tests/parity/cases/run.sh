I=alpine:3.22
docker run --rm $I echo hi
docker run --rm $I sh -c 'echo out; echo err >&2; exit 7'; echo "code $?"
docker run --rm $I nosuch; echo "code $?"
docker run --rm $I /etc; echo "code $?"
docker run --rm --name $N-a $I sh -c 'kill -9 $$'; echo "code $?"
printf 'a\0b\377' | docker run --rm -i $I cat | od -c
docker run --rm -e A=1 -e A=2 -e B -e HOME=/x $I env | grep -v HOSTNAME | sort
docker run --rm -w /tmp/new -u 1000:1000 $I sh -c 'pwd; id'
docker run --rm --entrypoint echo $I a b
docker run --rm --hostname box $I hostname
docker run --rm --read-only $I touch /x; echo "code $?"
docker run --rm --tmpfs /t:size=1m $I sh -c 'df -k /t | tail -1 | cut -c1-30; touch /t/x && ls /t'
docker run --rm --init $I sh -c 'ps | wc -l'
docker run --rm -t $I sh -c 'tty; echo x' | od -c | head -3
docker run --rm --cap-drop ALL $I chown 1:1 /etc/passwd; echo "code $?"
docker run --rm --network none $I ip -o link | wc -l
docker run --rm --add-host foo:10.1.2.3 $I grep foo /etc/hosts
docker run --rm --ulimit nofile=100:200 $I sh -c 'ulimit -n; ulimit -Hn'
docker run --rm --shm-size 1m $I df -k /dev/shm | tail -1 | awk '{print $2}'
(umask 077; docker run --rm -u nobody -w /new $I sh -c 'cat /etc/hosts >/dev/null && cat /etc/resolv.conf >/dev/null && ls -ld /new | cut -c1-10; umask'); echo "code $?"
