# OpenShift-friendly, arbitrary UID, no /tmp writes at runtime
FROM python:3.11-slim

# --- Build-time deps (as root) ---
RUN apt-get update && apt-get install -y --no-install-recommends curl \
  && rm -rf /var/lib/apt/lists/*

# Dependency manager
RUN pip install --no-cache-dir uv

# --- App workspace ---
WORKDIR /app
COPY . .

# Build deps with uv, but keep build caches out of the final image
ENV UV_CACHE_DIR=/tmp/build-uv-cache \
    XDG_CACHE_HOME=/tmp/build-cache
RUN uv sync --frozen --no-dev \
 && rm -rf "$UV_CACHE_DIR" "$XDG_CACHE_HOME"

# Prepare app-owned, group-writable cache dirs (gid 0 pattern for OpenShift)
RUN mkdir -p /app/.cache/uv /app/store_creds \
 && chmod -R 0777 /app

# --- Runtime env: use app-local caches, never /tmp ---
ENV HOME=/app \
    XDG_CACHE_HOME=/app/.cache \
    UV_CACHE_DIR=/app/.cache/uv \
    PORT=8000 \
    TOOL_TIER="" \
    TOOLS=""

# Run as non-root; OpenShift may still override UID, which is fine.
USER 1001

EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=10s --start-period=30s --retries=3 \
  CMD curl -f "http://localhost:${PORT}/health" || exit 1

ENTRYPOINT ["/bin/sh", "-lc"]
CMD ["uv run main.py --transport streamable-http ${TOOL_TIER:+--tool-tier \"$TOOL_TIER\"} ${TOOLS:+--tools $TOOLS}"]
