package server

import (
	"net/http"
	"time"

	"github.com/pocketbase/pocketbase/core"
)

type strikeAckRequest struct {
	IDs []string `json:"ids"`
}

// handleStrikeCommandsApplied marks the commands the kid app has applied, so
// they are not handed out again. Ids of another device are ignored rather than
// reported, so a token cannot probe other families' commands.
func (s *Server) handleStrikeCommandsApplied(e *core.RequestEvent) error {
	device, err := s.deviceFromRequest(e)
	if err != nil {
		return err
	}

	var body strikeAckRequest
	if err := e.BindBody(&body); err != nil {
		return e.BadRequestError(`expected {"ids":["…"]}`, nil)
	}

	applied := 0
	now := time.Now().UTC()
	for _, id := range body.IDs {
		if id == "" {
			continue
		}
		record, err := s.app.FindRecordById("strike_commands", id)
		if err != nil || record.GetString("device") != device.Id {
			continue
		}
		if !record.GetDateTime("appliedAt").IsZero() {
			continue
		}
		record.Set("appliedAt", now)
		if err := s.app.Save(record); err != nil {
			return e.InternalServerError("could not mark the strike applied", map[string]any{"reason": err.Error()})
		}
		applied++
	}

	return e.JSON(http.StatusOK, map[string]any{"applied": applied})
}
