package domain

import "github.com/google/uuid"

type PDFJob struct {
	ID             uuid.UUID
	Tenant         Tenant
	IdempotencyKey string
	Mode           PDFGenerationMode
	Status         PDFJobStatus
	Source         PdfSourceType
	SourceData     string
	StorageKey     string
	Options        map[string]interface{}
	StorageTtl     int64
	Error          string
}
