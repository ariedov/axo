package server

import (
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"strings"
	"time"

	"github.com/pocketbase/pocketbase/core"

	"github.com/ariedov/axo/backend/internal/axo"
)

// parentImportRequest is a backup file a parent picked, plus the child it
// belongs to. `export` is the file's JSON as-is, so the same axo-*.json the
// kid app writes can be replayed against the server.
type parentImportRequest struct {
	Device string          `json:"device"`
	Export json.RawMessage `json:"export"`
}

// handleParentImport restores a backup into a child's history. Unlike the
// phone's own uploads this replaces what is stored for the days in the file,
// because the parent is explicitly saying "this file is the record"; it still
// never deletes anything the file does not mention.
func (s *Server) handleParentImport(e *core.RequestEvent) error {
	if e.Auth == nil {
		return e.UnauthorizedError("sign in as a parent first", nil)
	}

	var body parentImportRequest
	if err := e.BindBody(&body); err != nil || strings.TrimSpace(body.Device) == "" || len(body.Export) == 0 {
		return e.BadRequestError(`expected {"device":"…","export":{…}}`, nil)
	}
	if len(body.Export) > MaxUploadBytes {
		return e.BadRequestError("export is too large (25 MB max)", nil)
	}

	device, err := s.app.FindRecordById("devices", strings.TrimSpace(body.Device))
	if err != nil || device.GetString("family") == "" || device.GetString("family") != e.Auth.GetString("family") {
		// Another family's device answers exactly like a missing one.
		return e.NotFoundError("no such child", nil)
	}

	export, err := axo.Parse(body.Export)
	if err != nil {
		return e.BadRequestError(err.Error(), nil)
	}

	snapshot := axo.Normalize(export)

	unlock := s.lockDevice(device.Id)
	defer unlock()

	stats, uploadID, err := s.importExport(device, snapshot, body.Export, "", importOptions{Authoritative: true})
	if err != nil {
		return e.InternalServerError("could not import the backup", map[string]any{"reason": err.Error()})
	}

	return e.JSON(http.StatusOK, uploadResponse{
		UploadID:    uploadID,
		DeviceID:    device.Id,
		ImportedAt:  time.Now().UTC().Format(time.RFC3339),
		ExportedAt:  snapshot.ExportedAt.Format(time.RFC3339),
		Day:         snapshot.CurrentDay,
		importStats: *stats,
	})
}

// ImportBackup is the CLI form of handleParentImport: a parent (or the
// household's admin) replays a file straight into a device's history.
func ImportBackup(app core.App, r io.Reader, deviceID string) (*importStats, error) {
	raw, err := io.ReadAll(io.LimitReader(r, MaxUploadBytes+1))
	if err != nil {
		return nil, err
	}
	if len(raw) > MaxUploadBytes {
		return nil, fmt.Errorf("export is larger than %d bytes", MaxUploadBytes)
	}
	device, err := app.FindRecordById("devices", strings.TrimSpace(deviceID))
	if err != nil {
		return nil, fmt.Errorf("no device %q: %w", deviceID, err)
	}
	export, err := axo.Parse(raw)
	if err != nil {
		return nil, err
	}
	stats, _, err := (&Server{app: app}).importExport(device, axo.Normalize(export), raw, "", importOptions{Authoritative: true})
	return stats, err
}
