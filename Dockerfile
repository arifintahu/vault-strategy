# syntax=docker/dockerfile:1.7
# Workspace image for the local stack: the web app runs from it (see docker-compose.yml).

FROM node:24-alpine AS workspace
RUN npm install -g pnpm@12.29.0
ENV TURBO_TELEMETRY_DISABLED=1 CI=true
WORKDIR /app

# Manifests first so dependency installs are cached across source changes.
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml .npmrc ./
COPY apps/web/package.json apps/web/
COPY packages/contracts/package.json packages/contracts/
RUN --mount=type=cache,id=pnpm-store,target=/root/.local/share/pnpm/store \
    pnpm install --frozen-lockfile

COPY . .
# Typed ABIs + deployment records consumed by the web app.
RUN pnpm --filter @vault-strategy/contracts build
