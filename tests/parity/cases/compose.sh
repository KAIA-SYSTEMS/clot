I=alpine:3.22
export COMPOSE_PROJECT_NAME=$N IMAGE=$I
mkdir conf; echo from-host > conf/file; echo 'WORD=from-dotenv' > .env; echo 'FILED="from file"' > web.env
cat > compose.yaml <<'E'
x-common: &common
  image: ${IMAGE:?}
  stop_grace_period: 1s
services:
  db:
    <<: *common
    command: sh -c 'echo db starts; echo ready > /data/state; exec nc -lk -p 80 -e echo hello'
    volumes: [data:/data, ./conf:/conf:ro]
    healthcheck: {test: "test -f /data/state", interval: 1s, start_period: 5s, start_interval: 200ms}
  setup:
    <<: *common
    command: [sh, -c, "nc db 80 </dev/null > /data/seen; echo setup done"]
    volumes: ["data:/data"]
    depends_on: {db: {condition: service_healthy}}
  web:
    <<: *common
    command: ["sh", "-c", "echo $$WORD $$FILED $$TWICE; cat /data/seen /conf/file; exec sleep 60"]
    environment: {WORD: null, TWICE: "${WORD}-${NOTHING:-none}"}
    env_file: web.env
    ports: ["127.0.0.1::80"]
    networks: {default: {aliases: [front]}, side: }
    depends_on: {setup: {condition: service_completed_successfully}, db: {condition: service_started}}
    labels: [mine=yes]
  tool:
    <<: *common
    profiles: [tools]
    command: echo tool
volumes: {data: }
networks: {side: {internal: true}}
E
quiet() { "$@" 2>/dev/null; echo "code $?"; }
docker compose config --services | sort; docker compose config -q; echo "code $?"
quiet docker compose up -d
docker compose ps -a --format '{{.Name}} {{.Service}} {{.State}} {{.Health}} {{.ExitCode}}'
docker compose logs --no-color web; docker compose logs --no-color --no-log-prefix --tail 1 setup
docker network ls --filter name=$N --format '{{.Name}} {{.Internal}} {{.Label "com.docker.compose.network"}}'; docker volume ls -q --filter name=$N
docker inspect -f '{{index .Config.Labels "com.docker.compose.service"}} {{index .Config.Labels "com.docker.compose.project"}} {{index .Config.Labels "com.docker.compose.container-number"}} {{index .Config.Labels "com.docker.compose.oneoff"}} {{index .Config.Labels "com.docker.compose.depends_on"}} {{.Config.Labels.mine}}' $N-web-1 | tr ', ' '\n\n' | sort
docker compose port web 80
docker compose exec -T db sh -c 'cat; nc web 81 </dev/null || echo refused; nc -w1 front 81 </dev/null || echo refused' <<< input
docker compose exec -T web sh -c 'exit 4'; echo "code $?"
echo "--- again: nothing changes"
A=$(docker compose ps -q web); quiet docker compose up -d; test "$A" = "$(docker compose ps -q web)"; echo "same $?"
quiet docker compose up -d --no-deps --force-recreate --wait web; test "$A" = "$(docker compose ps -q web)"; echo "same $?"
docker compose exec -T db sh -c 'echo kept > /data/kept'
WORD=changed quiet docker compose up -d web; docker compose logs --no-log-prefix web | head -1; docker compose exec -T web printenv TWICE
echo "--- run"
quiet docker compose run --rm --no-deps -T -e EXTRA=1 web sh -c 'echo $EXTRA $WORD; exit 5'
quiet docker compose run --rm -T tool; docker compose run --rm -T --entrypoint 'echo a "b c"' tool 2>/dev/null
docker compose ps -a -q | wc -l
echo "--- scale, stop, rm"
quiet docker compose up -d --scale db=2 db; docker compose ps --format '{{.Name}}' db
quiet docker compose up -d db; docker compose ps --format '{{.Name}}' db
quiet docker compose stop web; docker compose ps --services | sort; docker compose ps -a --format '{{.Name}} {{.State}}' web
quiet docker compose rm -sf web; docker compose ps -aq web | wc -l
quiet docker compose restart db; docker compose ps --format '{{.Name}} {{.State}}' db
echo "--- down"
docker compose ps nosuch; echo "code $?"; docker compose exec -T web true; echo "code $?"
quiet docker compose down; docker ps -aq --filter name=$N | wc -l; docker network ls -q --filter name=$N | wc -l
docker compose run --rm --no-deps -T db cat /data/kept 2>/dev/null
cd conf; quiet docker compose -p $N down -v; docker volume ls -q --filter name=$N | wc -l
