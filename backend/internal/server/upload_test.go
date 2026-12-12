package server_test

import (
	"fmt"
	"net/http"
	"strings"
	"testing"

	"github.com/pocketbase/dbx"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tests"
)

func exportWithStatuses(exportedAt string, statuses map[string]string) string {
	var rows strings.Builder
	first := true
	for task, status := range statuses {
		if !first {
			rows.WriteString(",")
		}
		first = false
		fmt.Fprintf(&rows, `{"id":%q,"title":"%s","points":2,"icon":"star","status":%q}`, task, task, status)
	}
	body := fmt.Sprintf(`{
		"app": "axo",
		"format": 2,
		"exportedAt": %q,
		"data": {
			"points": 7,
			"onboardingComplete": true,
			"tasks": {"day": "2026-12-12", "tasks": [%s]},
			"taskDays": {"2026-12-12": {"day": "2026-12-12", "tasks": [%s]}},
			"goals": [],
			"history": {"days": {}},
			"gamePlays": {"rounds": []}
		}
	}`, exportedAt, rows.String(), rows.String())
	return body
}

func (f *fixture) upload(t *testing.T, key, body string) {
	t.Helper()

	scenario := tests.ApiScenario{
		Name:                  "kid uploads",
		Method:                http.MethodPost,
		URL:                   "/api/axo/upload",
		Headers:               map[string]string{"Authorization": "Bearer " + f.kidTokens[key], "Content-Type": "application/json"},
		Body:                  strings.NewReader(body),
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"deviceId":"` + f.devices[key].Id + `"`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	scenario.Test(t)
}

func (f *fixture) statusRow(t *testing.T, key, day, task string) *core.Record {
	t.Helper()

	row, err := f.app.FindFirstRecordByFilter("task_statuses",
		"device = {:d} && day = {:day} && taskId = {:task}",
		dbx.Params{"d": f.devices[key].Id, "day": day, "task": task})
	if err != nil {
		t.Fatalf("status %s/%s: %v", day, task, err)
	}
	return row
}

// A normal upload is the phone taking ownership of the row, so the kid app can
// tell its own echo apart from a parent decision on the next pull.
func TestKidUploadOwnsTheStatusRow(t *testing.T) {
	f := newFixture(t)

	f.upload(t, "a", exportWithStatuses("2026-12-12T08:30:00Z", map[string]string{
		"brush": "verified",
	}))

	row := f.statusRow(t, "a", "2026-12-12", "brush")
	if row.GetString("status") != "verified" {
		t.Fatalf("status = %q, want verified", row.GetString("status"))
	}
	if row.GetString("updatedBy") != "kid" {
		t.Fatalf("updatedBy = %q, want kid", row.GetString("updatedBy"))
	}
}

// A kid export made before the parent's edit must not take the row back from
// the parent, even though the export re-sends the task.
func TestKidUploadKeepsAParentDecisionMadeAfterTheExport(t *testing.T) {
	f := newFixture(t)

	f.create(t, "task_statuses", map[string]any{
		"device": f.devices["a"].Id, "day": "2026-12-12", "taskId": "brush",
		"status": "pending", "title": "brush", "updatedBy": "parent",
	})

	f.upload(t, "a", exportWithStatuses("2026-12-12T08:30:00Z", map[string]string{
		"brush": "verified",
	}))

	row := f.statusRow(t, "a", "2026-12-12", "brush")
	if row.GetString("status") != "pending" {
		t.Fatalf("status = %q, want the parent's pending", row.GetString("status"))
	}
	if row.GetString("updatedBy") != "parent" {
		t.Fatalf("updatedBy = %q, want parent", row.GetString("updatedBy"))
	}
}

// Once the export is newer than the parent's edit, the phone owns the row
// again: the child has seen the decision and moved on from it.
func TestKidUploadTakesBackAnOlderParentRow(t *testing.T) {
	f := newFixture(t)

	f.create(t, "task_statuses", map[string]any{
		"device": f.devices["a"].Id, "day": "2026-12-12", "taskId": "brush",
		"status": "verified", "title": "brush", "updatedBy": "parent",
	})

	f.upload(t, "a", exportWithStatuses("2099-01-01T00:00:00Z", map[string]string{
		"brush": "pending",
	}))

	row := f.statusRow(t, "a", "2026-12-12", "brush")
	if row.GetString("status") != "pending" {
		t.Fatalf("status = %q, want the newer pending", row.GetString("status"))
	}
	if row.GetString("updatedBy") != "kid" {
		t.Fatalf("updatedBy = %q, want kid", row.GetString("updatedBy"))
	}
}
