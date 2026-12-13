package server_test

import (
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"testing"

	"github.com/pocketbase/dbx"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tests"
)

func (f *fixture) events(t *testing.T, key string) []*core.Record {
	t.Helper()

	records, err := f.app.FindRecordsByFilter("push_events", "device = {:d}", "created", 0, 0, dbx.Params{"d": f.devices[key].Id})
	if err != nil {
		t.Fatalf("events for %s: %v", key, err)
	}
	return records
}

func (f *fixture) firstEvent(t *testing.T, key, kind string) *core.Record {
	t.Helper()

	row, err := f.app.FindFirstRecordByFilter("push_events",
		"device = {:d} && kind = {:k}",
		dbx.Params{"d": f.devices[key].Id, "k": kind})
	if err != nil {
		t.Fatalf("no %s event for %s: %v", kind, key, err)
	}
	return row
}

func (f *fixture) taskRow(t *testing.T, key, taskID string) *core.Record {
	t.Helper()

	row, err := f.app.FindFirstRecordByFilter("tasks",
		"device = {:d} && taskId = {:t}",
		dbx.Params{"d": f.devices[key].Id, "t": taskID})
	if err != nil {
		t.Fatalf("task %s on %s: %v", taskID, key, err)
	}
	return row
}

func (f *fixture) data(t *testing.T, record *core.Record) map[string]any {
	t.Helper()

	raw := record.GetString("data")
	if raw == "" {
		t.Fatalf("no data payload on %s", record.Id)
	}
	var out map[string]any
	if err := json.Unmarshal([]byte(raw), &out); err != nil {
		t.Fatalf("bad data payload on %s: %v", record.Id, err)
	}
	return out
}

func (f *fixture) run(t *testing.T, name string, scenario tests.ApiScenario) {
	t.Helper()

	scenario.TestAppFactory = func(t testing.TB) *tests.TestApp { return f.app }
	scenario.DisableTestAppCleanup = true
	if len(scenario.ExpectedContent) == 0 && len(scenario.NotExpectedContent) == 0 {
		// ApiScenario treats an empty ExpectedContent/NotExpectedContent as an
		// assertion that the response body is empty; these calls only assert
		// the status code, so pin a never-failing content check.
		scenario.ExpectedContent = []string{""}
	}
	t.Run(name, scenario.Test)
}

// A parent's actions land in the child's `push_events` outbox, the kid app
// collects them on /changes and acks them, and acked events stop being handed
// out. This mirrors the strike flow, so the same app code path (apply, remember
// the id, ack) delivers them.
func TestParentActionsBecomePushEvents(t *testing.T) {
	f := newFixture(t)

	f.run(t, "parent creates a task", tests.ApiScenario{
		Method:          http.MethodPost,
		URL:             "/api/collections/tasks/records",
		Headers:         f.auth("a"),
		Body:            strings.NewReader(`{"device":"` + f.devices["a"].Id + `","taskId":"sweep","title":"Sweep","points":3,"icon":"star","optional":false,"weekdays":[1,2,3,4,5],"source":"parent"}`),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"taskId":"sweep"`},
	})

	added := f.firstEvent(t, "a", "task_added")
	if data := f.data(t, added); data["taskTitle"] != "Sweep" {
		t.Fatalf("event data missing the task title: %v", data)
	}

	// Parent marks the task ready, then verifies it: two more events.
	f.run(t, "parent marks ready", tests.ApiScenario{
		Method:         http.MethodPost,
		URL:            "/api/collections/task_statuses/records",
		Headers:        f.auth("a"),
		Body:           strings.NewReader(`{"device":"` + f.devices["a"].Id + `","day":"2026-12-12","taskId":"sweep","status":"submitted","title":"Sweep","points":3,"icon":"star","updatedBy":"parent"}`),
		ExpectedStatus: 200,
	})
	status := f.statusRow(t, "a", "2026-12-12", "sweep")
	f.run(t, "parent verifies the task", tests.ApiScenario{
		Method:         http.MethodPatch,
		URL:            "/api/collections/task_statuses/records/" + status.Id,
		Headers:        f.auth("a"),
		Body:           strings.NewReader(`{"status":"verified","updatedBy":"parent"}`),
		ExpectedStatus: 200,
	})

	if rows := f.events(t, "a"); len(rows) != 3 {
		t.Fatalf("want 3 events (task, ready, verified), got %d", len(rows))
	}
	verified := f.firstEvent(t, "a", "task_verified")
	verifiedData := f.data(t, verified)
	if verifiedData["points"] != float64(3) || verifiedData["day"] != "2026-12-12" {
		t.Fatalf("verified event missing payload: %v", verifiedData)
	}

	// The kid sees all of them as unacked events in /changes.
	f.run(t, "kid collects the events", tests.ApiScenario{
		Method:          http.MethodGet,
		URL:             "/api/axo/changes",
		Headers:         f.kidAuth("a"),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"events":[`, `"task_added"`, `"task_verified"`},
	})

	// Acks retire events; acked ones stop appearing.
	f.run(t, "kid acks some events", tests.ApiScenario{
		Method:          http.MethodPost,
		URL:             "/api/axo/events/applied",
		Headers:         f.kidAuth("a"),
		Body:            strings.NewReader(`{"ids":["` + added.Id + `","` + verified.Id + `"]}`),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"applied":2`},
	})

	f.run(t, "acked events are not handed out again", tests.ApiScenario{
		Method:             http.MethodGet,
		URL:                "/api/axo/changes",
		Headers:            f.kidAuth("a"),
		ExpectedStatus:     200,
		NotExpectedContent: []string{`"task_added"`, `"task_verified"`},
	})
}

// A strike from a parent is an event too, carrying who gave it.
func TestStrikeCreatesAPushEvent(t *testing.T) {
	f := newFixture(t)

	f.run(t, "parent gives a strike", tests.ApiScenario{
		Method:         http.MethodPost,
		URL:            "/api/collections/strike_commands/records",
		Headers:        f.auth("a"),
		Body:           strings.NewReader(`{"device":"` + f.devices["a"].Id + `","action":"add"}`),
		ExpectedStatus: 200,
	})

	event := f.firstEvent(t, "a", "strike_added")
	if by := f.data(t, event)["by"]; by != "parent a" {
		t.Fatalf("strike event missing who gave it: %v", by)
	}
}

// The child's own upload must never create a push event: it writes rows to the
// same collections the parent uses, but only a parent request may notify.
func TestKidUploadDoesNotCreatePushEvents(t *testing.T) {
	f := newFixture(t)

	f.upload(t, "a", exportWithStatuses("2026-12-12T08:30:00Z", map[string]string{
		"brush": "submitted",
	}))

	if rows := f.events(t, "a"); len(rows) != 0 {
		t.Fatalf("an upload produced %d push events", len(rows))
	}
}

// A kid's token cannot ack another family's events, or even see them.
func TestEventsAreFamilyScoped(t *testing.T) {
	f := newFixture(t)

	f.run(t, "parent a creates a task", tests.ApiScenario{
		Method:         http.MethodPost,
		URL:            "/api/collections/tasks/records",
		Headers:        f.auth("a"),
		Body:           strings.NewReader(`{"device":"` + f.devices["a"].Id + `","taskId":"sweep","title":"Sweep","source":"parent"}`),
		ExpectedStatus: 200,
	})
	event := f.firstEvent(t, "a", "task_added")

	f.run(t, "kid b cannot ack kid a's event", tests.ApiScenario{
		Method:          http.MethodPost,
		URL:             "/api/axo/events/applied",
		Headers:         f.kidAuth("b"),
		Body:            strings.NewReader(`{"ids":["` + event.Id + `"]}`),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"applied":0`},
	})

	f.run(t, "kid b does not see kid a's events", tests.ApiScenario{
		Method:             http.MethodGet,
		URL:                "/api/axo/changes",
		Headers:            f.kidAuth("b"),
		ExpectedStatus:     200,
		NotExpectedContent: []string{`"task_added"`},
	})
}

// The kid app registers its FCM token; registering again replaces it.
func TestPushRegisterStoresAndReplacesTheToken(t *testing.T) {
	f := newFixture(t)

	register := func(token string) {
		f.run(t, "kid registers "+token, tests.ApiScenario{
			Method:          http.MethodPost,
			URL:             "/api/axo/push/register",
			Headers:         f.kidAuth("a"),
			Body:            strings.NewReader(fmt.Sprintf(`{"token":%q,"platform":"android"}`, token)),
			ExpectedStatus:  200,
			ExpectedContent: []string{`"registered":true`},
		})
	}
	register("fcm_token_1")
	register("fcm_token_2")

	subscriptions, err := f.app.FindRecordsByFilter("push_subscriptions",
		"device = {:d}",
		"", 0, 0,
		dbx.Params{"d": f.devices["a"].Id})
	if err != nil || len(subscriptions) != 1 {
		t.Fatalf("want exactly one subscription, got %d (%v)", len(subscriptions), err)
	}
	if got := subscriptions[0].GetString("token"); got != "fcm_token_2" {
		t.Fatalf("token = %q, want the newest", got)
	}
}

// Editing a task several times before the phone acked it is one event: pending
// same-task events coalesce.
func TestPendingTaskEditsCoalesce(t *testing.T) {
	f := newFixture(t)

	// The fixture already carries a "dishes" task (saved directly, so no event
	// yet from it); the parent edits it twice over the API and the two edits
	// count as one pending event.
	dishes := f.taskRow(t, "a", "dishes")

	for i := 1; i <= 2; i++ {
		f.run(t, fmt.Sprintf("parent edits the task (%d)", i), tests.ApiScenario{
			Method:         http.MethodPatch,
			URL:            "/api/collections/tasks/records/" + dishes.Id,
			Headers:        f.auth("a"),
			Body:           strings.NewReader(fmt.Sprintf(`{"title":"dishes v%d"}`, i)),
			ExpectedStatus: 200,
		})
	}

	rows := f.events(t, "a")
	updated := 0
	for _, row := range rows {
		if row.GetString("kind") == "task_updated" && row.GetString("taskId") == "dishes" {
			updated++
		}
	}
	if updated != 1 {
		t.Fatalf("want one coalesced task_updated event, got %d", updated)
	}
}
