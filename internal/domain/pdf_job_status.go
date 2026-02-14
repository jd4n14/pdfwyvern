package domain

type PDFJobStatus string

const (
	Pending    PDFJobStatus = "pending"
	InProgress PDFJobStatus = "in_progress"
	Completed  PDFJobStatus = "completed"
	Failed     PDFJobStatus = "failed"
)
