I=alpine:3.22
docker run -d --name $N-web -l app=shop -l tier=web -p 127.0.0.1::80 -p 0.0.0.0::81/udp --expose 99 $I sleep 60 >/dev/null
docker run -d --name $N-db -l app=shop $I sleep 60 >/dev/null
docker run --name $N-old $I false
L="docker ps --filter name=$N"
$L
$L -a --format 'table {{.Names}}\t{{.Label "app"}}\t{{.Status}}'
$L --filter label=app --format '{{.Names}} {{.Ports}}'
$L --filter label=app=shop --filter label=tier --format '{{.Names}} [{{.Labels}}]'
$L -a --filter status=exited --format '{{.Names}} {{.Status}}'
$L -aq --filter exited=1 | wc -l
$L --format '{{.Networks}} {{.Mounts}}.{{.LocalVolumes}} {{.RunningFor}} {{.CreatedAt}}'
$L -n 1 --format '{{.Names}}'
docker ps --filter name=^$N-web\$ --format '{{upper .Image}} {{.ID | len}}'
docker ps --filter name=^/$N-web\$ --format '{{json .Names}}'
docker ps --filter bogus=1
docker port $N-web; docker port $N-web 80; docker port $N-web 81/udp
docker ps --no-trunc --filter name=$N-db --format '{{.ID}} {{.Command}}'
