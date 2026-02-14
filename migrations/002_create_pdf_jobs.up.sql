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