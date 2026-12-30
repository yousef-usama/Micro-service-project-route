# One Dockerfile for all five services, so hardening cannot drift between them.
#   docker build -f docker/Dockerfile --build-arg SERVICE=user-service --build-arg PORT=3001 .
#   docker build -f docker/Dockerfile --build-arg SERVICE=gateway --build-arg PORT=8080 --target gateway .

# Dependencies are pure JavaScript, so they are installed once on the build
# machine's own platform and reused for every target platform.
FROM --platform=$BUILDPLATFORM node:24-alpine@sha256:deb5d6677935319519001805859a80efb24b45a7e9e291f574809f3b938eba6f AS deps
ARG SERVICE
WORKDIR /app
COPY services/${SERVICE}/package.json services/${SERVICE}/package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts --no-audit --no-fund && npm cache clean --force

# Distroless: no shell, no package manager, runs as uid 65532.
FROM gcr.io/distroless/nodejs24-debian13:nonroot@sha256:5fdb66b60fd1637afb585b529db7d4a3c58df77d6deecae93e6fb918844497fe AS runtime
ARG SERVICE
ARG PORT
ENV NODE_ENV=production PORT=${PORT}
WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY services/${SERVICE}/package.json ./
COPY services/${SERVICE}/src ./src
COPY docker/load-secrets.js docker/healthcheck.js docker/init-db.js /opt/microshop/
USER 65532:65532
EXPOSE ${PORT}
HEALTHCHECK --interval=10s --timeout=3s --start-period=20s --retries=5 \
  CMD ["/nodejs/bin/node", "/opt/microshop/healthcheck.js"]
# The base image's entrypoint is node.
CMD ["/opt/microshop/load-secrets.js"]

# The gateway also hosts the frontend.
FROM runtime AS gateway
COPY frontend /app/frontend
ENV FRONTEND_DIR=/app/frontend

# Default target: the four backend services.
FROM runtime AS service
