package domain

type PDFGenerationMode string

// PDFGenerationMode defines the mode of PDF generation.
const (
	SyncMode  PDFGenerationMode = "sync"
	AsyncMode PDFGenerationMode = "async"
	LazyMode  PDFGenerationMode = "lazy"
)
