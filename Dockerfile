# Multi-stage build for React + FastAPI application using Docker Hardened Images

# Stage 1: Build React frontend
FROM dhi.io/node:22-alpine3.22-dev AS frontend-builder

WORKDIR /app

ARG VITE_LOGIN_URL=
ENV VITE_LOGIN_URL=${VITE_LOGIN_URL}

COPY package*.json ./
RUN npm ci

COPY . .
RUN npm run build

# Stage 2: Build Python backend virtual environment
FROM dhi.io/python:3.12-dev AS backend-builder

COPY --from=dhi.io/uv:0 /usr/local/bin/uv /usr/local/bin/uvx /usr/local/bin/

ENV UV_COMPILE_BYTECODE=1 \
    UV_LINK_MODE=copy \
    UV_PYTHON_DOWNLOADS=never

WORKDIR /app/backend

COPY backend/pyproject.toml backend/uv.lock ./
RUN uv sync --locked --no-dev --no-install-project

COPY backend/ ./
RUN mkdir -p /app/data

# Stage 3: Hardened Python runtime
FROM dhi.io/python:3.12

WORKDIR /app/backend

COPY --from=backend-builder --chown=65532:65532 /app/backend /app/backend
COPY --from=backend-builder --chown=65532:65532 /app/data /app/data
COPY --from=frontend-builder --chown=65532:65532 /app/dist /app/frontend

ENV PATH="/app/backend/.venv/bin:$PATH" \
    DATA_DIR=/app/data \
    STATIC_DIR=/app/frontend

EXPOSE 8000
VOLUME /app/data

HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://localhost:8000/api/tasks')"]

CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8000"]
