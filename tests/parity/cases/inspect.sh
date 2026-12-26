# only: clot
I=alpine:3.22
docker network create $N-n >/dev/null; docker volume create --label team=x $N-v >/dev/null
docker run -d --name $N-a -l z=1 -l com.example.a=b --network $N-n --network-alias web -v $N-v:/data -v /etc:/host:ro -p 127.0.0.1::80 --expose 81 -e A=b \
  --health-cmd 'true' --health-interval 200ms --restart unless-stopped -m 64m $I sleep 60 >/dev/null
sleep 0.7
i() { docker inspect -f "$1" $N-a; }
i '{{.Name}} {{.State.Status}} {{.State.Running}} {{.State.ExitCode}} {{.State.Health.Status}} {{.RestartCount}}'
i '{{json .Config.Labels}} {{index .Config.Labels "com.example.a"}}'
i '{{.Config.Image}} {{json .Config.Cmd}} {{json .Config.Entrypoint}} {{json .Config.ExposedPorts}} {{range .Config.Env}}{{println .}}{{end}}'
i '{{range $p, $b := .NetworkSettings.Ports}}{{$p}} {{range $b}}{{.HostIp}}{{end}};{{end}}'
i "{{with index .NetworkSettings.Networks \"$N-n\"}}{{json .Aliases}} {{.IPPrefixLen}} {{if .IPAddress}}has an address{{end}}{{end}}"
i '{{range .Mounts}}{{.Type}} {{.Name}} {{.Destination}} {{.RW}}{{println}}{{end}}'
i '{{.HostConfig.RestartPolicy.Name}} {{.HostConfig.Memory}} {{.HostConfig.NetworkMode}} {{len .State.Health.Log | lt 0}}'
i '{{.Nope}}'; echo "code $?"
docker inspect $N-a | python3 -c 'import json,sys; d=json.load(sys.stdin); print(len(d), d[0]["Id"])'
docker inspect -f '{{.Id}}' $N-none; echo "code $?"
docker inspect $N-none; echo "code $?"
docker inspect --type volume -f '{{json .Labels}} {{.Driver}} {{.Name}}' $N-v
docker network inspect -f '{{.Name}} {{.Driver}} {{len .Containers}} {{(index .IPAM.Config 0).Subnet | len | lt 0}}' $N-n
docker image inspect -f '{{index .RepoTags 0}} {{.Os}}/{{.Architecture}} {{json .Config.Cmd}}' $I
docker inspect -f '{{.Name}}' $N-a $N-v
