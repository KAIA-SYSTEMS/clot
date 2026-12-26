# What the everyday project in compose.sh doesn't touch. A review found each of these wrong once.
quiet() { "$@" 2>/dev/null; echo "code $?"; }
cat > compose.yaml <<'E'
services: {wrong: {image: "alpine:3.22", command: sleep 60}}
E
cat > other.yaml <<'E'
name: ${PROJECT}
services:
  db:
    image: alpine:3.22
    command: sh -c 'while :; do echo db | nc -l -p 80; done'
    init: true
  proxy:
    image: alpine:3.22
    command: sh -c 'while :; do echo proxy | nc -l -p 80; done'
    init: true
    networks: {default: {aliases: ["db.${PROJECT}_shop"]}}
    healthcheck: {test: [CMD-SHELL, 'test "$$1" = ok', sh, ok], interval: 200ms}
  side:
    image: alpine:3.22
    command: sleep 60
    init: true
    network_mode: service:proxy
    depends_on: {debug: {condition: service_started, required: false}, proxy: {condition: service_healthy}}
  debug: {image: "alpine:3.22", command: sleep 60, profiles: [debug]}
networks: {default: {name: "${PROJECT}_shop"}}
E
echo "--- .env says which file"
printf 'COMPOSE_FILE=other.yaml\nPROJECT=%s\n' $N > .env
docker compose config --services 2>/dev/null | sort
quiet docker compose up -d --wait
docker compose ps -a --format '{{.Service}} {{.State}} {{.Health}}'
ask() { docker compose exec -T $1 sh -c "nc -w1 $2 80 </dev/null"; }
echo "db: $(ask db db), db.shop: $(ask db db.${N}_shop), proxy.shop: $(ask db proxy.${N}_shop), from the side: $(ask side db)"
test "$(docker compose exec -T side hostname)" = "$(docker compose exec -T proxy hostname)"; echo "same name $?"
quiet docker compose up -d debug; docker compose ps --services | sort
quiet docker compose down -v -t 1; docker ps -a --filter name=$N --format '{{.Names}}'
quiet docker compose --profile debug down -v -t 1; docker ps -aq --filter name=$N | wc -l
echo "--- a volume that became external stays"
rm .env; export COMPOSE_PROJECT_NAME=$N
cat > compose.yaml <<'E'
services: {a: {image: "alpine:3.22", command: "true", volumes: ["keep:/x"]}}
volumes: {keep: {name: "${COMPOSE_PROJECT_NAME}_keep"}}
E
quiet docker compose up -d
sed -i 's/_keep"/_keep", external: true/' compose.yaml
quiet docker compose down -v; docker volume ls -q --filter name=$N
echo "--- waiting has an end"
cat > compose.yaml <<'E'
services:
  slow: {image: "alpine:3.22", command: sleep 60, init: true}
  after: {image: "alpine:3.22", command: "true", depends_on: {slow: {condition: service_completed_successfully}}}
E
quiet timeout 20 docker compose up -d --wait --wait-timeout 1; docker compose ps -a --format '{{.Service}} {{.State}}'
quiet docker compose down -t 1
echo "--- needing what is switched off"
cat > compose.yaml <<'E'
services: {off: {image: "alpine:3.22", profiles: [no]}, needs: {image: "alpine:3.22", command: "true", depends_on: [off]}}
E
quiet docker compose up -d
echo "--- the same port in two ways"
cat > compose.yaml <<'E'
services: {web: {image: "alpine:3.22", command: sleep 60, init: true, ports: ["127.0.0.1:${PORT}:80"]}}
E
cat > compose.override.yaml <<'E'
services: {web: {ports: [{target: 80, published: "${PORT}", host_ip: 127.0.0.1, protocol: tcp}]}}
E
# Docker and clot run this at the same time.
export PORT=$((20000 + $$ % 10000))
quiet docker compose up -d; docker compose port web 80 | sed s/$PORT/PORT/; quiet docker compose down -t 1
