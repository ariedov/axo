package server_test

import (
	"testing"

	"github.com/ariedov/axo/backend/internal/server"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tools/filesystem"
)

func TestRepairGoalCompletionsFromLatestUpload(t *testing.T) {
	f := newFixture(t)
	device := f.devices["a"].Id

	// A goal row left blank by the old normaliser, plus the raw upload that
	// still carries the timestamp the phone originally sent.
	goal := f.create(t, "goals", map[string]any{
		"device":   device,
		"goalId":   "ice",
		"title":    "Ice cream",
		"cost":     50,
		"icon":     "gift",
		"source":   "kid",
		"archived": false,
	})

	raw := `{
		"app":"axo","format":2,"exportedAt":"2026-12-12T08:30:00Z",
		"data":{
			"points":8,
			"tasks":{"day":"2026-12-12","tasks":[]},
			"goals":[{"id":"ice","title":"Ice cream","cost":50,"icon":"gift","completedOn":"2026-12-12T18:20:30.000"}],
			"history":{"days":{}},
			"gamePlays":{"rounds":[]}
		}
	}`
	upload := core.NewRecord(f.collection(t, "uploads"))
	upload.Set("device", device)
	upload.Set("exportedAt", "2026-12-12 08:30:00.000Z")
	upload.Set("format", 2)
	file, err := filesystem.NewFileFromBytes([]byte(raw), "axo-2026-12-12.json")
	if err != nil {
		t.Fatalf("upload file: %v", err)
	}
	upload.Set("raw", file)
	if err := f.app.Save(upload); err != nil {
		t.Fatalf("save upload: %v", err)
	}

	// A newer upload with no readable file must not stop the repair from
	// finding the date in the earlier one.
	empty := core.NewRecord(f.collection(t, "uploads"))
	empty.Set("device", device)
	empty.Set("exportedAt", "2026-12-13 08:30:00.000Z")
	empty.Set("format", 2)
	if err := f.app.Save(empty); err != nil {
		t.Fatalf("save empty upload: %v", err)
	}

	if err := server.RepairGoalCompletions(f.app); err != nil {
		t.Fatalf("repair: %v", err)
	}

	repaired, err := f.app.FindRecordById("goals", goal.Id)
	if err != nil {
		t.Fatalf("reload goal: %v", err)
	}
	if got := repaired.GetString("completedOn"); got != "2026-12-12" {
		t.Fatalf("completedOn = %q, want 2026-12-12", got)
	}
}
