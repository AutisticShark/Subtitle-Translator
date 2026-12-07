FROM --platform=$BUILDPLATFORM node:26.14.0-alpine AS frontend
WORKDIR /src
COPY web/package.json web/package-lock.json ./
RUN npm ci
COPY web/ ./
RUN npm run check && npm run build

FROM --platform=$BUILDPLATFORM golang:1.27.4-alpine AS backend
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY assets.go ./
COPY cmd/ ./cmd/
COPY internal/ ./internal/
COPY locales/ ./locales/
COPY --from=frontend /src/dist/ ./web/dist/
ARG TARGETOS=linux
ARG TARGETARCH
ARG VERSION=dev
RUN CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -trimpath \
    -ldflags="-s -w -X main.version=$VERSION" -o /out/subtitle-translator ./cmd/subtitle-translator

FROM alpine:3.24.4
RUN apk add --no-cache ca-certificates tzdata su-exec \
    && addgroup -S -g 1000 app && adduser -S -D -H -u 1000 -G app app \
    && mkdir -p /app/data && chown app:app /app/data
WORKDIR /app
ENV DATA_DIR=/app/data LISTEN_ADDR=:8000
COPY --from=backend /out/subtitle-translator /app/subtitle-translator
COPY --chmod=755 docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
EXPOSE 8000
VOLUME ["/app/data"]
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD ["/app/subtitle-translator", "-healthcheck"]
ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
CMD ["/app/subtitle-translator"]
