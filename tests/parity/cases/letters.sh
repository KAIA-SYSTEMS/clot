# Letters outside ASCII, which are more than one byte each.
I=alpine:3.22
echo conteúdo > olá.txt
docker run -d --name $N -l título=ção -e A=é -v "$PWD/olá.txt:/olá.txt" $I sh -c 'echo "não é $A"; sleep 60 # ação ação ação ação' >/dev/null; sleep 0.3
docker ps --filter name=$N --format '{{.Command}} {{.Label "título"}}'
docker exec -e X=ã $N sh -c 'echo $X; cat /olá.txt'; docker logs $N
docker exec $N nslookup -type=a ação.invalid 2>&1 | grep -c NXDOMAIN
docker cp $N:/olá.txt cópia.txt >/dev/null 2>&1; cat cópia.txt; docker rm -f $N >/dev/null
cat > compose.yml <<'Y'
services:
  a:
    image: alpine:3.22
    command: echo "olá São Paulo" 'ção 日本' é
    environment: {NOME: "José ${X:-ação}"}
Y
docker compose -p $N run --rm a 2>/dev/null; docker compose -p $N run --rm a sh -c 'echo $NOME' 2>/dev/null
docker compose -p $N down >/dev/null 2>&1
