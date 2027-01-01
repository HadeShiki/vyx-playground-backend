# Vyx compiler source is pinned to a fixed commit so repeated builds use the same code.
ARG VYX_REPO=https://github.com/HadeShiki/Vyx-Programming-Language.git
ARG VYX_COMMIT=4f5595b4befa7e6b0741b740c7940925fbe12f6e

FROM node:22-bookworm AS build
ARG VYX_REPO
ARG VYX_COMMIT

# Vyx requires CMake 3.28+ (Debian bookworm ships 3.25), Ninja, a C++20 compiler,
# git to fetch the pinned source, and Vulkan headers for the runtime link step.
RUN apt-get update && apt-get install -y --no-install-recommends ninja-build g++ libvulkan-dev git ca-certificates curl && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL https://github.com/Kitware/CMake/releases/download/v3.31.6/cmake-3.31.6-linux-x86_64.tar.gz | tar -xz -C /usr/local --strip-components=1

# Fetch exactly the pinned commit, not the moving master branch.
RUN git init /src \
 && git -C /src remote add origin "${VYX_REPO}" \
 && git -C /src fetch --depth 1 origin "${VYX_COMMIT}" \
 && git -C /src checkout FETCH_HEAD

WORKDIR /src

# Apply the Linux build fixes. See patches/linux-build.sh for the reason behind each edit.
COPY patches/linux-build.sh /tmp/linux-build.sh
RUN sh /tmp/linux-build.sh

# _GNU_SOURCE exposes PTHREAD_MUTEX_RECURSIVE in glibc under strict C17/C++20 flags
# (gc.c uses it). VYX_BUILD_TESTS/TOOLS are off because the server only needs `vyx`.
RUN cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DVYX_BUILD_TESTS=OFF -DVYX_BUILD_TOOLS=OFF -DCMAKE_C_FLAGS=-D_GNU_SOURCE -DCMAKE_CXX_FLAGS=-D_GNU_SOURCE
RUN cmake --build build --target vyx -j"$(nproc)"

FROM node:22-bookworm-slim
# libvulkan1 is needed because the Vyx runtime links against Vulkan symbols.
# bash is used by the runner to apply ulimit (memory/CPU/process/file limits) per run.
RUN apt-get update && apt-get install -y --no-install-recommends libvulkan1 bash && rm -rf /var/lib/apt/lists/*
COPY --from=build /src/build/vyx /usr/local/bin/vyx
RUN chmod +x /usr/local/bin/vyx
ENV VYX_BIN=/usr/local/bin/vyx HOST=0.0.0.0 PORT=8787
WORKDIR /app
COPY index.mjs ./index.mjs
# Run as a dedicated high UID so RLIMIT_NPROC (ulimit -u) only counts this service
# and does not collide with other containers sharing UID 1000 on the same host.
RUN groupadd --system --gid 10001 vyx \
 && useradd --system --uid 10001 --gid vyx --no-create-home --home-dir /app --shell /usr/sbin/nologin vyx
USER vyx
EXPOSE 8787
CMD ["node", "index.mjs"]
