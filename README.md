# PDFWyvern

> Estado del documento: **Roadmap técnico / diseño objetivo**.
> Este README describe la arquitectura y plan de implementación deseados.
> El repositorio actual puede no contener todavía todos los módulos, endpoints o archivos aquí listados.

Servicio de generación de PDFs de alto rendimiento construido en Go, que utiliza [Gotenberg](https://gotenberg.dev) como motor de conversión. Soporta generación desde HTML y URLs, con tres modos de entrega, almacenamiento compatible con S3, y preparado para cargas altas.

## Estado actual vs objetivo

| Tipo | Descripción |
|---|---|
| **Estado actual** | Bootstrap inicial del repositorio y base de infraestructura. |
| **Objetivo** | Plataforma completa multi-tenant con auth, cola, storage, dashboard y observabilidad. |

## Arquitectura General

```
┌──────────────────┐  ┌─────────────┐
│   Dashboard UI   │  │   Clientes  │
│   (embebido en   │  │   API       │
│    el binario)   │  │             │
│                  │  │  API Key    │
│  React + Vite    │  │  + Headers  │
│  //go:embed      │  │  idempotency│
└────────┬─────────┘  └──────┬──────┘
         │  /ui/*            │ /api/v1/*
         │                   │
         │    ┌──────────────────────────┐
         │    │   Zitadel (OIDC / OAuth) │
         │    │   Login, MFA, SSO, RBAC  │
         │    │   Multi-tenancy nativa   │
         │    └────────────┬─────────────┘
         │                 │ JWT (access token)
         ▼                 ▼
┌──────────────────────────────────────────────────────────┐
│                      PDFWyvern                           │
│                                                          │
│  ┌──────────────┐  ┌────────────┐  ┌─────────────────┐  │
│  │Auth Middleware│─▶│ Rate Limit │─▶│ Router/Handlers │  │
│  │ JWT + APIKey  │  └────────────┘  └────────┬────────┘  │
│  └──────────────┘                            │           │
│                                              │           │
│                    ┌─────────────────────────┼────┐      │
│                    │                         │    │      │
│              ┌─────▼─────┐  ┌─────▼────┐ ┌──▼──────┐   │
│              │   Sync     │  │  Async   │ │  Lazy    │   │
│              │ (directo)  │  │  (cola)  │ │(on-demand)│  │
│              └─────┬──────┘  └────┬─────┘ └──┬───────┘  │
│                    │              │           │          │
│                    ▼              ▼           ▼          │
│              ┌──────────────────────────────────┐       │
│              │         Gotenberg Client         │       │
│              └──────────────┬───────────────────┘       │
│                             │                           │
│              ┌──────────────▼──────────────────┐        │
│              │         S3 Storage              │        │
│              │   (MinIO / AWS S3 / R2 / etc)  │        │
│              └─────────────────────────────────┘        │
│                                                         │
│              ┌─────────────────────────────────┐        │
│              │    PostgreSQL (metadata, jobs)  │        │
│              └─────────────────────────────────┘        │
│                                                         │
│              ┌─────────────────────────────────┐        │
│              │    Redis (rate limit, cache,    │        │
│              │    idempotencia, colas)         │        │
│              └─────────────────────────────────┘        │
└──────────────────────────────────────────────────────────┘
            │                            │
            ▼                            ▼
┌───────────────────────┐  ┌───────────────────────┐
│   Gotenberg (Docker)   │  │   Zitadel (Docker)   │
│   N instancias         │  │   Identity Provider  │
└───────────────────────┘  └───────────────────────┘
```

## Modos de Generación de PDF

### 1. Síncrono (`mode=sync`)
La petición genera el PDF inmediatamente y lo devuelve en la respuesta (o lo sube a S3 y devuelve la URL). Ideal para PDFs simples y rápidos.

### 2. Asíncrono / Cola (`mode=async`)
La petición encola un job y devuelve un `job_id` de inmediato. El PDF se genera en background por workers que consumen de la cola. El cliente puede consultar el estado del job o recibir un webhook al completarse.

### 3. Lazy / On-Demand (`mode=lazy`)
La petición registra los parámetros y devuelve una URL estable. El PDF se genera **la primera vez que alguien consulta esa URL**. Una vez generado, se cachea en S3 para peticiones subsecuentes.

---

## Estructura Objetivo del Proyecto

```
pdfwyvern/
├── cmd/
│   └── server/
│       └── main.go                 # Entrypoint
├── ui/                              # Frontend SPA (React + Vite)
│   ├── src/
│   │   ├── main.tsx
│   │   ├── App.tsx
│   │   ├── api/
│   │   │   └── client.ts            # Cliente HTTP tipado para la API
│   │   ├── hooks/
│   │   │   ├── useJobs.ts           # Query hooks (React Query)
│   │   │   ├── useTenants.ts
│   │   │   └── useGeneratePdf.ts
│   │   ├── pages/
│   │   │   ├── DashboardPage.tsx     # Métricas y resumen
│   │   │   ├── GeneratePage.tsx      # Formulario de generación de PDFs
│   │   │   ├── JobsPage.tsx          # Listado y detalle de jobs
│   │   │   ├── TenantsPage.tsx       # Gestión de tenants (admin)
│   │   │   ├── ApiKeysPage.tsx       # Gestión de API keys
│   │   │   └── SettingsPage.tsx      # Configuración general
│   │   ├── components/
│   │   │   ├── layout/
│   │   │   │   ├── Sidebar.tsx
│   │   │   │   ├── Header.tsx
│   │   │   │   └── AppShell.tsx
│   │   │   ├── pdf/
│   │   │   │   ├── HtmlEditor.tsx    # Editor HTML con preview
│   │   │   │   ├── UrlInput.tsx
│   │   │   │   ├── OptionsForm.tsx   # Papel, márgenes, orientación
│   │   │   │   ├── PdfPreview.tsx    # Visor de PDF embebido
│   │   │   │   └── ModeSelector.tsx  # Sync / Async / Lazy
│   │   │   ├── jobs/
│   │   │   │   ├── JobsTable.tsx
│   │   │   │   ├── JobStatusBadge.tsx
│   │   │   │   └── JobDetail.tsx
│   │   │   └── tenants/
│   │   │       ├── TenantForm.tsx
│   │   │       └── TenantList.tsx
│   │   └── lib/
│   │       ├── auth.ts               # Manejo de sesión / token
│   │       └── utils.ts
│   ├── index.html
│   ├── vite.config.ts
│   ├── tsconfig.json
│   ├── tailwind.config.ts
│   └── package.json
├── internal/
│   ├── config/
│   │   └── config.go               # Configuración (env vars, YAML)
│   ├── auth/
│   │   ├── zitadel.go               # Configuración del cliente Zitadel (OIDC)
│   │   ├── apikey.go                # Validación de API keys (token introspection)
│   │   ├── middleware.go            # Middleware: JWT (dashboard) + API Key (API)
│   │   └── claims.go               # Extracción de claims, roles, org_id
│   ├── ratelimit/
│   │   ├── limiter.go               # Rate limiter con Redis
│   │   └── middleware.go            # Middleware de rate limit
│   ├── idempotency/
│   │   ├── store.go                 # Store de idempotencia (Redis)
│   │   └── middleware.go            # Middleware de idempotencia
│   ├── handler/
│   │   ├── generate.go              # Handler POST /api/v1/pdf/generate
│   │   ├── job.go                   # Handler GET /api/v1/pdf/jobs/{id}
│   │   ├── render.go                # Handler GET /api/v1/pdf/render/{id}
│   │   └── health.go                # Handler GET /healthz
│   ├── domain/
│   │   ├── pdf.go                   # Entidades: PDFRequest, PDFJob, PDFDocument
│   │   └── tenant.go                # Entidades: Tenant, APIKey, configuración por tenant
│   ├── service/
│   │   ├── pdf.go                   # Lógica de negocio central
│   │   └── tenant.go                # Gestión de tenants
│   ├── gotenberg/
│   │   └── client.go                # Cliente HTTP para Gotenberg
│   ├── storage/
│   │   └── s3.go                    # Cliente S3 (upload, download, presigned URLs, lifecycle)
│   ├── queue/
│   │   ├── producer.go              # Encolar jobs
│   │   └── consumer.go              # Worker que consume y procesa jobs
│   └── repository/
│       ├── pdf_repo.go              # Repositorio de documentos PDF (PostgreSQL)
│       └── tenant_repo.go           # Repositorio de tenants (PostgreSQL)
├── migrations/
│   ├── 001_create_tenants.up.sql
│   ├── 001_create_tenants.down.sql
│   ├── 002_create_pdf_jobs.up.sql
│   └── 002_create_pdf_jobs.down.sql
├── scripts/
│   └── init-db.sh                    # Init script: crea DBs de Zitadel y PDFWyvern
├── docker-compose.yml               # PDFWyvern + Gotenberg + Zitadel + Postgres + Redis + MinIO
├── Dockerfile
├── go.mod
├── go.sum
└── README.md
```

---

## API

### Autenticación (Zitadel)

La autenticación se delega a [Zitadel](https://zitadel.com), un identity provider open-source escrito en Go con soporte nativo para OIDC, multi-tenancy, RBAC, MFA y SSO.

**Dos flujos de autenticación coexisten:**

| Flujo | Para quién | Header | Cómo funciona |
|---|---|---|---|
| **API Key** | Clientes programáticos (API) | `Authorization: Bearer <api_key>` | La API key es un token opaco registrado en Zitadel como service user. PDFWyvern lo valida via **token introspection** contra Zitadel. |
| **OIDC / JWT** | Usuarios del Dashboard UI | Cookie `httpOnly` con access token | El usuario hace login en Zitadel (hosted login page). Zitadel emite un JWT que PDFWyvern valida localmente con la JWKS pública. |

#### Modelo de Multi-tenancy con Zitadel

Cada **tenant** de PDFWyvern se mapea a una **Organization** en Zitadel:

```
Zitadel Instance
├── Organization: "Acme Corp"        ← Tenant 1
│   ├── Project: "PDFWyvern"
│   │   ├── Role: "admin"
│   │   ├── Role: "editor"
│   │   └── Role: "viewer"
│   ├── User: admin@acme.com         ← Dashboard user (human)
│   └── Service User: acme-api       ← API key (machine)
│       └── PAT: wyvern_sk_a3f8...
│
├── Organization: "StartupX"         ← Tenant 2
│   ├── Project: "PDFWyvern"
│   ├── User: dev@startupx.io
│   └── Service User: startupx-api
│       └── PAT: wyvern_sk_b7c1...
```

- **Human users** → login via OIDC (email/password, SSO, MFA) para el Dashboard.
- **Service users** → Personal Access Tokens (PAT) usados como API keys.
- **Roles** (`admin`, `editor`, `viewer`) se asignan por organización y se incluyen en el JWT como claims.
- El `org_id` del token se usa para resolver el tenant en PDFWyvern.

#### Middleware de Auth en Go

```go
// internal/auth/middleware.go
// Pseudocódigo de referencia de diseño (no implementación final exacta).
func AuthMiddleware(zitadelDomain, projectID string) func(http.Handler) http.Handler {
    // Inicializar verificador OIDC con JWKS de Zitadel
    keySet := oidc.NewRemoteKeySet(ctx, zitadelDomain+"/.well-known/openid-configuration")

    return func(next http.Handler) http.Handler {
        return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
            token := extractBearerToken(r)

            // Intentar validar como JWT (dashboard users)
            claims, err := verifyJWT(token, keySet, projectID)
            if err != nil {
                // Fallback: validar como API key via introspection
                claims, err = introspectToken(token, zitadelDomain)
                if err != nil {
                    http.Error(w, "unauthorized", http.StatusUnauthorized)
                    return
                }
            }

            // Inyectar tenant_id (org_id de Zitadel) y roles en context
            ctx := context.WithValue(r.Context(), tenantKey, claims.OrgID)
            ctx = context.WithValue(ctx, rolesKey, claims.Roles)
            next.ServeHTTP(w, r.WithContext(ctx))
        })
    }
}
```

#### Registro de Tenants

Cuando se crea un tenant desde el Dashboard:
1. Se crea una **Organization** en Zitadel via la [Management API](https://zitadel.com/docs/apis/resources/mgmt).
2. Se crea un **Project** "PDFWyvern" dentro de la org con los roles definidos.
3. Se crea el registro en la tabla `tenants` de PostgreSQL con el `zitadel_org_id`.
4. Se puede crear un **Service User** + **PAT** (API key) automáticamente.

Cada API key pertenece a un **tenant** (organización de Zitadel) con su propia configuración (rate limits, TTL de almacenamiento, bucket S3, etc).

### Idempotencia

Para garantizar idempotencia, el cliente envía un header:

```
Idempotency-Key: <uuid-único>
```

Si el servidor ya procesó una petición con esa key, devuelve la misma respuesta sin re-procesar. Las keys de idempotencia expiran tras 24 horas (configurable).

**Implementación:** Redis con `SET NX EX`. Al recibir una petición:
1. Intentar `SET idempotency:{key} "processing" NX EX 86400`.
2. Si la key ya existe, consultar el resultado almacenado y devolverlo.
3. Si es nueva, procesar la petición y almacenar el resultado.

### Rate Limiting

Rate limit por API key usando el algoritmo **sliding window** en Redis.

Headers de respuesta:
```
X-RateLimit-Limit: 100
X-RateLimit-Remaining: 95
X-RateLimit-Reset: 1700000000
```

Configurable por tenant: requests por minuto, requests por hora, concurrencia máxima.

---

### Endpoints

#### `POST /api/v1/pdf/generate`

Genera un PDF. El campo `mode` determina el comportamiento.

**Request (JSON):**
```json
{
  "mode": "sync | async | lazy",
  "source": {
    "type": "html | url",
    "html": "<html>...</html>",
    "url": "https://example.com"
  },
  "options": {
    "paper_width": 8.5,
    "paper_height": 11,
    "margin_top": 0.4,
    "margin_bottom": 0.4,
    "margin_left": 0.4,
    "margin_right": 0.4,
    "landscape": false,
    "print_background": true,
    "scale": 1.0,
    "wait_delay": "2s",
    "wait_expression": "window.ready === true",
    "extra_http_headers": {
      "Cookie": "session=abc123"
    }
  },
  "storage": {
    "upload": true,
    "ttl": "72h",
    "filename": "invoice-2025-001"
  },
  "webhook": {
    "url": "https://myapp.com/webhooks/pdf-ready",
    "headers": {
      "Authorization": "Bearer webhook-secret"
    }
  }
}
```

**Respuesta `mode=sync`** (200):
```json
{
  "id": "550e8400-e29b-41d4-a716-446655440000",
  "status": "completed",
  "download_url": "https://s3.example.com/pdfs/550e8400.pdf?X-Amz-Signature=...",
  "expires_at": "2025-01-15T10:30:00Z",
  "created_at": "2025-01-12T10:30:00Z"
}
```

Si `storage.upload` es `false`, el PDF se devuelve directamente como `application/pdf` en el body.

**Respuesta `mode=async`** (202):
```json
{
  "id": "550e8400-e29b-41d4-a716-446655440000",
  "status": "queued",
  "poll_url": "/api/v1/pdf/jobs/550e8400-e29b-41d4-a716-446655440000",
  "created_at": "2025-01-12T10:30:00Z"
}
```

**Respuesta `mode=lazy`** (201):
```json
{
  "id": "550e8400-e29b-41d4-a716-446655440000",
  "status": "pending",
  "render_url": "/api/v1/pdf/render/550e8400-e29b-41d4-a716-446655440000",
  "created_at": "2025-01-12T10:30:00Z"
}
```

#### `GET /api/v1/pdf/jobs/{id}`

Consultar estado de un job asíncrono.

**Respuesta (200):**
```json
{
  "id": "550e8400-e29b-41d4-a716-446655440000",
  "status": "completed | queued | processing | failed",
  "download_url": "https://s3.example.com/pdfs/550e8400.pdf?...",
  "error": null,
  "created_at": "2025-01-12T10:30:00Z",
  "completed_at": "2025-01-12T10:30:05Z"
}
```

#### `GET /api/v1/pdf/render/{id}`

URL estable para el modo **lazy**. La primera vez genera el PDF y lo devuelve (y opcionalmente lo cachea en S3). Las siguientes veces sirve el PDF cacheado.

Devuelve `application/pdf` directamente o `302 redirect` al presigned URL de S3.

#### `GET /healthz`

Health check. No requiere autenticación.

---

## Modelo de Datos

### Tabla `tenants`
```sql
CREATE TABLE tenants (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    zitadel_org_id  TEXT NOT NULL UNIQUE,      -- ID de Organization en Zitadel
    name            TEXT NOT NULL,
    rate_limit_rpm  INT NOT NULL DEFAULT 60,
    rate_limit_rph  INT NOT NULL DEFAULT 1000,
    max_concurrency INT NOT NULL DEFAULT 5,
    storage_bucket  TEXT NOT NULL DEFAULT 'pdfwyvern-default',
    storage_ttl     INTERVAL NOT NULL DEFAULT '168 hours',  -- 7 días por defecto
    storage_private BOOLEAN NOT NULL DEFAULT false,
    webhook_secret  TEXT,
    active          BOOLEAN NOT NULL DEFAULT true,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_tenants_zitadel_org ON tenants(zitadel_org_id);
```

> **Nota**: Ya no se almacena `api_key_hash` en esta tabla. Las API keys (PATs) las gestiona Zitadel. El campo `zitadel_org_id` es el vínculo entre el tenant de PDFWyvern y la organización de Zitadel.

### Tabla `pdf_jobs`
```sql
CREATE TABLE pdf_jobs (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id       UUID NOT NULL REFERENCES tenants(id),
    idempotency_key TEXT,
    mode            TEXT NOT NULL CHECK (mode IN ('sync', 'async', 'lazy')),
    status          TEXT NOT NULL DEFAULT 'pending'
                        CHECK (status IN ('pending', 'queued', 'processing', 'completed', 'failed')),
    source_type     TEXT NOT NULL CHECK (source_type IN ('html', 'url')),
    source_data     TEXT NOT NULL,       -- HTML o URL
    options         JSONB NOT NULL DEFAULT '{}',
    storage_key     TEXT,                -- Key en S3 del PDF generado
    storage_ttl     INTERVAL,
    error           TEXT,
    webhook_url     TEXT,
    webhook_headers JSONB,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    completed_at    TIMESTAMPTZ,
    expires_at      TIMESTAMPTZ,

    UNIQUE (tenant_id, idempotency_key)
);

CREATE INDEX idx_pdf_jobs_status ON pdf_jobs(status) WHERE status IN ('queued', 'processing');
CREATE INDEX idx_pdf_jobs_tenant ON pdf_jobs(tenant_id);
CREATE INDEX idx_pdf_jobs_expires ON pdf_jobs(expires_at) WHERE expires_at IS NOT NULL;
```

---

## Cola de Trabajos

Se utiliza **Redis Streams** (o como alternativa, [River](https://github.com/riverqueue/river) para una cola basada en PostgreSQL).

### Flujo Async:

1. El handler crea el registro en `pdf_jobs` con `status=queued`.
2. Publica un mensaje en el stream de Redis con el `job_id`.
3. N workers (goroutines) consumen del stream en un consumer group.
4. Cada worker:
   - Marca el job como `processing`.
   - Llama a Gotenberg.
   - Sube el PDF a S3.
   - Marca el job como `completed` con la `storage_key`.
   - Envía webhook si está configurado.
   - Si falla, marca como `failed` con el error. Retry configurable.

### Workers:

```go
// Pseudocódigo de referencia de diseño (no implementación final exacta).
type WorkerPool struct {
    numWorkers  int
    queue       Queue
    gotenberg   *gotenberg.Client
    storage     *storage.S3Client
    repo        *repository.PDFRepo
}
```

Número de workers configurable. Cada worker procesa un job a la vez. Para cargas altas, escalar horizontalmente (más instancias de PDFWyvern, mismo consumer group de Redis).

---

## Almacenamiento S3

### Configuración por Tenant

Cada tenant tiene:
- **`storage_bucket`**: Bucket dedicado o compartido.
- **`storage_ttl`**: Tiempo de vida de los PDFs (ej: 24h, 7d, 30d). Se aplica como `expires_at` en el job y como S3 object lifecycle o limpieza periódica.
- **`storage_private`**: Si es `true`, los PDFs se sirven con presigned URLs de corta duración. Si es `false`, pueden tener acceso público.

### Limpieza con TTL

Dos estrategias complementarias:
1. **S3 Lifecycle Rules** por prefix (si cada tenant tiene su propio prefix/bucket).
2. **Job de limpieza periódico**: una goroutine que consulta `pdf_jobs` con `expires_at < now()`, elimina los objetos de S3 y marca los registros como expirados.

### Organización de objetos

```
s3://bucket/{tenant_id}/{year}/{month}/{job_id}.pdf
```

---

## Configuración

Variables de entorno (o archivo YAML):

```yaml
server:
  port: 8080
  read_timeout: 30s
  write_timeout: 120s       # PDFs grandes necesitan tiempo

zitadel:
  domain: "http://zitadel:8080"       # URL de la instancia de Zitadel
  project_id: "123456789"             # Project ID de PDFWyvern en Zitadel
  client_id: "pdfwyvern-dashboard"    # Client ID para OIDC (dashboard)
  client_secret: "secret"             # Client secret para introspection
  admin_service_account:              # Service account para Management API
    key_path: "/etc/pdfwyvern/zitadel-sa.json"

gotenberg:
  url: "http://gotenberg:3000"
  timeout: 60s
  max_retries: 3

database:
  url: "postgres://user:pass@localhost:5432/pdfwyvern?sslmode=disable"
  max_open_conns: 25
  max_idle_conns: 10

redis:
  url: "redis://localhost:6379/0"
  idempotency_ttl: 24h

storage:
  endpoint: "http://minio:9000"       # Compatible S3
  region: "us-east-1"
  access_key: "minioadmin"
  secret_key: "minioadmin"
  default_bucket: "pdfwyvern"
  use_path_style: true                # Para MinIO

workers:
  count: 5
  max_retries: 3
  retry_delay: 5s

cleanup:
  interval: 1h                        # Cada cuánto buscar PDFs expirados
```

---

## Dependencias Principales

| Paquete | Uso |
|---|---|
| `net/http` (stdlib) | Router HTTP (o [chi](https://github.com/go-chi/chi)) |
| `github.com/zitadel/zitadel-go/v3` | SDK oficial de Zitadel (OIDC, introspection, Management API) |
| `github.com/zitadel/oidc/v3` | Verificación de JWTs y OIDC flows |
| `github.com/jackc/pgx/v5` | Driver PostgreSQL |
| `github.com/redis/go-redis/v9` | Cliente Redis |
| `github.com/aws/aws-sdk-go-v2` | Cliente S3 |
| `github.com/google/uuid` | Generación de UUIDs |
| `github.com/sethvargo/go-envconfig` | Configuración desde env vars |
| `golang.org/x/time/rate` | Rate limiting (fallback local) |

---

## Docker Compose

Compose carga automáticamente variables desde `./.env` (mismo directorio del `docker-compose.yaml`).

Uso recomendado:

```bash
cp .env.example .env
# edita .env con tus valores
docker compose up --build
```

El `docker-compose.yaml` usa `${VAR:-default}`, así que si una variable no existe en `.env`, se usa el valor por defecto.

```yaml
services:
  pdfwyvern:
    build: .
    ports:
      - "8080:8080"
    environment:
      - GOTENBERG_URL=http://gotenberg:3000
      - DATABASE_URL=postgres://pdfwyvern:secret@postgres:5432/pdfwyvern?sslmode=disable
      - REDIS_URL=redis://redis:6379/0
      - S3_ENDPOINT=http://minio:9000
      - S3_ACCESS_KEY=minioadmin
      - S3_SECRET_KEY=minioadmin
      - ZITADEL_DOMAIN=http://zitadel:8080
      - ZITADEL_PROJECT_ID=${ZITADEL_PROJECT_ID}
      - ZITADEL_CLIENT_ID=${ZITADEL_CLIENT_ID}
      - ZITADEL_CLIENT_SECRET=${ZITADEL_CLIENT_SECRET}
    depends_on:
      zitadel:
        condition: service_healthy
      gotenberg:
        condition: service_started
      postgres:
        condition: service_started
      redis:
        condition: service_started
      minio:
        condition: service_started

  zitadel:
    image: ghcr.io/zitadel/zitadel:latest
    command: start-from-init --masterkeyFromEnv --tlsMode disabled
    ports:
      - "8081:8080"       # UI de Zitadel en :8081 (PDFWyvern usa :8080)
    environment:
      ZITADEL_DATABASE_POSTGRES_HOST: postgres
      ZITADEL_DATABASE_POSTGRES_PORT: 5432
      ZITADEL_DATABASE_POSTGRES_DATABASE: zitadel
      ZITADEL_DATABASE_POSTGRES_USER_USERNAME: zitadel
      ZITADEL_DATABASE_POSTGRES_USER_PASSWORD: zitadel-secret
      ZITADEL_DATABASE_POSTGRES_USER_SSL_MODE: disable
      ZITADEL_DATABASE_POSTGRES_ADMIN_USERNAME: postgres_admin
      ZITADEL_DATABASE_POSTGRES_ADMIN_PASSWORD: postgres_admin_secret
      ZITADEL_DATABASE_POSTGRES_ADMIN_SSL_MODE: disable
      ZITADEL_EXTERNALSECURE: "false"
      ZITADEL_EXTERNALPORT: 8081
      ZITADEL_EXTERNALDOMAIN: localhost
      ZITADEL_FIRSTINSTANCE_ORG_HUMAN_USERNAME: admin@pdfwyvern.local
      ZITADEL_FIRSTINSTANCE_ORG_HUMAN_PASSWORD: "Admin123!"
      ZITADEL_MASTERKEY: "MasterkeyNeedsToHave32Characters"
    depends_on:
      postgres:
        condition: service_started
    healthcheck:
      test: ["CMD", "/app/zitadel", "ready"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 30s

  gotenberg:
    image: gotenberg/gotenberg:8
    ports:
      - "3000:3000"
    deploy:
      replicas: 3       # Múltiples instancias para carga alta

  postgres:
    image: postgres:17
    environment:
      POSTGRES_USER: postgres_admin
      POSTGRES_PASSWORD: postgres_admin_secret
    volumes:
      - pgdata:/var/lib/postgresql/data
      # Init script para crear ambas DBs
      - ./scripts/init-db.sh:/docker-entrypoint-initdb.d/init-db.sh

  redis:
    image: redis:7-alpine
    volumes:
      - redisdata:/data

  minio:
    image: minio/minio
    command: server /data --console-address ":9001"
    ports:
      - "9000:9000"
      - "9001:9001"
    environment:
      MINIO_ROOT_USER: minioadmin
      MINIO_ROOT_PASSWORD: minioadmin
    volumes:
      - miniodata:/data

volumes:
  pgdata:
  redisdata:
  miniodata:
```

> **Nota**: Zitadel y PDFWyvern comparten la misma instancia de PostgreSQL pero usan bases de datos separadas (`zitadel` y `pdfwyvern`). El script `scripts/init-db.sh` crea ambas:
> ```bash
> #!/bin/bash
> psql -U postgres_admin -c "CREATE USER zitadel WITH PASSWORD 'zitadel-secret';"
> psql -U postgres_admin -c "CREATE DATABASE zitadel OWNER zitadel;"
> psql -U postgres_admin -c "CREATE USER pdfwyvern WITH PASSWORD 'secret';"
> psql -U postgres_admin -c "CREATE DATABASE pdfwyvern OWNER pdfwyvern;"
> ```

---

## Consideraciones para Alta Carga

### Escalado Horizontal
- **PDFWyvern**: Stateless. Escalar con N réplicas detrás de un load balancer.
- **Gotenberg**: Cada instancia usa un solo Chromium con lock interno. Escalar a N instancias y hacer round-robin desde PDFWyvern (o usar un pool de URLs de Gotenberg).
- **Workers**: Usar Redis consumer groups para que múltiples workers/instancias compitan por jobs sin duplicar trabajo.

### Pool de Gotenberg
El cliente de Gotenberg mantiene un pool de URLs de instancias y distribuye las peticiones:

```go
type GotenbergPool struct {
    urls    []string
    current atomic.Uint64
}

func (p *GotenbergPool) Next() string {
    idx := p.current.Add(1) % uint64(len(p.urls))
    return p.urls[idx]
}
```

### Circuit Breaker
Si Gotenberg falla repetidamente, se activa un circuit breaker para evitar saturar el sistema. Usar `sony/gobreaker` o similar.

### Timeouts
- Timeout de Gotenberg por petición: 60s (configurable).
- Timeout del handler sync: ligeramente mayor que Gotenberg.
- Timeout de workers: más permisivo ya que no bloquean al cliente.

### Retries
Jobs asíncronos se reintentan hasta N veces con backoff exponencial. El estado de retry se registra en `pdf_jobs`.

---

## Flujos Detallados

### Sync
```
Cliente ──POST──▶ Auth (JWT/APIKey via Zitadel) ──▶ RateLimit ──▶ Idempotency ──▶ Handler
                                                            │
                                                    ┌───────▼───────┐
                                                    │ Llama Gotenberg│
                                                    │ directamente   │
                                                    └───────┬───────┘
                                                            │
                                                    ┌───────▼───────┐
                                                    │ Upload S3      │
                                                    │ (si storage)   │
                                                    └───────┬───────┘
                                                            │
                                                    ◀───────┘
                                               PDF o URL de descarga
```

### Async
```
Cliente ──POST──▶ Auth (JWT/APIKey via Zitadel) ──▶ RateLimit ──▶ Idempotency ──▶ Handler
                                                            │
                                                    ┌───────▼───────┐
                                                    │ Crear job en DB│
                                                    │ Encolar Redis  │
                                                    └───────┬───────┘
                                                            │
                                                    ◀───────┘
                                               202 + job_id + poll_url
                                                    ...
Worker ◀── Redis Stream ──▶ Gotenberg ──▶ S3 ──▶ Update DB ──▶ Webhook
```

### Lazy
```
Cliente ──POST──▶ Auth (JWT/APIKey via Zitadel) ──▶ RateLimit ──▶ Idempotency ──▶ Handler
                                                            │
                                                    ┌───────▼───────┐
                                                    │ Crear job en DB│
                                                    │ status=pending │
                                                    └───────┬───────┘
                                                            │
                                                    ◀───────┘
                                               201 + render_url

                        ... tiempo después ...

Alguien ──GET render_url──▶ Handler
                              │
                     ┌────────▼────────┐    ┌──────────────┐
                     │ ¿Ya existe PDF?  │───▶│ Servir de S3 │
                     └────────┬────────┘    └──────────────┘
                              │ No
                     ┌────────▼────────┐
                     │ Generar con      │
                     │ Gotenberg + S3   │
                     └────────┬────────┘
                              │
                     ◀────────┘
                   PDF (stream o redirect)
```

---

## Orden de Implementación Sugerido

1. **Infraestructura base**: `config`, `cmd/server/main.go`, docker-compose (incluyendo Zitadel), health check.
2. **Zitadel setup**: Configurar instancia, crear proyecto, definir roles, crear primer service user.
3. **Auth middleware**: Integrar `zitadel-go` para validación de JWT + token introspection para API keys.
4. **Cliente Gotenberg**: Convertir HTML y URL a PDF.
5. **Modo Sync**: Handler + Gotenberg directo sin storage.
6. **Storage S3**: Upload, download, presigned URLs.
7. **Modelo de datos**: Migraciones, repositorios, entidad de jobs y tenants (con `zitadel_org_id`).
8. **Idempotencia**: Middleware con Redis.
9. **Rate Limiting**: Middleware con Redis, sliding window.
10. **Modo Async**: Cola con Redis Streams, workers, polling endpoint.
11. **Modo Lazy**: Registro + generación on-demand en render endpoint.
12. **TTL y limpieza**: Expiración por tenant, cleanup job.
13. **Webhooks**: Notificaciones al completar jobs.
14. **Circuit breaker y retries**: Resiliencia en llamadas a Gotenberg.
15. **Observabilidad**: Métricas Prometheus, structured logging, tracing.
16. **UI Client**: Dashboard con OIDC login (Zitadel), embebido en el binario de Go.

---

## UI Client (Dashboard)

El servicio incluye un cliente web embebido directamente en el binario de Go usando `//go:embed`. Esto permite tener un **single binary deployment** sin necesidad de servir el frontend por separado.

### Stack del Frontend

| Tecnología | Uso |
|---|---|
| [React 19](https://react.dev) | Framework UI |
| [Vite](https://vite.dev) | Build tool y dev server |
| [TypeScript](https://www.typescriptlang.org) | Tipado estático |
| [Tailwind CSS v4](https://tailwindcss.com) | Estilos utilitarios |
| [shadcn/ui](https://ui.shadcn.com) | Componentes UI (basado en Radix) |
| [TanStack Router](https://tanstack.com/router) | Routing tipo file-based con tipado |
| [TanStack Query](https://tanstack.com/query) | Data fetching, cache, polling |
| [Monaco Editor](https://microsoft.github.io/monaco-editor/) | Editor HTML con syntax highlight |
| [react-pdf](https://github.com/wojtekmaj/react-pdf) | Visor de PDFs embebido |

### Embedding en Go

El frontend compilado se embebe en el binario:

```go
package ui

import "embed"

//go:embed all:dist
// Ejemplo de diseño objetivo para embedding del frontend.
var DistFS embed.FS
```

El servidor lo monta con fallback a `index.html` para SPA routing:

```go
func RegisterUI(mux *http.ServeMux) {
    distFS, _ := fs.Sub(ui.DistFS, "dist")
    fileServer := http.FileServer(http.FS(distFS))

    mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
        // Intentar servir archivo estático
        path := r.URL.Path
        if path == "/" {
            path = "/index.html"
        }

        f, err := distFS.Open(strings.TrimPrefix(path, "/"))
        if err != nil {
            // SPA fallback: cualquier ruta no-API sirve index.html
            r.URL.Path = "/"
            fileServer.ServeHTTP(w, r)
            return
        }
        f.Close()
        fileServer.ServeHTTP(w, r)
    })
}
```

### Páginas del Dashboard

#### 1. Dashboard (Home)

Vista general con métricas del servicio:

```
┌──────────────────────────────────────────────────────────┐
│  PDFWyvern Dashboard                            👤 Admin │
├──────────┬───────────────────────────────────────────────┤
│          │                                               │
│ 📊 Dashboard│  ┌─────────┐ ┌─────────┐ ┌─────────┐     │
│ 📄 Generate │  │  1,247  │ │   42    │ │   3     │     │
│ 📋 Jobs     │  │ Total   │ │ Queued  │ │ Failed  │     │
│ 👥 Tenants  │  │ PDFs    │ │ Jobs    │ │ Today   │     │
│ 🔑 API Keys │  └─────────┘ └─────────┘ └─────────┘     │
│ ⚙️ Settings │                                            │
│          │  ┌───────────────────────────────────────┐    │
│          │  │ Jobs por hora (gráfico de barras)     │    │
│          │  │ ████ ██ ████████ ██ ███ █████████     │    │
│          │  └───────────────────────────────────────┘    │
│          │                                               │
│          │  ┌───────────────────────────────────────┐    │
│          │  │ Últimos Jobs                          │    │
│          │  │ ┌──────┬──────┬────────┬───────────┐  │    │
│          │  │ │ ID   │ Mode │ Status │ Created   │  │    │
│          │  │ ├──────┼──────┼────────┼───────────┤  │    │
│          │  │ │ a3f..│ sync │ ✅ done│ 2 min ago │  │    │
│          │  │ │ b7c..│ async│ ⏳ queue│ 5 min ago │  │    │
│          │  │ │ e1d..│ lazy │ 🕐 pend│ 12min ago │  │    │
│          │  │ └──────┴──────┴────────┴───────────┘  │    │
│          │  └───────────────────────────────────────┘    │
└──────────┴───────────────────────────────────────────────┘
```

#### 2. Generate (Formulario de generación)

Formulario interactivo para generar PDFs con preview en vivo:

```
┌──────────────────────────────────────────────────────────┐
│ Generate PDF                                             │
├──────────┬───────────────────────────────────────────────┤
│          │                                               │
│ Sidebar  │  Source ──────────────────────────────────     │
│          │  ┌──────────┐ ┌──────────┐                    │
│          │  │ 🔘 HTML  │ │ ○  URL   │                    │
│          │  └──────────┘ └──────────┘                    │
│          │                                               │
│          │  ┌─── Monaco Editor ──────────────────────┐   │
│          │  │ <html>                                 │   │
│          │  │   <body>                               │   │
│          │  │     <h1>Invoice #2025-001</h1>         │   │
│          │  │     <p>Total: $1,250.00</p>            │   │
│          │  │   </body>                              │   │
│          │  │ </html>                                │   │
│          │  └────────────────────────────────────────┘   │
│          │                                               │
│          │  Mode ────────────────────────────────────     │
│          │  ┌────────┐ ┌─────────┐ ┌────────┐            │
│          │  │ ● Sync │ │ ○ Async │ │ ○ Lazy │            │
│          │  └────────┘ └─────────┘ └────────┘            │
│          │                                               │
│          │  Options ─────────────────────────────────     │
│          │  Paper: [Letter ▼]  Orientation: [Portrait ▼] │
│          │  Margins: T[0.4] B[0.4] L[0.4] R[0.4]        │
│          │  ☑ Print background   Scale: [1.0]            │
│          │  Wait delay: [____]   Upload to S3: ☑         │
│          │  TTL: [72h ▼]  Filename: [invoice-2025-001]   │
│          │                                               │
│          │        ┌──────────────────────┐                │
│          │        │  🚀 Generate PDF     │                │
│          │        └──────────────────────┘                │
│          │                                               │
│          │  Preview ─────────────────────────────────     │
│          │  ┌────────────────────────────────────────┐   │
│          │  │                                        │   │
│          │  │   Rendered PDF preview (react-pdf)     │   │
│          │  │                                        │   │
│          │  │   ┌──────────────────────────┐         │   │
│          │  │   │ Invoice #2025-001        │         │   │
│          │  │   │ Total: $1,250.00         │         │   │
│          │  │   └──────────────────────────┘         │   │
│          │  │                                        │   │
│          │  │   [⬇️ Download] [📋 Copy URL]          │   │
│          │  └────────────────────────────────────────┘   │
└──────────┴───────────────────────────────────────────────┘
```

#### 3. Jobs (Listado y monitoreo)

Tabla con filtros, búsqueda y auto-refresh para jobs en cola:

```
┌──────────────────────────────────────────────────────────┐
│ Jobs                                                     │
├──────────┬───────────────────────────────────────────────┤
│          │                                               │
│ Sidebar  │  Filters ────────────────────────────────     │
│          │  Status: [All ▼] Mode: [All ▼] 🔍 [Search..]│
│          │  ☑ Auto-refresh (5s)                          │
│          │                                               │
│          │  ┌──────────────────────────────────────────┐ │
│          │  │ ID       │Mode │Status │Size  │Created   │ │
│          │  ├──────────┼─────┼───────┼──────┼──────────│ │
│          │  │ a3f8c... │sync │✅ done│ 245KB│ 2min ago │ │
│          │  │ b7ca1... │async│⏳ proc│  --  │ 3min ago │ │
│          │  │ c92de... │async│📋 queue│ --  │ 4min ago │ │
│          │  │ d1f4a... │lazy │🕐 pend│  --  │ 8min ago │ │
│          │  │ e5b23... │sync │❌ fail│  --  │ 15m ago  │ │
│          │  └──────────────────────────────────────────┘ │
│          │  Showing 1-20 of 1,247    [< 1 2 3 ... 63 >] │
│          │                                               │
│          │  ── Job Detail (click para expandir) ───────  │
│          │  ID: b7ca1-...                                │
│          │  Status: processing → polling...              │
│          │  Source: HTML (2.3 KB)                         │
│          │  Options: Letter, Portrait, margins 0.4       │
│          │  Created: 2025-01-12 10:30:00                 │
│          │  Webhook: https://myapp.com/hooks/pdf ✅ sent │
│          │  [📄 View PDF] [🔄 Retry] [📋 Copy render URL]│
└──────────┴───────────────────────────────────────────────┘
```

#### 4. Tenants (Admin)

CRUD de tenants con configuración de rate limits, storage y TTL:

```
┌──────────────────────────────────────────────────────────┐
│ Tenants                                    [+ New Tenant]│
├──────────┬───────────────────────────────────────────────┤
│          │                                               │
│ Sidebar  │  ┌────────────────────────────────────────┐   │
│          │  │ Name       │RPM │Bucket    │TTL  │Active│  │
│          │  ├────────────┼────┼──────────┼─────┼──────│  │
│          │  │ Acme Corp  │ 100│acme-pdfs │ 30d │  ✅  │  │
│          │  │ StartupX   │  30│default   │  7d │  ✅  │  │
│          │  │ Internal   │ 500│internal  │ 90d │  ✅  │  │
│          │  └────────────────────────────────────────┘   │
│          │                                               │
│          │  ── Edit Tenant ────────────────────────────   │
│          │  Name: [Acme Corp        ]                    │
│          │  Rate Limits:                                  │
│          │    RPM: [100]  RPH: [2000]  Concurrency: [10] │
│          │  Storage:                                      │
│          │    Bucket: [acme-pdfs    ]                     │
│          │    TTL:    [30d ▼]                              │
│          │    Private: ☑                                   │
│          │  Webhook Secret: [••••••••••] 👁                │
│          │           [Save]  [Deactivate]                  │
└──────────┴───────────────────────────────────────────────┘
```

#### 5. API Keys

Gestión de API keys por tenant con creación, revocación y copia:

```
┌──────────────────────────────────────────────────────────┐
│ API Keys                                 [+ Generate Key]│
├──────────┬───────────────────────────────────────────────┤
│          │                                               │
│ Sidebar  │  ┌────────────────────────────────────────┐   │
│          │  │ Key          │Tenant     │Created │Status│ │
│          │  ├──────────────┼───────────┼────────┼──────│ │
│          │  │ wyvern_a3f8..│Acme Corp  │ Jan 10 │ ✅   │ │
│          │  │ wyvern_b7c1..│StartupX   │ Jan 8  │ ✅   │ │
│          │  │ wyvern_old1..│Internal   │ Dec 1  │ ⛔   │ │
│          │  └────────────────────────────────────────┘   │
│          │                                               │
│          │  ── New Key Generated ──────────────────────   │
│          │  ┌──────────────────────────────────────────┐ │
│          │  │ ⚠️  Copy now. Won't be shown again.      │ │
│          │  │                                          │ │
│          │  │ wyvern_sk_a3f8c92de1f4ab7ca1e5b23d...    │ │
│          │  │                                  [📋 Copy]│ │
│          │  └──────────────────────────────────────────┘ │
└──────────┴───────────────────────────────────────────────┘
```

### API Endpoints del Dashboard (internos)

El UI necesita endpoints adicionales bajo `/api/v1/admin/` protegidos con un rol de administrador:

```
GET    /api/v1/admin/stats                  # Métricas del dashboard
GET    /api/v1/admin/jobs?status=&mode=&p=  # Listar jobs con filtros y paginación
GET    /api/v1/admin/jobs/{id}              # Detalle de un job
POST   /api/v1/admin/jobs/{id}/retry        # Reintentar un job fallido
GET    /api/v1/admin/tenants                # Listar tenants
POST   /api/v1/admin/tenants               # Crear tenant
PUT    /api/v1/admin/tenants/{id}           # Actualizar tenant
DELETE /api/v1/admin/tenants/{id}           # Desactivar tenant
GET    /api/v1/admin/api-keys              # Listar API keys
POST   /api/v1/admin/api-keys             # Generar nueva API key
DELETE /api/v1/admin/api-keys/{id}         # Revocar API key
```

### Autenticación del Dashboard (Zitadel OIDC)

El dashboard delega la autenticación completamente a Zitadel via **OIDC Authorization Code Flow con PKCE**:

```
┌─────────┐     ┌──────────────┐     ┌──────────┐
│ Browser │     │  PDFWyvern   │     │ Zitadel  │
│ (React) │     │  (Go API)    │     │ (OIDC)   │
└────┬────┘     └──────┬───────┘     └────┬─────┘
     │                 │                   │
     │  Click "Login"  │                   │
     ├────────────────▶│                   │
     │                 │                   │
     │  302 → Zitadel /authorize           │
     │◀────────────────┤                   │
     │                 │                   │
     │  Login page (email, MFA, SSO)       │
     ├────────────────────────────────────▶│
     │                 │                   │
     │  302 → /callback?code=...           │
     │◀────────────────────────────────────┤
     │                 │                   │
     │  /callback      │                   │
     ├────────────────▶│                   │
     │                 │  Exchange code    │
     │                 ├──────────────────▶│
     │                 │  {access_token,   │
     │                 │   id_token,       │
     │                 │   refresh_token}  │
     │                 │◀──────────────────┤
     │                 │                   │
     │  Set httpOnly   │                   │
     │  cookie + 200   │                   │
     │◀────────────────┤                   │
     │                 │                   │
     │  GET /api/v1/admin/* (con cookie)   │
     ├────────────────▶│                   │
     │                 │ Validar JWT local │
     │  200 + data     │ (JWKS cached)    │
     │◀────────────────┤                   │
```

1. El usuario hace click en "Login" → el frontend redirige a Zitadel.
2. Zitadel maneja login (email/password, Google SSO, MFA, passkeys — todo configurable).
3. Zitadel redirige de vuelta a `/auth/callback` con un `code`.
4. PDFWyvern intercambia el `code` por tokens y establece una `httpOnly` cookie segura.
5. Las peticiones al API admin incluyen la cookie → PDFWyvern valida el JWT localmente.
6. Los claims del JWT contienen: `sub`, `org_id`, `roles` → se usa para RBAC y resolver el tenant.

**Roles disponibles:**
- `admin` — CRUD completo de tenants, API keys, jobs. Ve todas las organizaciones.
- `editor` — Puede generar PDFs, ver jobs, pero no gestionar tenants.
- `viewer` — Solo lectura del dashboard y jobs de su organización.

**Setup inicial del primer admin:**
El docker-compose configura el primer usuario admin automáticamente via `ZITADEL_FIRSTINSTANCE_ORG_HUMAN_*`. Después se gestionan usuarios desde la UI de Zitadel (`http://localhost:8081`).

#### Frontend: OIDC con React

```typescript
// ui/src/lib/auth.ts
const ZITADEL_AUTHORITY = import.meta.env.VITE_ZITADEL_AUTHORITY
const CLIENT_ID = import.meta.env.VITE_ZITADEL_CLIENT_ID

export async function login() {
  const codeVerifier = generateCodeVerifier()
  const codeChallenge = await generateCodeChallenge(codeVerifier)
  sessionStorage.setItem('pkce_verifier', codeVerifier)

  const params = new URLSearchParams({
    client_id: CLIENT_ID,
    redirect_uri: `${window.location.origin}/auth/callback`,
    response_type: 'code',
    scope: 'openid profile email urn:zitadel:iam:org:id',
    code_challenge: codeChallenge,
    code_challenge_method: 'S256',
  })

  window.location.href = `${ZITADEL_AUTHORITY}/oauth/v2/authorize?${params}`
}

export async function handleCallback(code: string) {
  // Enviar code al backend para intercambiar por tokens
  const res = await fetch('/auth/callback', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      code,
      code_verifier: sessionStorage.getItem('pkce_verifier'),
    }),
  })
  sessionStorage.removeItem('pkce_verifier')
  return res.ok
}
```

### TanStack Query — Data Fetching

Ejemplo de hook para listar jobs con polling automático:

```typescript
// hooks/useJobs.ts
import { useQuery } from '@tanstack/react-query'
import { api } from '../api/client'

export function useJobs(filters: JobFilters) {
  return useQuery({
    queryKey: ['jobs', filters],
    queryFn: () => api.getJobs(filters),
    refetchInterval: filters.autoRefresh ? 5000 : false,
  })
}

export function useJobDetail(id: string) {
  return useQuery({
    queryKey: ['jobs', id],
    queryFn: () => api.getJob(id),
    refetchInterval: (query) => {
      // Polling solo si el job está en progreso
      const status = query.state.data?.status
      return status === 'queued' || status === 'processing' ? 2000 : false
    },
  })
}
```

### Proxy en Desarrollo

En desarrollo, Vite corre en `:5173` y el backend en `:8080`. Se configura proxy en `vite.config.ts`:

```typescript
// ui/vite.config.ts
import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import tailwindcss from '@tailwindcss/vite'

export default defineConfig({
  plugins: [react(), tailwindcss()],
  server: {
    proxy: {
      '/api': {
        target: 'http://localhost:8080',
        changeOrigin: true,
      },
      '/auth': {
        target: 'http://localhost:8080',
        changeOrigin: true,
      },
    },
  },
  build: {
    outDir: 'dist',
  },
})
```

Variables de entorno del frontend (`.env`):
```env
VITE_ZITADEL_AUTHORITY=http://localhost:8081
VITE_ZITADEL_CLIENT_ID=pdfwyvern-dashboard
```

### Build y Embed

#### Multi-stage Dockerfile

```dockerfile
# --- Stage 1: Build frontend ---
FROM node:22-alpine AS ui-builder
WORKDIR /app/ui
COPY ui/package.json ui/package-lock.json ./
RUN npm ci
COPY ui/ ./
RUN npm run build

# --- Stage 2: Build Go binary ---
FROM golang:1.25-alpine AS go-builder
WORKDIR /app
COPY go.mod go.sum ./
RUN go mod download
COPY . .
COPY --from=ui-builder /app/ui/dist ./ui/dist
RUN CGO_ENABLED=0 go build -o pdfwyvern ./cmd/server

# --- Stage 3: Final image ---
FROM alpine:3.21
RUN apk add --no-cache ca-certificates
COPY --from=go-builder /app/pdfwyvern /usr/local/bin/
EXPOSE 8080
ENTRYPOINT ["pdfwyvern"]
```

#### Makefile targets

```makefile
.PHONY: ui-dev ui-build dev build

# Desarrollo del frontend (hot reload)
ui-dev:
	cd ui && npm run dev

# Build del frontend para producción
ui-build:
	cd ui && npm run build

# Desarrollo: backend + frontend en paralelo
dev:
	@echo "Starting backend on :8080 and frontend on :5173"
	@make -j2 dev-backend ui-dev

dev-backend:
	go run ./cmd/server

# Build completo: frontend + Go binary
build: ui-build
	CGO_ENABLED=0 go build -o bin/pdfwyvern ./cmd/server
```

### Tabla de Dependencias del Frontend

| Paquete | Uso |
|---|---|
| `react`, `react-dom` | Librería UI |
| `@tanstack/react-router` | Routing con tipado |
| `@tanstack/react-query` | Data fetching + cache + polling |
| `tailwindcss`, `@tailwindcss/vite` | Estilos |
| `@radix-ui/*` (via shadcn/ui) | Componentes accesibles |
| `@monaco-editor/react` | Editor HTML con syntax highlight |
| `react-pdf` | Visor de PDFs |
| `lucide-react` | Iconos |
| `recharts` | Gráficos del dashboard |
| `date-fns` | Formateo de fechas |
| `sonner` | Toast notifications |
| `zod` | Validación de formularios |
| `oidc-client-ts` | (Opcional) OIDC client para flows avanzados |
