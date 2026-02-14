# =============================================================================
# PDFWyvern Dockerfile
# Multi-stage build: Frontend (opcional) + Go binary
# =============================================================================

# --- Stage 1: Build frontend (descomentar cuando exista ui/) ---
# FROM node:22-alpine AS ui-builder
# WORKDIR /app/ui
# COPY ui/package.json ui/package-lock.json ./
# RUN npm ci
# COPY ui/ ./
# RUN npm run build

# --- Stage 2: Build Go binary ---
FROM golang:1.25-alpine AS go-builder

# Instalar certificados y git (para go mod download)
RUN apk add --no-cache ca-certificates git

WORKDIR /app

# Copiar go.mod y go.sum primero para cachear dependencias
COPY go.mod go.sum* ./
RUN go mod download || true

# Copiar el resto del código fuente
COPY . .

# Copiar frontend compilado (descomentar cuando exista ui/)
# COPY --from=ui-builder /app/ui/dist ./ui/dist

# Build del binario
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build \
    -ldflags="-w -s" \
    -o pdfwyvern \
    ./cmd/server

# --- Stage 3: Final image ---
FROM alpine:3.21

# Certificados SSL para llamadas HTTPS (Gotenberg, S3, etc)
RUN apk add --no-cache ca-certificates tzdata

# Usuario no-root para seguridad
RUN addgroup -g 1000 pdfwyvern && \
    adduser -u 1000 -G pdfwyvern -s /bin/sh -D pdfwyvern

WORKDIR /app

# Copiar binario desde el builder
COPY --from=go-builder /app/pdfwyvern /usr/local/bin/pdfwyvern

# Cambiar a usuario no-root
USER pdfwyvern

# Puerto por defecto
EXPOSE 8080

# Health check
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD wget --no-verbose --tries=1 --spider http://localhost:8080/healthz || exit 1

ENTRYPOINT ["pdfwyvern"]