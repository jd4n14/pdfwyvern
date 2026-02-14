package handler

import (
	"net/http"
	"time"

	"github.com/labstack/echo/v5"
)

type SourcePDFRequest struct {
	Type string `json:"type"`
	HTML string `json:"html"`
	URL  string `json:"url"`
}

type PDFMargins struct {
	Top    string `json:"top"`
	Right  string `json:"right"`
	Bottom string `json:"bottom"`
	Left   string `json:"left"`
}

type PDFGenerationOptions struct {
	Landscape string     `json:"landscape"`
	Margins   PDFMargins `json:"margins"`
}

type GeneratePdfRequest struct {
	Mode     string               `json:"mode"`
	Source   SourcePDFRequest     `json:"source"`
	Options  PDFGenerationOptions `json:"options"`
	Filename string               `json:"filename"`
}

type GeneratePdfResponse struct {
	ID        string    `json:"id"`
	Kind      string    `json:"kind"`
	Url       string    `json:"url"`
	Status    string    `json:"status"`
	CreatedAt time.Time `json:"created_at"`
	ExpiresAt time.Time `json:"expires_at"`
}

func GeneratePDF(c *echo.Context) error {
	var payload GeneratePdfRequest
	if err := echo.BindBody(c, &payload); err != nil {
		return c.String(http.StatusBadRequest, "bad request")
	}

	return c.String(http.StatusNotImplemented, "PDF generation not implemented yet")
}
