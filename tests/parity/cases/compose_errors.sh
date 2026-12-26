I=alpine:3.22
export COMPOSE_PROJECT_NAME=$N
try() { cat > compose.yaml; docker compose up -d 2>&1 | sed '/^ \(Container\|Network\|Volume\)/d; s/^ *//'; echo "code ${PIPESTATUS[0]}"; docker compose down -v >/dev/null 2>&1; }
docker compose up -d; echo "code $?"
try <<< "services: {a: {image: $I, volumes: ['vol:/x']}}"
try <<< "services: {a: {image: $I, networks: [n]}}"
try <<< "services: {a: {image: $I, depends_on: [b]}}"
try <<< "services: {a: {command: x}}"
try <<< "services: {a: {image: '\${CLOT_NONE:?set it}'}}"
try <<< "services: {a: {image: $I, networks: [n]}}
networks: {n: {external: true, name: $N-out}}"
try <<< "services: {a: {image: $I, volumes: ['vol:/x']}}
volumes: {vol: {external: true, name: $N-out}}"
try <<< "services:
  a: {image: $I, command: 'false'}
  b: {image: $I, depends_on: {a: {condition: service_completed_successfully}}}"
try <<< "services:
  a: {image: $I, command: sleep 9, stop_grace_period: 0s, healthcheck: {test: 'false', interval: 100ms, retries: 2}}
  b: {image: $I, depends_on: {a: {condition: service_healthy}}}"
echo "services: {a: {image: $I, command: 'false'}}" > compose.yaml
docker compose up -d --wait >/dev/null 2>&1; echo "code $?"
docker compose down 2>/dev/null
docker compose up a nosuch; echo "code $?"
docker compose run --rm nosuch; echo "code $?"
