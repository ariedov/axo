package server_test

import (
	"fmt"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/pocketbase/dbx"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tests"
	"github.com/pocketbase/pocketbase/tools/types"
)

// An unlinked phone must not keep receiving parent actions: its push
// subscription and the events still waiting for it are removed.
func TestParentUnlinkCutsOffPush(t *testing.T) {
	f := newFixture(t)

	// The kid registered for push and has a pending event (a strike) waiting.
	f.run(t, "kid registers push", tests.ApiScenario{
		Method:          http.MethodPost,
		URL:             "/api/axo/push/register",
		Headers:         f.kidAuth("a"),
		Body:            strings.NewReader(`{"token":"fcm_token","platform":"android"}`),
		ExpectedStatus:  200,
		ExpectedContent: []string{`"registered":true`},
	})

	// Register + give a strike, so there is an un-acked push_events row.
	f.run(t, "parent gives a strike", tests.ApiScenario{
		Method:          http.MethodPost,
		URL:             "/api/collections/strike_commands/records",
		Headers:         f.auth("a"),
		Body:            strings.NewReader(fmt.Sprintf(`{"device":%q,"action":"add"}`, f.devices["a"].Id)),
		ExpectedStatus:  200,
	})

	subs, _ := f.app.FindRecordsByFilter("push_subscriptions", "device = {:d}",
		"", 0, 0, dbx.Params{"d": f.devices["a"].Id})
	if len(subs) != 1 {
		t.Fatalf("want one subscription before unlink, got %d", len(subs))
	}
	if len(f.events(t, "a")) == 0 {
		t.Fatal("want a pending event before unlink")
	}

	revoke := tests.ApiScenario{
		Name:                  "a parent unlinks the child",
		Method:                http.MethodPost,
		URL:                   "/api/axo/link/revoke",
		Headers:               map[string]string{"Authorization": f.tokens["a"], "Content-Type": "application/json"},
		Body:                  strings.NewReader(`{"device":"` + f.devices["a"].Id + `"}`),
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"deviceId":"` + f.devices["a"].Id + `"`, `"unlinkedAt":"`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	revoke.Test(t)

	subs, err := f.app.FindRecordsByFilter("push_subscriptions", "device = {:d}",
		"", 0, 0, dbx.Params{"d": f.devices["a"].Id})
	if err != nil {
		t.Fatalf("re-read subscriptions: %v", err)
	}
	if len(subs) != 0 {
		t.Fatalf("want no push subscriptions after unlink, got %d", len(subs))
	}
	if len(f.events(t, "a")) != 0 {
		t.Fatalf("want no pending events after unlink, got %d", len(f.events(t, "a")))
	}
}

// A parent unlinking a child takes the phone's token away but keeps everything
// the child already sent, so the family never loses history to a mis-tap.
func TestParentUnlinksAChild(t *testing.T) {
	f := newFixture(t)
	device := f.devices["a"]
	before := device.GetString("tokenHash")

	revoke := tests.ApiScenario{
		Name:                  "a parent unlinks a child",
		Method:                http.MethodPost,
		URL:                   "/api/axo/link/revoke",
		Headers:               map[string]string{"Authorization": f.tokens["a"], "Content-Type": "application/json"},
		Body:                  strings.NewReader(`{"device":"` + device.Id + `"}`),
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"deviceId":"` + device.Id + `"`, `"unlinkedAt":"`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	revoke.Test(t)

	// The phone's copy of the token no longer authenticates anything.
	denied := tests.ApiScenario{
		Name:                  "the unlinked phone is refused",
		Method:                http.MethodGet,
		URL:                   "/api/axo/device/me",
		Headers:               map[string]string{"Authorization": "Bearer " + f.kidTokens["a"]},
		ExpectedStatus:        401,
		ExpectedContent:       []string{`"message":"Invalid device token."`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	denied.Test(t)

	reloaded, err := f.app.FindRecordById("devices", device.Id)
	if err != nil {
		t.Fatalf("reload device: %v", err)
	}
	if reloaded.GetString("unlinkedAt") == "" {
		t.Fatal("device should be marked unlinked")
	}
	if reloaded.GetString("linkedAt") != "" {
		t.Fatal("an unlinked device should have no linkedAt")
	}
	if reloaded.GetString("tokenHash") == before {
		t.Fatal("the old token hash should be gone")
	}

	// The record and its history stay in the family.
	for _, collection := range []string{"days", "tasks", "task_statuses", "device_state"} {
		records, err := f.app.FindRecordsByFilter(collection, "device = {:device}", "", 0, 0, dbx.Params{"device": device.Id})
		if err != nil {
			t.Fatalf("read %s: %v", collection, err)
		}
		if len(records) == 0 {
			t.Fatalf("%s lost its rows on unlink", collection)
		}
	}

	// The parent still sees the child, now marked unlinked.
	list := tests.ApiScenario{
		Name:                  "the parent still sees the child",
		Method:                http.MethodGet,
		URL:                   "/api/collections/devices/records?perPage=50",
		Headers:               map[string]string{"Authorization": f.tokens["a"]},
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"id":"` + device.Id + `"`, `"unlinkedAt":"`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	list.Test(t)
}

func TestAnotherFamilyCannotUnlinkAChild(t *testing.T) {
	f := newFixture(t)
	device := f.devices["a"]
	before := device.GetString("tokenHash")

	foreign := tests.ApiScenario{
		Name:                  "another family's parent is refused",
		Method:                http.MethodPost,
		URL:                   "/api/axo/link/revoke",
		Headers:               map[string]string{"Authorization": f.tokens["b"], "Content-Type": "application/json"},
		Body:                  strings.NewReader(`{"device":"` + device.Id + `"}`),
		ExpectedStatus:        404,
		ExpectedContent:       []string{`"message":"No such child."`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	foreign.Test(t)

	reloaded, err := f.app.FindRecordById("devices", device.Id)
	if err != nil {
		t.Fatalf("reload device: %v", err)
	}
	if reloaded.GetString("tokenHash") != before || reloaded.GetString("unlinkedAt") != "" {
		t.Fatal("a foreign parent must not change the device")
	}

	// The child keeps working for its own family.
	me := tests.ApiScenario{
		Name:                  "the child still uploads",
		Method:                http.MethodGet,
		URL:                   "/api/axo/device/me",
		Headers:               map[string]string{"Authorization": "Bearer " + f.kidTokens["a"]},
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"id":"` + device.Id + `"`, `"points":7`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	me.Test(t)
}

func TestUnlinkTwiceKeepsTheFirstDate(t *testing.T) {
	f := newFixture(t)
	device := f.devices["a"]

	body := `{"device":"` + device.Id + `"}`
	for attempt := 0; attempt < 2; attempt++ {
		scenario := tests.ApiScenario{
			Name:                  "unlink is idempotent",
			Method:                http.MethodPost,
			URL:                   "/api/axo/link/revoke",
			Headers:               map[string]string{"Authorization": f.tokens["a"], "Content-Type": "application/json"},
			Body:                  strings.NewReader(body),
			ExpectedStatus:        200,
			ExpectedContent:       []string{`"unlinkedAt":"`},
			TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
			DisableTestAppCleanup: true,
		}
		scenario.Test(t)
	}

	reloaded, err := f.app.FindRecordById("devices", device.Id)
	if err != nil {
		t.Fatalf("reload device: %v", err)
	}
	first := reloaded.GetDateTime("unlinkedAt").Time()
	time.Sleep(1100 * time.Millisecond)

	again := tests.ApiScenario{
		Name:                  "a second unlink does not move the date",
		Method:                http.MethodPost,
		URL:                   "/api/axo/link/revoke",
		Headers:               map[string]string{"Authorization": f.tokens["a"], "Content-Type": "application/json"},
		Body:                  strings.NewReader(body),
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"deviceId":"` + device.Id + `"`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	again.Test(t)

	reloaded, err = f.app.FindRecordById("devices", device.Id)
	if err != nil {
		t.Fatalf("reload device: %v", err)
	}
	if !reloaded.GetDateTime("unlinkedAt").Time().Equal(first) {
		t.Fatalf("unlinkedAt moved from %v to %v", first, reloaded.GetDateTime("unlinkedAt").Time())
	}
}

// A phone that comes back with a new code takes its old record over: the child
// the parent named, with the points and history it already had.
func TestRelinkingReusesTheUnlinkedDevice(t *testing.T) {
	f := newFixture(t)
	device := f.devices["a"]

	unlink := tests.ApiScenario{
		Name:                  "unlink before relinking",
		Method:                http.MethodPost,
		URL:                   "/api/axo/link/revoke",
		Headers:               map[string]string{"Authorization": f.tokens["a"], "Content-Type": "application/json"},
		Body:                  strings.NewReader(`{"device":"` + device.Id + `"}`),
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"deviceId":"` + device.Id + `"`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	unlink.Test(t)

	code := f.create(t, "link_codes", map[string]any{
		"user":      f.parents["a"].Id,
		"family":    f.families["a"].Id,
		"code":      "ABCD2345WXYZ",
		"status":    "pending",
		"expiresAt": types.NowDateTime().Add(5 * time.Minute),
	})

	claim := tests.ApiScenario{
		Name:                  "the phone links again",
		Method:                http.MethodPost,
		URL:                   "/api/axo/link/claim",
		Headers:               map[string]string{"Content-Type": "application/json"},
		Body:                  strings.NewReader(`{"code":"` + code.GetString("code") + `","device":"` + device.Id + `","name":"Axo","platform":"android"}`),
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"deviceId":"` + device.Id + `"`, `"deviceName":"child a"`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	claim.Test(t)

	devices, err := f.app.FindRecordsByFilter("devices", "family = {:family}", "", 0, 0, dbx.Params{"family": f.families["a"].Id})
	if err != nil {
		t.Fatalf("read devices: %v", err)
	}
	if len(devices) != 1 {
		t.Fatalf("relinking should reuse the record, got %d devices", len(devices))
	}
	reloaded, err := f.app.FindRecordById("devices", device.Id)
	if err != nil {
		t.Fatalf("reload device: %v", err)
	}
	if reloaded.GetString("unlinkedAt") != "" {
		t.Fatal("a re-linked device must not stay unlinked")
	}
	if reloaded.GetString("linkedAt") == "" {
		t.Fatal("a re-linked device needs a fresh linkedAt")
	}
	// The parent's name survives the phone's generic "Axo".
	if reloaded.GetString("name") != "child a" {
		t.Fatalf("relinking renamed the child to %q", reloaded.GetString("name"))
	}
	states, err := f.app.FindRecordsByFilter("device_state", "device = {:device}", "", 0, 0, dbx.Params{"device": device.Id})
	if err != nil {
		t.Fatalf("read state: %v", err)
	}
	if len(states) != 1 {
		t.Fatalf("relinking should keep the one state row, got %d", len(states))
	}
}

// Only an unlinked record can be taken over; a linked child cannot be captured
// by sending its id along with a code.
func TestClaimIgnoresALinkedDevice(t *testing.T) {
	f := newFixture(t)
	linked := f.devices["a"]

	code := f.create(t, "link_codes", map[string]any{
		"user":      f.parents["a"].Id,
		"family":    f.families["a"].Id,
		"code":      "WXYZ2345ABCD",
		"status":    "pending",
		"expiresAt": types.NowDateTime().Add(5 * time.Minute),
	})

	claim := tests.ApiScenario{
		Name:                  "a linked device is not taken over",
		Method:                http.MethodPost,
		URL:                   "/api/axo/link/claim",
		Headers:               map[string]string{"Content-Type": "application/json"},
		Body:                  strings.NewReader(`{"code":"` + code.GetString("code") + `","device":"` + linked.Id + `","name":"Second"}`),
		ExpectedStatus:        200,
		ExpectedContent:       []string{`"deviceName":"Second"`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	claim.Test(t)

	devices, err := f.app.FindRecordsByFilter("devices", "family = {:family}", "", 0, 0, dbx.Params{"family": f.families["a"].Id})
	if err != nil {
		t.Fatalf("read devices: %v", err)
	}
	if len(devices) != 2 {
		t.Fatalf("a linked child must keep its record; got %d devices", len(devices))
	}
	reloaded, err := f.app.FindRecordById("devices", linked.Id)
	if err != nil {
		t.Fatalf("reload device: %v", err)
	}
	if reloaded.GetString("unlinkedAt") != "" || reloaded.GetString("name") != "child a" {
		t.Fatal("the linked child was changed")
	}
}

var _ = core.NewBaseCollection
