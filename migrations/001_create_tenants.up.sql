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