# only: clot (a build would leave its cache in the real Docker, which this must not prune)
I=alpine:3.22
export BUILDKIT_PROGRESS=plain
build() { docker build -q "$@" >/dev/null 2>err; echo "code $?"; }
mkdir -p ctx/src/deep ctx/node_modules/x ctx/keep; cd ctx
echo one > src/one; echo two > src/deep/two; ln -s one src/link; echo no > node_modules/x/no; echo log > a.log; echo log > keep/b.log; echo yes > keep/yes.log
chmod 750 src/deep; chmod 600 src/one; echo 'secret words' > ../secret
printf 'node_modules\n*.log\nkeep\n!keep/yes.log\n' > .dockerignore
cat > Dockerfile <<'E'
# syntax=docker/dockerfile:1
ARG BASE=alpine
ARG SHARED=global
FROM ${BASE}:3.22 AS base
ARG SHARED
ARG WHO=nobody EMPTY=
ENV GREETING="hello $WHO" OLD=x
ENV LEGACY a  b "c"
WORKDIR /work/dir
RUN echo "$GREETING/$SHARED/$EMPTY/$LEGACY" > made && adduser -D -u 1234 joe && mkdir -p /links/real && ln -s real /links/to
SHELL ["/bin/ash", "-ec"]
RUN --mount=type=cache,target=/cache --mount=type=tmpfs,target=/scratch \
    # a comment inside
    echo cached > /cache/x \
    && touch /scratch/y

FROM base AS files
COPY . .
COPY src/one src/deep/two /new/folder/
COPY src/o*e renamed
COPY --chown=joe:joe --chmod=0711 src /owned
COPY --chown=1234 src/link /links/to/
COPY ["src/one", "/with space/"]
COPY <<EOF /inline/$SHARED
who is ${WHO:-default}? \$HOME
EOF
COPY <<'EOF' <<b.txt /inline/two/
$raw
EOF
b $WHO
b.txt
RUN rm /etc/motd && rm -rf /home/joe && mkdir /home/joe

FROM alpine:3.22
RUN --mount=type=secret,id=word cat /run/secrets/word > /got; ls /run/secrets | wc -l >> /got
RUN <<EOF
set -e
x=in-script
echo "$x" > /script
EOF
RUN <<EOF cat > /shell-heredoc
plain $((1+1))
EOF
COPY --from=files /work /work
COPY --from=files /owned /inline /links /all/
COPY --from=files /home/joe /etc/passwd /somewhere/
COPY --from=0 /work/dir/made /made
LABEL one=1 "two words"="a b" multi="x\
y"
EXPOSE 80 53/udp
VOLUME ["/v1", "/v2"]
USER 1234:1234
STOPSIGNAL SIGINT
HEALTHCHECK --interval=5s --retries=2 CMD test -f /made || exit 1
ENTRYPOINT ["/bin/echo", "entry"]
CMD ["cmd one", "two"]
E
build -t $N-a --secret id=word,src=../secret --build-arg WHO=me --label extra=yes .
docker run --rm $N-a; docker run --rm $N-a other
sh() { docker run --rm --user 0 --entrypoint sh $N-a -c "$1"; }
sh 'cat /got /script /shell-heredoc /made; cd /; find work all somewhere made -print | sort | xargs stat -c "%n %F %a %u:%g %s" | grep -v "directory" '
sh 'cd /; find work all somewhere -type d | sort | xargs stat -c "%n %a %u:%g"; readlink /all/link; cat /all/global /all/two/EOF /all/two/b.txt'
docker image inspect -f '{{json .Config.Env}} {{json .Config.Cmd}} {{json .Config.Entrypoint}} {{json .Config.ExposedPorts}} {{json .Config.Volumes}} {{json .Config.Labels}} {{.Config.User}} {{json .Config.WorkingDir}} {{.Config.StopSignal}} {{json .Config.Healthcheck}}' $N-a
echo "--- target, cache and unchanged ids"
build -t $N-b --target files --build-arg WHO=me .
docker run --rm $N-b sh -c 'ls -A /work/dir /etc/motd /home/joe 2>&1; ls -ld /links/to /links/real/link | cut -c1-10; id -u; pwd; cat /inline/global'
A=$(docker image inspect -f '{{.Id}}' $N-b); touch src/one; build -t $N-b --target files --build-arg WHO=me .; test "$A" = "$(docker image inspect -f '{{.Id}}' $N-b)"; echo "same $?"
echo three >> src/one; build -t $N-b --target files --build-arg WHO=me .; test "$A" = "$(docker image inspect -f '{{.Id}}' $N-b)"; echo "same $?"
echo "--- standard input, scratch, output"
printf "FROM $I\nRUN echo from-stdin > /f\nCMD cat /f\n" | docker build -q -t $N-c - >/dev/null 2>&1; docker run --rm $N-c
printf "FROM $I AS a\nRUN mkdir /o && echo out > /o/file\nFROM scratch\nCOPY --from=a /o /\nCOPY src/deep /d/\n" > ../Other
build -f ../Other --output type=local,dest=../out .; find ../out | sort; cat ../out/file
build -f ../Other -t $N-d .; docker run --rm $N-d x 2>&1 | grep -c 'no command\|not found\|no such file'
echo "--- mistakes"
try() { printf "$1" | docker build -q -t $N-e - 2>&1 >/dev/null | grep -o 'did not complete successfully: exit code: [0-9]*\|: not found\|no build stage in current context\|could not be found\|secret [a-z]*: not found' | sort -u; echo "code ${PIPESTATUS[1]}"; }
try "FROM $I\nRUN echo before; exit 7\n"
try "FROM $I\nCOPY nosuch /\n"
try "RUN true\n"
try "FROM $I\nRUN --mount=type=secret,id=none,required=true true\n"
docker build -q --target nosuch . 2>&1 | grep -o 'could not be found'; docker build -q nosuch-folder >/dev/null 2>&1; echo "code $?"
docker image rm $N-a $N-b $N-c $N-d >/dev/null; docker image ls -q $N-a | wc -l
