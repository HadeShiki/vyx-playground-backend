FROM node:22-bookworm AS build
RUN apt-get update && apt-get install -y --no-install-recommends cmake ninja-build g++ git ca-certificates && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 https://github.com/HadeShiki/Vyx-Programming-Language.git /src
WORKDIR /src
RUN sed -i 's/ -march=native//g' CMakeLists.txt
RUN cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DVYX_BUILD_TESTS=OFF -DVYX_BUILD_TOOLS=OFF
RUN cmake --build build --target vyx -j"$(nproc)"

FROM node:22-bookworm-slim
COPY --from=build /src/build/vyx /usr/local/bin/vyx
RUN chmod +x /usr/local/bin/vyx
ENV VYX_BIN=/usr/local/bin/vyx HOST=0.0.0.0 PORT=8787
WORKDIR /app
COPY index.mjs ./index.mjs
EXPOSE 8787
CMD ["node", "index.mjs"]
