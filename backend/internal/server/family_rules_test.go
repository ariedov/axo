package server_test

import (
	"crypto/sha256"
	"encoding/hex"
	"net/http"
	"strings"
	"testing"

	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tests"

	"github.com/ariedov/axo/backend/internal/server"
	_ "github.com/ariedov/axo/backend/migrations"
)

// fixture is one family with one parent and one child device, so a test can
// assert that a parent never sees the other family's data.
type fixture struct {
	app      *tests.TestApp
	families map[string]*core.Record
	parents  map[string]*core.Record
	tokens   map[string]string
	devices  map[string]*core.Record
	// kidTokens are the plain device tokens behind each device's tokenHash.
	kidTokens map[string]string
}

func newFixture(t *testing.T) *fixture {
	t.Helper()

	app, err := tests.NewTestApp()
	if err != nil {
		t.Fatalf("test app: %v", err)
	}
	t.Cleanup(app.Cleanup)

	// The Axo routes live on the app's own router. No FCM credentials in
	// tests: events are recorded but pushes are skipped, which is exactly how
	// the pull path is exercised.
	app.OnServe().BindFunc(func(e *core.ServeEvent) error {
		server.Register(app, e.Router, "", "")
		return e.Next()
	})

	f := &fixture{
		app:       app,
		families:  map[string]*core.Record{},
		parents:   map[string]*core.Record{},
		tokens:    map[string]string{},
		devices:   map[string]*core.Record{},
		kidTokens: map[string]string{},
	}

	for _, key := range []string{"a", "b"} {
		f.families[key] = f.create(t, "families", map[string]any{"name": "family " + key})
		f.parents[key] = f.create(t, "users", map[string]any{
			"email":           "parent-" + key + "@example.com",
			"password":        "Passw0rd-" + key + "-123456",
			"passwordConfirm": "Passw0rd-" + key + "-123456",
			"name":            "parent " + key,
			"family":          f.families[key].Id,
		})
		token, err := f.parents[key].NewAuthToken()
		if err != nil {
			t.Fatalf("auth token: %v", err)
		}
		f.tokens[key] = token

		f.kidTokens[key] = "axo_kid_" + key
		sum := sha256.Sum256([]byte(f.kidTokens[key]))
		f.devices[key] = f.create(t, "devices", map[string]any{
			"user":      f.parents[key].Id,
			"family":    f.families[key].Id,
			"name":      "child " + key,
			"platform":  "android",
			"tokenHash": hex.EncodeToString(sum[:]),
		})
		f.create(t, "device_state", map[string]any{
			"device": f.devices[key].Id,
			"points": 7,
		})
		f.create(t, "days", map[string]any{
			"device": f.devices[key].Id,
			"day":    "2026-12-12",
			"total":  3,
		})
		f.create(t, "tasks", map[string]any{
			"device": f.devices[key].Id,
			"taskId": "dishes",
			"title":  "dishes " + key,
		})
		f.create(t, "task_statuses", map[string]any{
			"device": f.devices[key].Id,
			"day":    "2026-12-12",
			"taskId": "dishes",
			"status": "pending",
			"title":  "dishes " + key,
		})
	}
	return f
}

func (f *fixture) create(t *testing.T, collection string, values map[string]any) *core.Record {
	t.Helper()

	record := core.NewRecord(f.collection(t, collection))
	for key, value := range values {
		record.Set(key, value)
	}
	if err := f.app.Save(record); err != nil {
		t.Fatalf("save %s: %v", collection, err)
	}
	return record
}

func (f *fixture) collection(t *testing.T, name string) *core.Collection {
	t.Helper()

	collection, err := f.app.FindCollectionByNameOrId(name)
	if err != nil {
		t.Fatalf("collection %s: %v", name, err)
	}
	return collection
}

// kidAuth is what the child's own app sends: its device token, never a parent.
func (f *fixture) kidAuth(key string) map[string]string {
	return map[string]string{"Authorization": "Bearer " + f.kidTokens[key]}
}

func (f *fixture) auth(key string) map[string]string {
	return map[string]string{"Authorization": f.tokens[key]}
}

// A parent reads only their own family's devices and derived data.
func TestParentSeesOnlyOwnFamily(t *testing.T) {
	f := newFixture(t)
	a, b := f.devices["a"], f.devices["b"]

	scenarios := []tests.ApiScenario{
		{
			Name:               "parent a lists devices",
			Method:             http.MethodGet,
			URL:                "/api/collections/devices/records",
			Headers:            f.auth("a"),
			ExpectedStatus:     200,
			ExpectedContent:    []string{a.Id},
			NotExpectedContent: []string{b.Id},
		},
		{
			Name:               "parent a cannot open parent b's device",
			Method:             http.MethodGet,
			URL:                "/api/collections/devices/records/" + b.Id,
			Headers:            f.auth("a"),
			ExpectedStatus:     404,
			NotExpectedContent: []string{"child b"},
		},
		{
			Name:               "parent a lists state of own family only",
			Method:             http.MethodGet,
			URL:                "/api/collections/device_state/records",
			Headers:            f.auth("a"),
			ExpectedStatus:     200,
			ExpectedContent:    []string{a.Id},
			NotExpectedContent: []string{b.Id},
		},
		{
			Name:               "parent a lists days of own family only",
			Method:             http.MethodGet,
			URL:                "/api/collections/days/records",
			Headers:            f.auth("a"),
			ExpectedStatus:     200,
			ExpectedContent:    []string{a.Id},
			NotExpectedContent: []string{b.Id},
		},
		{
			Name:               "parent a lists tasks of own family only",
			Method:             http.MethodGet,
			URL:                "/api/collections/tasks/records",
			Headers:            f.auth("a"),
			ExpectedStatus:     200,
			ExpectedContent:    []string{"dishes a"},
			NotExpectedContent: []string{"dishes b"},
		},
		{
			Name:               "parent a cannot list uploads of the other family",
			Method:             http.MethodGet,
			URL:                "/api/collections/uploads/records",
			Headers:            f.auth("a"),
			ExpectedStatus:     200,
			NotExpectedContent: []string{b.Id},
		},
	}
	for _, scenario := range scenarios {
		scenario.TestAppFactory = func(t testing.TB) *tests.TestApp { return f.app }
		scenario.DisableTestAppCleanup = true
		t.Run(scenario.Name, scenario.Test)
	}
}

// Cross-family writes are refused, and a parent cannot move themselves into
// another family by editing their own account.
func TestCrossFamilyWritesAreRefused(t *testing.T) {
	f := newFixture(t)
	otherTask := f.create(t, "task_statuses", map[string]any{
		"device": f.devices["b"].Id,
		"day":    "2026-12-11",
		"taskId": "laundry",
		"status": "pending",
		"title":  "laundry b",
	})

	scenarios := []tests.ApiScenario{
		{
			Name:               "parent a cannot verify parent b's task",
			Method:             http.MethodPatch,
			URL:                "/api/collections/task_statuses/records/" + otherTask.Id,
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"status":"verified"}`),
			ExpectedStatus:     404,
			NotExpectedContent: []string{"verified"},
		},
		{
			Name:               "parent a cannot create a task on parent b's device",
			Method:             http.MethodPost,
			URL:                "/api/collections/tasks/records",
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"device":"` + f.devices["b"].Id + `","taskId":"sneaky","title":"sneaky"}`),
			ExpectedStatus:     400,
			NotExpectedContent: []string{"sneaky"},
		},
		{
			Name:               "parent a cannot read another family",
			Method:             http.MethodGet,
			URL:                "/api/collections/families/records/" + f.families["b"].Id,
			Headers:            f.auth("a"),
			ExpectedStatus:     404,
			NotExpectedContent: []string{"family b"},
		},
		{
			Name:               "parent cannot join another family by editing their record",
			Method:             http.MethodPatch,
			URL:                "/api/collections/users/records/" + f.parents["a"].Id,
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"family":"` + f.families["b"].Id + `"}`),
			ExpectedStatus:     403,
			NotExpectedContent: []string{f.families["b"].Id},
		},
	}
	for _, scenario := range scenarios {
		scenario.TestAppFactory = func(t testing.TB) *tests.TestApp { return f.app }
		scenario.DisableTestAppCleanup = true
		t.Run(scenario.Name, scenario.Test)
	}

	reloaded, err := f.app.FindRecordById("users", f.parents["a"].Id)
	if err != nil {
		t.Fatalf("reload parent a: %v", err)
	}
	if got := reloaded.GetString("family"); got != f.families["a"].Id {
		t.Fatalf("parent a moved into family %q", got)
	}
}

// A parent account without a family sees nothing at all.
func TestParentWithoutFamilySeesNothing(t *testing.T) {
	f := newFixture(t)
	lonely := f.create(t, "users", map[string]any{
		"email":           "lonely@example.com",
		"password":        "Passw0rd-lonely-123456",
		"passwordConfirm": "Passw0rd-lonely-123456",
	})
	token, err := lonely.NewAuthToken()
	if err != nil {
		t.Fatalf("auth token: %v", err)
	}

	scenario := tests.ApiScenario{
		Name:                  "no family, no devices",
		Method:                http.MethodGet,
		URL:                   "/api/collections/devices/records",
		Headers:               map[string]string{"Authorization": token},
		ExpectedStatus:        200,
		NotExpectedContent:    []string{f.devices["a"].Id, f.devices["b"].Id},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	t.Run(scenario.Name, scenario.Test)
}

// Two parents of the same family both see every child of that family.
// The kid app reports itself as "Axo"; the household renames the child from the
// parent app, and only within its own family.
func TestParentsRenameTheirOwnChild(t *testing.T) {
	f := newFixture(t)
	own := f.devices["a"]
	other := f.devices["b"]

	scenarios := []tests.ApiScenario{
		{
			Name:            "a parent renames the child",
			Method:          http.MethodPatch,
			URL:             "/api/collections/devices/records/" + own.Id,
			Headers:         f.auth("a"),
			Body:            strings.NewReader(`{"name":"  Mia  "}`),
			ExpectedStatus:  200,
			ExpectedContent: []string{`"name":"Mia"`},
		},
		{
			Name:               "the other family cannot rename it",
			Method:             http.MethodPatch,
			URL:                "/api/collections/devices/records/" + own.Id,
			Headers:            f.auth("b"),
			Body:               strings.NewReader(`{"name":"Hijacked"}`),
			ExpectedStatus:     404,
			NotExpectedContent: []string{"Hijacked"},
		},
		{
			Name:               "a blank name is refused",
			Method:             http.MethodPatch,
			URL:                "/api/collections/devices/records/" + own.Id,
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"name":"   "}`),
			ExpectedStatus:     400,
			ExpectedContent:    []string{"Give the child a name."},
			NotExpectedContent: []string{`"name":""`},
		},
		{
			Name:               "a parent still cannot rename another family's child",
			Method:             http.MethodPatch,
			URL:                "/api/collections/devices/records/" + other.Id,
			Headers:            f.auth("a"),
			Body:               strings.NewReader(`{"name":"Mine now"}`),
			ExpectedStatus:     404,
			NotExpectedContent: []string{"Mine now"},
		},
	}
	for _, scenario := range scenarios {
		scenario.TestAppFactory = func(t testing.TB) *tests.TestApp { return f.app }
		scenario.DisableTestAppCleanup = true
		t.Run(scenario.Name, scenario.Test)
	}
}

func TestSecondParentSharesTheFamily(t *testing.T) {
	f := newFixture(t)
	coParent := f.create(t, "users", map[string]any{
		"email":           "co-parent@example.com",
		"password":        "Passw0rd-co-123456",
		"passwordConfirm": "Passw0rd-co-123456",
		"family":          f.families["a"].Id,
	})
	token, err := coParent.NewAuthToken()
	if err != nil {
		t.Fatalf("auth token: %v", err)
	}

	scenarios := []tests.ApiScenario{
		{
			Name:               "co-parent lists the same children",
			Method:             http.MethodGet,
			URL:                "/api/collections/devices/records",
			Headers:            map[string]string{"Authorization": token},
			ExpectedStatus:     200,
			ExpectedContent:    []string{f.devices["a"].Id},
			NotExpectedContent: []string{f.devices["b"].Id},
		},
		{
			Name:               "co-parent reads the other family's child as missing",
			Method:             http.MethodGet,
			URL:                "/api/collections/devices/records/" + f.devices["b"].Id,
			Headers:            map[string]string{"Authorization": token},
			ExpectedStatus:     404,
			NotExpectedContent: []string{"child b"},
		},
	}
	for _, scenario := range scenarios {
		scenario.TestAppFactory = func(t testing.TB) *tests.TestApp { return f.app }
		scenario.DisableTestAppCleanup = true
		t.Run(scenario.Name, scenario.Test)
	}
}
