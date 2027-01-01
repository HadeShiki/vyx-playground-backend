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
