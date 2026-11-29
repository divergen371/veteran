# syntax=docker/dockerfile:1
ARG PG_IMAGE=postgres:18.7-alpine3.24@sha256:ff64c9e3bdf8e2120107d3559de8db314e8305f7e38c5105903c6295876738ff
FROM ${PG_IMAGE} AS patched
USER root
RUN apk upgrade --no-cache

FROM patched AS toolchain
RUN apk add --no-cache build-base git linux-headers openssl-dev icu-dev \
    ${DOCKER_PG_LLVM_DEPS}
ENV PG_CONFIG=/usr/local/bin/pg_config

FROM toolchain AS vector-build
ARG VECTOR_COMMIT=f37c13f68b57d2c3472b2214fbcff699d6d34876
RUN git init /src && cd /src && git remote add origin https://github.com/pgvector/pgvector.git \
    && git fetch --depth=1 origin "${VECTOR_COMMIT}" && git checkout --detach FETCH_HEAD \
    && test "$(git rev-parse HEAD)" = "${VECTOR_COMMIT}" \
    && make -j2 OPTFLAGS="" && make install DESTDIR=/stage OPTFLAGS="" \
    && install -Dm644 LICENSE /stage/usr/local/share/licenses/pgvector/LICENSE

FROM toolchain AS timescale-build
ARG TS_COMMIT=b0474c32504c54edb44a23d33dc8a783745600cd
RUN test "$(postgres -V)" = "postgres (PostgreSQL) 18.6" \
    && apk add --no-cache cmake util-linux-dev \
    && git init /src && cd /src && git remote add origin https://github.com/timescale/timescaledb.git \
    && git fetch --depth=1 origin "${TS_COMMIT}" && git checkout --detach FETCH_HEAD \
    && test "$(git rev-parse HEAD)" = "${TS_COMMIT}" \
    && ./bootstrap -DCMAKE_BUILD_TYPE=Release -DPG_CONFIG=/usr/local/bin/pg_config \
         -DREGRESS_CHECKS=OFF -DTAP_CHECKS=OFF -DWARNINGS_AS_ERRORS=OFF \
    && cmake --build build --parallel 2 \
    && DESTDIR=/stage cmake --install build \
    && install -Dm644 LICENSE-APACHE /stage/usr/local/share/licenses/timescaledb/LICENSE-APACHE \
    && install -Dm644 tsl/LICENSE-TIMESCALE /stage/usr/local/share/licenses/timescaledb/LICENSE-TIMESCALE

FROM patched AS common
COPY --from=vector-build /stage/ /
COPY --chmod=755 init/10-init.sh /docker-entrypoint-initdb.d/
ENV POSTGRES_INITDB_ARGS="--auth-host=scram-sha-256 --auth-local=peer" \
    POSTGRES_HOST_AUTH_METHOD=scram-sha-256
USER 70:70

FROM common AS timeseries-lab
COPY --from=timescale-build /stage/ /
COPY init/20-timescale.sql /docker-entrypoint-initdb.d/
CMD ["postgres", "-c", "shared_preload_libraries=timescaledb", "-c", "timescaledb.telemetry_level=off"]

FROM common AS vector
