# Vyx Playground Backend

HTTP backend for the Vyx docs playground.

- `POST /api/run` with `{"code": "..."}` runs `vyx run` and returns `{"stdout", "stderr", "exitCode"}`.
- `GET /health` returns `{"ok": true}`.

The Dockerfile builds the Vyx compiler from source, then runs the Node.js server.

Run locally:

```bash
docker build -t vyx-playground-backend .
docker run -p 8787:8787 vyx-playground-backend
```

Point the docs playground at the deployed `/api/run` URL with `VYX_PLAYGROUND_API`.

## Security limits

The public playground runs untrusted code with several layers of protection:

- The container runs as a dedicated unprivileged user (UID 10001), so `ulimit -u` only counts this service's processes.
- Each run gets these limits through `ulimit` before `vyx` starts:
  - memory: 256 MB address space (`MAX_MEMORY_KB`)
  - CPU time: 5 seconds (`MAX_CPU_SECONDS`)
  - processes/threads: 128 for the service user (`MAX_PROCESSES`)
  - file size: 1024 KB (`MAX_FILE_KB`)
  - open files: 64 (`MAX_OPEN_FILES`)
  - no core dumps
- Wall-clock timeout: 10 seconds (kills the whole process group).
- Output is capped at 128 KB; the run is killed when the limit is reached.
- At most 2 runs at once (`MAX_CONCURRENT`); extra requests get HTTP 429.
- Code is capped at 64 KB and must not contain NUL bytes.
- The child process gets a minimal environment (no server secrets).
- Vyx features that break the sandbox are blocked in two places:
  - `/api/run` rejects `extern lib`, `import`, and file builtins (`readFile`,
    `writeFile`, `fs_*`, `pack_standalone`, `gfx_save_bmp`) with HTTP 400.
  - The Vyx compiler in the image is patched (`patches/linux-build.sh`) to refuse
    `extern lib`, native modules, and the read/write-file opcodes at runtime.

All limits can be changed with environment variables (see names above).
