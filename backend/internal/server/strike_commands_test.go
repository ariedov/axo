package server_test

import (
	"net/http"
	"strings"
	"testing"

	"github.com/pocketbase/dbx"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tests"
)

// A parent gives a strike from the parent app; the child's own app picks it up
// as a pending command, applies it and acks it. The kid app stays the only
// writer of device_state.
func TestStrikeCommandsReachTheChildOnce(t *testing.T) {
	f := newFixture(t)

	create := tests.ApiScenario{
		Name:                  "parent a gives a strike",
		Method:                http.MethodPost,
		URL:                   "/api/collections/strike_commands/records",
		Headers:               f.auth("a"),
		Body:                  strings.NewReader(`{"device":"` + f.devices["a"].Id + `","action":"add"}`),
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"action":"add"`, `"by":"parent a"`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	create.Test(t)

	changes := tests.ApiScenario{
		Name:                  "kid a sees the pending strike",
		Method:                http.MethodGet,
		URL:                   "/api/axo/changes",
		Headers:               f.kidAuth("a"),
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"strikes":[`, `"action":"add"`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	changes.Test(t)

	command := f.firstStrikeCommand(t, f.devices["a"].Id)

	foreign := tests.ApiScenario{
		Name:                  "kid b cannot ack kid a's strike",
		Method:                http.MethodPost,
		URL:                   "/api/axo/strikes/applied",
		Headers:               f.kidAuth("b"),
		Body:                  strings.NewReader(`{"ids":["` + command.Id + `"]}`),
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"applied":0`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	foreign.Test(t)

	ack := tests.ApiScenario{
		Name:                  "kid a acks the strike",
		Method:                http.MethodPost,
		URL:                   "/api/axo/strikes/applied",
		Headers:               f.kidAuth("a"),
		Body:                  strings.NewReader(`{"ids":["` + command.Id + `"]}`),
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"applied":1`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	ack.Test(t)

	gone := tests.ApiScenario{
		Name:                  "the strike is not handed out twice",
		Method:                http.MethodGet,
		URL:                   "/api/axo/changes",
		Headers:               f.kidAuth("a"),
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"strikes":[]`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	gone.Test(t)

	history := tests.ApiScenario{
		Name:                  "the parent still sees the strike in the history",
		Method:                http.MethodGet,
		URL:                   "/api/collections/strike_commands/records?sort=-created",
		Headers:               f.auth("a"),
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"action":"add"`, `"appliedAt"`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	history.Test(t)
}

func TestStrikeCommandsAreFamilyScoped(t *testing.T) {
	f := newFixture(t)

	scenarios := []tests.ApiScenario{
		{
			Name:               "parent a cannot give a strike to another family's child",
			Method:             http.MethodPost,
			URL:                "/api/collections/strike_commands/records",
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"device":"` + f.devices["b"].Id + `","action":"add"}`),
			ExpectedStatus:     400,
			NotExpectedContent: []string{`"action":"add"`},
		},
		{
			Name:               "an unknown action is refused",
			Method:             http.MethodPost,
			URL:                "/api/collections/strike_commands/records",
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"device":"` + f.devices["a"].Id + `","action":"explode"}`),
			ExpectedStatus:     400,
			NotExpectedContent: []string{`"explode"`},
		},
		{
			Name:   "a parent cannot edit a strike after giving it",
			Method: http.MethodPatch,
			URL: "/api/collections/strike_commands/records/" + f.create(t, "strike_commands", map[string]any{
				"device": f.devices["a"].Id,
				"action": "add",
			}).Id,
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"action":"clear"}`),
			ExpectedStatus:     403,
			NotExpectedContent: []string{`"clear"`},
		},
	}
	for _, scenario := range scenarios {
		scenario.TestAppFactory = func(t testing.TB) *tests.TestApp { return f.app }
		scenario.DisableTestAppCleanup = true
		t.Run(scenario.Name, scenario.Test)
	}
}

func (f *fixture) firstStrikeCommand(t *testing.T, deviceID string) *core.Record {
	t.Helper()

	records, err := f.app.FindRecordsByFilter("strike_commands", "device = {:device}", "-created", 1, 0, dbx.Params{"device": deviceID})
	if err != nil || len(records) == 0 {
		t.Fatalf("no strike command for %s: %v", deviceID, err)
	}
	return records[0]
}
