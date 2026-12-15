package server_test

import (
	"net/http"
	"strings"
	"testing"

	"github.com/pocketbase/dbx"
	"github.com/pocketbase/pocketbase/tests"
)

// A parent awards or retracts points as commands; the child's phone applies
// them (device_state stays phone-owned), remembers the id and acks. The event
// outbox carries what the points were for so the notification has the reason.
func TestParentPointCommandsReachTheChildOnce(t *testing.T) {
	f := newFixture(t)
	device := f.devices["a"].Id

	f.run(t, "parent awards points with a reason", tests.ApiScenario{
		Method:          http.MethodPost,
		URL:             "/api/collections/point_commands/records",
		Headers:         f.auth("a"),
		Body:            strings.NewReader(`{"device":"` + device + `","delta":5,"title":"Helped with dishes"}`),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"delta":5`, `"title":"Helped with dishes"`, `"by":"parent a"`},
	})
	f.run(t, "parent retracts points with a reason", tests.ApiScenario{
		Method:          http.MethodPost,
		URL:             "/api/collections/point_commands/records",
		Headers:         f.auth("a"),
		Body:            strings.NewReader(`{"device":"` + device + `","delta":-3,"title":"Extra game round"}`),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"delta":-3`},
	})

	added := f.firstEvent(t, "a", "points_added")
	if data := f.data(t, added); data["title"] != "Helped with dishes" || data["points"] != float64(5) {
		t.Fatalf("points_added event missing payload: %v", data)
	}
	removed := f.firstEvent(t, "a", "points_removed")
	if data := f.data(t, removed); data["title"] != "Extra game round" || data["points"] != float64(-3) {
		t.Fatalf("points_removed event missing payload: %v", data)
	}

	f.run(t, "kid collects pending point commands", tests.ApiScenario{
		Method:          http.MethodGet,
		URL:             "/api/axo/changes",
		Headers:         f.kidAuth("a"),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"pointCommands":[`, `"delta":5`, `"delta":-3`},
	})

	commands, err := f.app.FindRecordsByFilter("point_commands",
		"device = {:d}", "created", 0, 0, dbx.Params{"d": device})
	if err != nil || len(commands) != 2 {
		t.Fatalf("want two point commands, got %d (%v)", len(commands), err)
	}

	f.run(t, "kid b cannot ack kid a's point command", tests.ApiScenario{
		Method:          http.MethodPost,
		URL:             "/api/axo/points/applied",
		Headers:         f.kidAuth("b"),
		Body:            strings.NewReader(`{"ids":["` + commands[0].Id + `"]}`),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"applied":0`},
	})
	f.run(t, "kid a acks the point commands", tests.ApiScenario{
		Method:          http.MethodPost,
		URL:             "/api/axo/points/applied",
		Headers:         f.kidAuth("a"),
		Body:            strings.NewReader(`{"ids":["` + commands[0].Id + `","` + commands[1].Id + `"]}`),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"applied":2`},
	})
	f.run(t, "acked point commands are not handed out twice", tests.ApiScenario{
		Method:             http.MethodGet,
		URL:                "/api/axo/changes",
		Headers:            f.kidAuth("a"),
		ExpectedStatus:     200,
		NotExpectedContent: []string{`"delta":5`, `"delta":-3`},
	})

	// The phone's own reported points never change because a parent wrote a
	// command — only the phone applies it.
	state, err := f.app.FindFirstRecordByData("device_state", "device", device)
	if err != nil {
		t.Fatalf("device state: %v", err)
	}
	if state.GetInt("points") != 7 {
		t.Fatalf("points = %d, want the phone's 7", state.GetInt("points"))
	}
}

func TestPointCommandsAreValidatedAndFamilyScoped(t *testing.T) {
	f := newFixture(t)
	device := f.devices["a"].Id

	scenarios := []tests.ApiScenario{
		{
			Name:               "parent a cannot change another family's points",
			Method:             http.MethodPost,
			URL:                "/api/collections/point_commands/records",
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"device":"` + f.devices["b"].Id + `","delta":5,"title":"Bonus"}`),
			ExpectedStatus:     400,
			NotExpectedContent: []string{`"delta":5`},
		},
		{
			Name:               "a zero delta is refused",
			Method:             http.MethodPost,
			URL:                "/api/collections/point_commands/records",
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"device":"` + device + `","delta":0,"title":"Nothing"}`),
			ExpectedStatus:     400,
			NotExpectedContent: []string{`"title":"Nothing"`},
		},
		{
			Name:               "a blank reason is refused",
			Method:             http.MethodPost,
			URL:                "/api/collections/point_commands/records",
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"device":"` + device + `","delta":5,"title":"   "}`),
			ExpectedStatus:     400,
			NotExpectedContent: []string{`"delta":5`},
		},
		{
			Name:   "a parent cannot edit a point command after queuing it",
			Method: http.MethodPatch,
			URL: "/api/collections/point_commands/records/" + f.create(t, "point_commands", map[string]any{
				"device": device,
				"delta":  5,
				"title":  "Bonus",
			}).Id,
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"delta":-5}`),
			ExpectedStatus:     403,
			NotExpectedContent: []string{`"delta":-5`},
		},
	}
	for _, scenario := range scenarios {
		scenario.TestAppFactory = func(t testing.TB) *tests.TestApp { return f.app }
		scenario.DisableTestAppCleanup = true
		t.Run(scenario.Name, scenario.Test)
	}
}

// A parent creates, edits and archives goals; the phone receives the goal rows
// through /changes and the push events for the child's notification.
func TestParentGoalsReachTheChild(t *testing.T) {
	f := newFixture(t)
	device := f.devices["a"].Id

	f.run(t, "parent creates a goal", tests.ApiScenario{
		Method:          http.MethodPost,
		URL:             "/api/collections/goals/records",
		Headers:         f.auth("a"),
		Body:            strings.NewReader(`{"device":"` + device + `","goalId":"ice","title":"Ice cream","cost":50,"icon":"gift","archived":false}`),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"goalId":"ice"`, `"source":"parent"`},
	})
	added := f.firstEvent(t, "a", "goal_added")
	if data := f.data(t, added); data["goalId"] != "ice" || data["title"] != "Ice cream" || data["cost"] != float64(50) {
		t.Fatalf("goal_added event missing payload: %v", data)
	}

	goal, err := f.app.FindFirstRecordByData("goals", "goalId", "ice")
	if err != nil {
		t.Fatalf("find goal: %v", err)
	}
	f.run(t, "parent edits the goal", tests.ApiScenario{
		Method:          http.MethodPatch,
		URL:             "/api/collections/goals/records/" + goal.Id,
		Headers:         f.auth("a"),
		Body:            strings.NewReader(`{"title":"Park trip","cost":80}`),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"title":"Park trip"`, `"source":"parent"`},
	})
	if rows := f.events(t, "a"); len(rows) < 2 {
		t.Fatalf("want goal events, got %d", len(rows))
	}
	f.firstEvent(t, "a", "goal_updated")

	f.run(t, "kid sees the changed goals", tests.ApiScenario{
		Method:          http.MethodGet,
		URL:             "/api/axo/changes",
		Headers:         f.kidAuth("a"),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"goals":[`, `"goalId":"ice"`, `"title":"Park trip"`},
	})

	f.run(t, "parent archives the goal", tests.ApiScenario{
		Method:          http.MethodPatch,
		URL:             "/api/collections/goals/records/" + goal.Id,
		Headers:         f.auth("a"),
		Body:            strings.NewReader(`{"archived":true}`),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"archived":true`},
	})
	f.firstEvent(t, "a", "goal_archived")

	f.run(t, "kid sees the archived goal so it can remove it", tests.ApiScenario{
		Method:          http.MethodGet,
		URL:             "/api/axo/changes",
		Headers:         f.kidAuth("a"),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"goalId":"ice"`, `"archived":true`},
	})
}

// A parent can mark a goal redeemed from the parent app. The server keeps the
// date, notifies the child, hands the change to /changes, and protects the
// redemption from a stale kid upload that still lists the goal as active.
func TestParentMarksGoalRedeemedReachesTheChild(t *testing.T) {
	f := newFixture(t)
	device := f.devices["a"].Id
	goal := f.create(t, "goals", map[string]any{
		"device":   device,
		"goalId":   "ice",
		"title":    "Ice cream",
		"cost":     50,
		"icon":     "gift",
		"source":   "kid",
		"archived": false,
	})

	f.run(t, "parent marks the goal redeemed", tests.ApiScenario{
		Method:          http.MethodPatch,
		URL:             "/api/collections/goals/records/" + goal.Id,
		Headers:         f.auth("a"),
		Body:            strings.NewReader(`{"completedOn":"2026-12-12","source":"parent"}`),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"completedOn":"2026-12-12"`, `"source":"parent"`},
	})

	redeemed := f.firstEvent(t, "a", "goal_redeemed")
	if data := f.data(t, redeemed); data["goalId"] != "ice" || data["title"] != "Ice cream" || data["completedOn"] != "2026-12-12" {
		t.Fatalf("goal_redeemed event missing payload: %v", data)
	}

	// Saving the same content again is a no-op and must not notify the child.
	f.run(t, "parent saves the unchanged goal", tests.ApiScenario{
		Method:          http.MethodPatch,
		URL:             "/api/collections/goals/records/" + goal.Id,
		Headers:         f.auth("a"),
		Body:            strings.NewReader(`{"title":"Ice cream","cost":50,"icon":"gift","completedOn":"2026-12-12","source":"parent"}`),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"title":"Ice cream"`},
	})
	if rows := f.events(t, "a"); len(rows) != 1 {
		t.Fatalf("unchanged goal save created an extra event: %d events", len(rows))
	}
	commands, err := f.app.FindRecordsByFilter("point_commands",
		"device = {:d}", "created", 0, 0, dbx.Params{"d": device})
	if err != nil || len(commands) != 1 {
		t.Fatalf("want one goal point deduction, got %d (%v)", len(commands), err)
	}
	if commands[0].GetInt("delta") != -50 ||
		commands[0].GetString("goalId") != "ice" ||
		commands[0].GetString("title") != "Ice cream" ||
		commands[0].GetString("by") != "parent a" {
		t.Fatalf("unexpected goal point command: %v", commands[0].FieldsData())
	}

	f.run(t, "kid sees the redeemed goal and its point deduction", tests.ApiScenario{
		Method:          http.MethodGet,
		URL:             "/api/axo/changes?since=2020-01-01T00:00:00Z",
		Headers:         f.kidAuth("a"),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"goals":[`, `"goalId":"ice"`, `"completedOn":"2026-12-12"`, `"pointCommands":[`, `"delta":-50`},
	})

	// An export made before the parent marked it redeemed still has the goal
	// active; the parent's redemption must survive the upload.
	f.upload(t, "a", `{
		"app":"axo","format":2,"exportedAt":"2020-01-01T00:00:00Z",
		"data":{
			"points":8,
			"tasks":{"day":"2026-12-12","tasks":[]},
			"goals":[{"id":"ice","title":"Ice cream","cost":50,"icon":"gift"}],
			"history":{"days":{}},
			"gamePlays":{"rounds":[]}
		}
	}`)
	reloaded, err := f.app.FindRecordById("goals", goal.Id)
	if err != nil {
		t.Fatalf("reload goal: %v", err)
	}
	if got := reloaded.GetString("completedOn"); got != "2026-12-12" {
		t.Fatalf("completedOn = %q after stale upload, want 2026-12-12", got)
	}
	if reloaded.GetString("source") != "parent" {
		t.Fatalf("source = %q after stale upload, want parent", reloaded.GetString("source"))
	}
}

// Older kid builds sent a full local timestamp for a redeemed goal; the
// backend has to keep the day so the parent app can tell it apart from an
// active goal.
func TestKidRedeemedGoalReachesParent(t *testing.T) {
	f := newFixture(t)
	f.upload(t, "a", `{
		"app":"axo","format":2,"exportedAt":"2026-12-12T08:30:00Z",
		"data":{
			"points":8,
			"tasks":{"day":"2026-12-12","tasks":[]},
			"goals":[{"id":"ice","title":"Ice cream","cost":50,"icon":"gift","completedOn":"2026-12-12T18:20:30.000"}],
			"history":{"days":{}},
			"gamePlays":{"rounds":[]}
		}
	}`)

	goal, err := f.app.FindFirstRecordByData("goals", "goalId", "ice")
	if err != nil {
		t.Fatalf("find goal: %v", err)
	}
	if got := goal.GetString("completedOn"); got != "2026-12-12" {
		t.Fatalf("completedOn = %q, want 2026-12-12", got)
	}

	f.run(t, "parent sees the redeemed goal date", tests.ApiScenario{
		Method:          http.MethodGet,
		URL:             "/api/collections/goals/records",
		Headers:         f.auth("a"),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"goalId":"ice"`, `"completedOn":"2026-12-12"`},
	})
}

func TestParentGoalsAreValidatedAndFamilyScoped(t *testing.T) {
	f := newFixture(t)
	device := f.devices["a"].Id

	scenarios := []tests.ApiScenario{
		{
			Name:               "parent a cannot create a goal for another family",
			Method:             http.MethodPost,
			URL:                "/api/collections/goals/records",
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"device":"` + f.devices["b"].Id + `","goalId":"g1","title":"Trip","cost":10}`),
			ExpectedStatus:     400,
			NotExpectedContent: []string{`"goalId":"g1"`},
		},
		{
			Name:               "a blank goal title is refused",
			Method:             http.MethodPost,
			URL:                "/api/collections/goals/records",
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"device":"` + device + `","goalId":"g1","title":" ","cost":10}`),
			ExpectedStatus:     400,
			NotExpectedContent: []string{`"goalId":"g1"`},
		},
		{
			Name:               "a goal must cost points",
			Method:             http.MethodPost,
			URL:                "/api/collections/goals/records",
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"device":"` + device + `","goalId":"g1","title":"Trip","cost":0}`),
			ExpectedStatus:     400,
			NotExpectedContent: []string{`"goalId":"g1"`},
		},
	}
	for _, scenario := range scenarios {
		scenario.TestAppFactory = func(t testing.TB) *tests.TestApp { return f.app }
		scenario.DisableTestAppCleanup = true
		t.Run(scenario.Name, scenario.Test)
	}
}

// A phone export made before a parent created or archived a goal must not
// overwrite it or archive the parent's new goal.
func TestStaleKidUploadKeepsNewerParentGoal(t *testing.T) {
	f := newFixture(t)
	device := f.devices["a"].Id

	f.run(t, "parent creates a goal", tests.ApiScenario{
		Method:          http.MethodPost,
		URL:             "/api/collections/goals/records",
		Headers:         f.auth("a"),
		Body:            strings.NewReader(`{"device":"` + device + `","goalId":"new-goal","title":"Park","cost":30,"icon":"walk"}`),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"goalId":"new-goal"`},
	})

	// The export is older than the parent's write, and does not mention it.
	f.upload(t, "a", exportWithStatuses("2026-12-12T08:30:00Z", map[string]string{
		"brush": "pending",
	}))

	goal, err := f.app.FindFirstRecordByData("goals", "goalId", "new-goal")
	if err != nil {
		t.Fatalf("find goal: %v", err)
	}
	if goal.GetBool("archived") {
		t.Fatal("a stale upload archived the parent's new goal")
	}
	if goal.GetString("source") != "parent" {
		t.Fatalf("source = %q, want parent", goal.GetString("source"))
	}
	if goal.GetString("title") != "Park" || goal.GetInt("cost") != 30 {
		t.Fatalf("parent goal changed: %s / %d", goal.GetString("title"), goal.GetInt("cost"))
	}
}

func TestKidSeesParentGoalThroughChangesSince(t *testing.T) {
	f := newFixture(t)
	device := f.devices["a"].Id
	f.create(t, "goals", map[string]any{
		"device": device,
		"goalId": "g1",
		"title":  "Trip",
		"cost":   100,
		"icon":   "gift",
		"source": "parent",
	})

	f.run(t, "kid pulls parent goal", tests.ApiScenario{
		Method:          http.MethodGet,
		URL:             "/api/axo/changes?since=2026-01-01T00:00:00Z",
		Headers:         f.kidAuth("a"),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"goalId":"g1"`},
	})
}
