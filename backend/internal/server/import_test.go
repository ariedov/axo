package server_test

import (
	"net/http"
	"strings"
	"testing"

	"github.com/pocketbase/dbx"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tests"
)

// A backup file from September, restored by a parent: history wins over what
// the server stored, but the phone's current settings and task list survive.
const septemberBackup = `{
  "app": "axo",
  "format": 2,
  "exportedAt": "2026-09-23T04:51:57.827Z",
  "data": {
    "points": 999,
    "onboardingComplete": true,
    "strikeDay": "2026-09-05",
    "penaltyPoints": 10,
    "tasks": {"day": "2026-09-23", "tasks": [
      {"id": "dishes", "title": "old dishes title", "points": 1, "icon": "star", "status": "pending"},
      {"id": "teeth", "title": "Чистити зуби", "points": 2, "icon": "hygiene", "status": "verified"}
    ]},
    "taskDays": {
      "2026-09-20": {"day": "2026-09-20", "tasks": [
        {"id": "dishes", "title": "dishes a", "points": 1, "icon": "star", "status": "verified"}
      ]},
      "2026-09-21": {"day": "2026-09-21", "tasks": [
        {"id": "teeth", "title": "Чистити зуби", "points": 2, "icon": "hygiene", "status": "verified"}
      ]}
    },
    "goals": [],
    "history": {
      "activatedOn": "2026-09-01",
      "days": {
        "2026-09-20": {"completed": 1, "total": 1},
        "2026-09-21": {"completed": 1, "total": 1}
      },
      "highlights": {"2026-09-21": "Перший зуб самостійно"}
    },
    "gamePlays": {"rounds": []},
    "timer": {"enabled": true, "history": []}
  }
}`

func TestParentRestoresAnOldBackup(t *testing.T) {
	f := newFixture(t)
	device := f.devices["a"]

	// A parent verified a day after that backup was made; the restore is an
	// explicit "this file is the record", so the file's value wins.
	status := f.create(t, "task_statuses", map[string]any{
		"device": device.Id, "day": "2026-09-20", "taskId": "dishes",
		"status": "pending", "title": "dishes a", "updatedBy": "parent",
	})

	restore := tests.ApiScenario{
		Name:   "parent restores a September backup",
		Method: http.MethodPost,
		URL:    "/api/axo/import",
		Headers: map[string]string{
			"Authorization": f.tokens["a"],
			"Content-Type":  "application/json",
		},
		Body:                  strings.NewReader(`{"device":"` + device.Id + `","export":` + septemberBackup + `}`),
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"deviceId":"` + device.Id + `"`, `"days":3`, `"statuses":4`, `"tasks":1`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	restore.Test(t)

	// The day's status is the file's, not the parent's later edit.
	status, err := f.app.FindRecordById("task_statuses", status.Id)
	if err != nil {
		t.Fatalf("reload status: %v", err)
	}
	if status.GetString("status") != "verified" {
		t.Fatalf("restored status = %q, want the file's verified", status.GetString("status"))
	}
	if status.GetString("updatedBy") != "parent" {
		t.Fatalf("restored updatedBy = %q, want parent", status.GetString("updatedBy"))
	}

	// The highlight travels with the file.
	highlighted, err := f.app.FindFirstRecordByFilter("days", "device = {:d} && day = '2026-09-21'",
		dbx.Params{"d": device.Id})
	if err != nil {
		t.Fatalf("day 2026-09-21: %v", err)
	}
	if highlighted.GetString("highlight") != "Перший зуб самостійно" {
		t.Fatalf("highlight = %q", highlighted.GetString("highlight"))
	}

	// The phone stays the source of truth for settings and the task list: an
	// old file must not roll points back, rename a task or archive it.
	state, err := f.app.FindFirstRecordByData("device_state", "device", device.Id)
	if err != nil {
		t.Fatalf("device state: %v", err)
	}
	if state.GetInt("points") != 7 {
		t.Fatalf("points = %d, want the phone's 7", state.GetInt("points"))
	}
	existing, err := f.app.FindFirstRecordByData("tasks", "taskId", "dishes")
	if err != nil {
		t.Fatalf("task: %v", err)
	}
	if existing.GetString("title") != "dishes a" || existing.GetBool("archived") {
		t.Fatalf("task rewritten: title=%q archived=%v", existing.GetString("title"), existing.GetBool("archived"))
	}

	// Tasks the file brings are added.
	if _, err := f.app.FindFirstRecordByData("tasks", "taskId", "teeth"); err != nil {
		t.Fatalf("new task from the file missing: %v", err)
	}
}

func TestParentCannotRestoreIntoAnotherFamily(t *testing.T) {
	f := newFixture(t)

	foreign := tests.ApiScenario{
		Name:   "parent b restores into parent a's device",
		Method: http.MethodPost,
		URL:    "/api/axo/import",
		Headers: map[string]string{
			"Authorization": f.tokens["b"],
			"Content-Type":  "application/json",
		},
		Body:                  strings.NewReader(`{"device":"` + f.devices["a"].Id + `","export":` + septemberBackup + `}`),
		ExpectedStatus:        404,
		ExpectedContent:       []string{`"status":404`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	foreign.Test(t)

	// Nothing of family a's was touched.
	days, err := f.app.FindRecordsByFilter("days", "device = {:d}", "", 0, 0, dbx.Params{"d": f.devices["a"].Id})
	if err != nil {
		t.Fatalf("days: %v", err)
	}
	if len(days) != 1 || days[0].GetString("day") != "2026-12-12" {
		t.Fatalf("family a's days changed: %d rows", len(days))
	}
}

func TestRestoreWithoutAFileIsRefused(t *testing.T) {
	f := newFixture(t)

	empty := tests.ApiScenario{
		Name:                  "no export",
		Method:                http.MethodPost,
		URL:                   "/api/axo/import",
		Headers:               map[string]string{"Authorization": f.tokens["a"], "Content-Type": "application/json"},
		Body:                  strings.NewReader(`{"device":"` + f.devices["a"].Id + `"}`),
		ExpectedStatus:        400,
		ExpectedContent:       []string{`"status":400`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	empty.Test(t)

	// A signed-out or kid request never reaches the handler.
	guest := tests.ApiScenario{
		Name:                  "kid token is not a parent",
		Method:                http.MethodPost,
		URL:                   "/api/axo/import",
		Headers:               f.kidAuth("a"),
		Body:                  strings.NewReader(`{"device":"` + f.devices["a"].Id + `","export":` + septemberBackup + `}`),
		ExpectedStatus:        401,
		ExpectedContent:       []string{`"status":401`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	guest.Test(t)
}

var _ = core.Record{}
