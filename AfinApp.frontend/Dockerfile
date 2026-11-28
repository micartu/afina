# syntax=docker/dockerfile:1
FROM node:22-bookworm-slim AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
# NEXT_PUBLIC_* values are inlined into the browser bundle -> must be set at BUILD time
ARG NEXT_PUBLIC_BASE_URL
ARG NEXT_PUBLIC_APISERVICE_HTTP
ARG KEYCLOAK_BASE_URL
ENV NEXT_PUBLIC_BASE_URL=$NEXT_PUBLIC_BASE_URL \
    NEXT_PUBLIC_APISERVICE_HTTP=$NEXT_PUBLIC_APISERVICE_HTTP \
    KEYCLOAK_BASE_URL=$KEYCLOAK_BASE_URL \
    AFINAPPDB_URI=postgresql://postgres:postgres@127.0.0.1:5432/AfinAppDB \
    NEXT_TELEMETRY_DISABLED=1
RUN npm run build

FROM node:22-bookworm-slim AS runtime
WORKDIR /app
ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1 \
    PORT=3000 \
    HOSTNAME=0.0.0.0
COPY --from=build /app ./
EXPOSE 3000
CMD ["npx", "next", "start", "-H", "0.0.0.0", "-p", "3000"]
