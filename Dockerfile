FROM node:22-bookworm AS build
RUN apt-get update && apt-get install -y --no-install-recommends ninja-build g++ libvulkan-dev git ca-certificates curl && rm -rf /var/lib/apt/lists/*
RUN curl -fsSL https://github.com/Kitware/CMake/releases/download/v3.31.6/cmake-3.31.6-linux-x86_64.tar.gz | tar -xz -C /usr/local --strip-components=1
RUN git clone --depth 1 https://github.com/HadeShiki/Vyx-Programming-Language.git /src
WORKDIR /src
RUN sed -i 's/ -march=native//g' CMakeLists.txt
RUN sed -i 's/if(zstd_FOUND)/if(FALSE)/' CMakeLists.txt
RUN sed -i 's|target_link_libraries(vyxrt PUBLIC m ${CMAKE_DL_LIBS})|target_link_libraries(vyxrt PUBLIC m ${CMAKE_DL_LIBS} vulkan)|' src/runtime/CMakeLists.txt
RUN printf '#if !defined(_WIN32)\n#define CALLBACK\ntypedef long HRESULT;\ntypedef unsigned long WPARAM;\ntypedef long LRESULT;\ntypedef long LPARAM;\ntypedef unsigned int UINT;\ntypedef void* HWND;\ntypedef void* HINSTANCE;\ntypedef void ID3DBlob;\ntypedef struct GpuMesh GpuMesh;\n#endif\n' > /tmp/win_compat.h
RUN sed -i '/#include "gfx_types.h"/r /tmp/win_compat.h' src/runtime/src/gfx/gfx_internal.h
RUN sed -i 's|#include <windows.h>|#if defined(_WIN32)\n#include <windows.h>|' src/runtime/src/gfx/d3d11/d3d11_backend.c
RUN sed -i 's|#include <d3dcompiler.h>|#include <d3dcompiler.h>\n#endif|' src/runtime/src/gfx/d3d11/d3d11_backend.c
RUN cmake -S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DVYX_BUILD_TESTS=OFF -DVYX_BUILD_TOOLS=OFF -DCMAKE_C_FLAGS=-D_GNU_SOURCE -DCMAKE_CXX_FLAGS=-D_GNU_SOURCE
RUN cmake --build build --target vyx -j"$(nproc)"

FROM node:22-bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends libvulkan1 && rm -rf /var/lib/apt/lists/*
COPY --from=build /src/build/vyx /usr/local/bin/vyx
RUN chmod +x /usr/local/bin/vyx
ENV VYX_BIN=/usr/local/bin/vyx HOST=0.0.0.0 PORT=8787
WORKDIR /app
COPY index.mjs ./index.mjs
EXPOSE 8787
CMD ["node", "index.mjs"]
