package server

import (
	"net/http"
	"time"

	"github.com/pocketbase/dbx"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tools/types"
)

// changesResponse is what the kid app pulls before it uploads, so parent-side
// edits (new tasks, verifications) are not overwritten by a stale export.
type changesResponse struct {
	ServerTime    string           `json:"serverTime"`
	Since         string           `json:"since"`
	Tasks         []map[string]any `json:"tasks"`
	Statuses      []map[string]any `json:"taskStatuses"`
	Days          []map[string]any `json:"days"`
	Goals         []map[string]any `json:"goals"`
	Strikes       []map[string]any `json:"strikes"`
	PointCommands []map[string]any `json:"pointCommands"`
	Events        []map[string]any `json:"events"`
	State         map[string]any   `json:"state,omitempty"`
}

func (s *Server) handleChanges(e *core.RequestEvent) error {
	device, err := s.deviceFromRequest(e)
	if err != nil {
		return err
	}

	since := time.Unix(0, 0)
	if raw := e.Request.URL.Query().Get("since"); raw != "" {
		parsed, parseErr := time.Parse(time.RFC3339, raw)
		if parseErr != nil {
			parsed, parseErr = time.Parse(types.DefaultDateLayout, raw)
		}
		if parseErr != nil {
			return e.BadRequestError(`"since" must be RFC3339, e.g. 2026-12-12T10:00:00Z`, nil)
		}
		since = parsed.UTC()
	}

	params := dbx.Params{"device": device.Id, "since": since.UTC().Format(types.DefaultDateLayout)}
	filter := "device = {:device} && updated > {:since}"

	tasks, err := s.app.FindRecordsByFilter("tasks", filter, "updated", 0, 0, params)
	if err != nil {
		return e.InternalServerError("could not read changes", map[string]any{"reason": err.Error()})
	}
	statuses, err := s.app.FindRecordsByFilter("task_statuses", filter, "updated", 0, 0, params)
	if err != nil {
		return e.InternalServerError("could not read changes", map[string]any{"reason": err.Error()})
	}
	days, err := s.app.FindRecordsByFilter("days", filter, "updated", 0, 0, params)
	if err != nil {
		return e.InternalServerError("could not read changes", map[string]any{"reason": err.Error()})
	}
	goals, err := s.app.FindRecordsByFilter("goals", filter, "updated", 0, 0, params)
	if err != nil {
		return e.InternalServerError("could not read changes", map[string]any{"reason": err.Error()})
	}

	strikeFilter := "device = {:device} && appliedAt = \"\""
	commands, err := s.app.FindRecordsByFilter("strike_commands", strikeFilter, "created", 0, 0, dbx.Params{"device": device.Id})
	if err != nil {
		return e.InternalServerError("could not read strike commands", map[string]any{"reason": err.Error()})
	}
	pointCommands, err := s.app.FindRecordsByFilter("point_commands", strikeFilter, "created", 0, 0, dbx.Params{"device": device.Id})
	if err != nil {
		return e.InternalServerError("could not read point commands", map[string]any{"reason": err.Error()})
	}

	// Pending push events are handed out until the phone ack them. Events and
	// strikes use the same "unacked until acked" contract, so a missed push is
	// still delivered by the next pull, and one ack (not the clock) retires it.
	eventFilter := `device = {:device} && ackedAt = ""`
	events, err := s.app.FindRecordsByFilter("push_events", eventFilter, "created", 0, 0, dbx.Params{"device": device.Id})
	if err != nil {
		return e.InternalServerError("could not read push events", map[string]any{"reason": err.Error()})
	}

	response := changesResponse{
		ServerTime:    time.Now().UTC().Format(time.RFC3339),
		Since:         since.Format(time.RFC3339),
		Tasks:         exports(tasks),
		Statuses:      exports(statuses),
		Days:          exports(days),
		Goals:         exports(goals),
		Strikes:       exports(commands),
		PointCommands: exports(pointCommands),
		Events:        exports(events),
	}
	if state, err := s.app.FindFirstRecordByData("device_state", "device", device.Id); err == nil {
		response.State = state.PublicExport()
	}
	return e.JSON(http.StatusOK, response)
}

func exports(records []*core.Record) []map[string]any {
	out := make([]map[string]any, 0, len(records))
	for _, record := range records {
		out = append(out, record.PublicExport())
	}
	return out
}
