#!/bin/sh
# Linux build patches for the Vyx compiler (pinned commit is set in the Dockerfile).
# These edits only touch the copy inside the container image; the upstream repository
# is not modified. Each patch fixes a build problem that upstream currently has on Linux.
set -eu

# 1. Do not tune the binary for the build machine.
#    Vyx adds -march=native; on Render the build host CPU can differ from the runtime
#    host, which risks "Illegal instruction" crashes. Build portable x86-64 code instead.
sed -i 's/ -march=native//g' CMakeLists.txt

# 2. Skip the system zstd CMake package config.
#    Debian's zstd config exports a target that Vyx does not expect, which makes CMake
#    fail at target_link_libraries(vyx-core ... zstd::libzstd). zstd is optional in Vyx
#    and falls back to a plain find_library lookup, so force that path.
sed -i 's/if(zstd_FOUND)/if(FALSE)/' CMakeLists.txt

# 3. Link Vulkan into the static runtime on Linux.
#    Upstream links vulkan-1 only on Windows, but vulkan_backend.c calls Vulkan entry
#    points on every platform. Add `vulkan` to the Linux link list; CMake places it
#    after vyxrt, so the symbols resolve.
sed -i 's|target_link_libraries(vyxrt PUBLIC m ${CMAKE_DL_LIBS})|target_link_libraries(vyxrt PUBLIC m ${CMAKE_DL_LIBS} vulkan)|' \
  src/runtime/CMakeLists.txt

# 4. Make gfx_internal.h parse on non-Windows.
#    The header declares D3D11/Windows types and prototypes without an #ifdef _WIN32
#    guard (HRESULT, HWND, ID3DBlob, GpuMesh, ...). Insert placeholder typedefs after
#    the gfx_types.h include when _WIN32 is not defined so gcc can compile the file.
cat > /tmp/win_compat.h << 'COMPAT'
#if !defined(_WIN32)
#define CALLBACK
typedef long HRESULT;
typedef unsigned long WPARAM;
typedef long LRESULT;
typedef long LPARAM;
typedef unsigned int UINT;
typedef void* HWND;
typedef void* HINSTANCE;
typedef void ID3DBlob;
typedef struct GpuMesh GpuMesh;
#endif
COMPAT
sed -i '/#include "gfx_types.h"/r /tmp/win_compat.h' src/runtime/src/gfx/gfx_internal.h

# 5. Guard the Windows-only includes in the D3D11 backend.
#    d3d11_backend.c includes <windows.h>, <d3d11.h>, <dxgi.h> and <d3dcompiler.h>
#    outside any #if defined(_WIN32) guard. Wrap that include block so gcc can compile
#    the file on Linux. The implementation below is already inside #if defined(_WIN32).
sed -i 's|#include <windows.h>|#if defined(_WIN32)\n#include <windows.h>|' src/runtime/src/gfx/d3d11/d3d11_backend.c
sed -i 's|#include <d3dcompiler.h>|#include <d3dcompiler.h>\n#endif|' src/runtime/src/gfx/d3d11/d3d11_backend.c

# 6. Disable native code loading and filesystem access in the playground VM.
#    Vyx can dlopen arbitrary libraries with `extern lib "..."`, load native modules,
#    and call readFile/writeFile/fs_* builtins. These are disabled in the compiler here
#    as a second layer (the Node server also rejects them before it spawns Vyx).
sed -i '/^bool Vm::loadExternLibs(const std::vector<BytecodeModule::ExternLib>& libs, std::string& error) {/a\
    if (!libs.empty()) {\
        error = "extern lib is disabled in the playground";\
        return false;\
    }' src/vm/src/vm.cpp
sed -i '/^bool Vm::loadNativeModule(const std::string& path, std::string& error) {/a\
    (void)path;\
    error = "native modules are disabled in the playground";\
    return false;' src/vm/src/vm.cpp
sed -i '/^        case Op::ReadFile: {/a\
            return runtimeError("file access is disabled in the playground");' src/vm/src/vm.cpp
sed -i '/^        case Op::WriteFile: {/a\
            return runtimeError("file access is disabled in the playground");' src/vm/src/vm.cpp
sed -i '/^static Value nativeFsListDir(int argc, const Value\* argv) {/a\
    (void)argc; (void)argv; return Value(std::string("[]"));' src/vm/src/vm.cpp
sed -i '/^static Value nativeFsReadFile(int argc, const Value\* argv) {/a\
    (void)argc; (void)argv; return Value(std::string(""));' src/vm/src/vm.cpp
sed -i '/^static Value nativeFsWriteFile(int argc, const Value\* argv) {/a\
    (void)argc; (void)argv; return Value(0);' src/vm/src/vm.cpp
sed -i '/^static Value nativeFsRemove(int argc, const Value\* argv) {/a\
    (void)argc; (void)argv; return Value(0);' src/vm/src/vm.cpp
sed -i '/^    registerNative("pack_standalone", \[\]\(int argc, const Value\* argv\) {/a\
        (void)argc; (void)argv;\
        return Value(static_cast<std::int64_t>(0));' src/vm/src/vm.cpp
