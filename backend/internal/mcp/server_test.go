package mcp

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/mark3labs/mcp-go/mcp"
)

// fakeProvider records calls and returns canned data, so the MCP protocol layer
// is tested without PocketBase.
type fakeProvider struct {
	sessions map[string]Session // key -> session ("" means unknown)
	devices  []map[string]any
	rows     []map[string]any
	got      []fakeCall
}

type fakeCall struct {
	session    Session
	collection string
	device     string
	filter     string
	sort       string
}

func (f *fakeProvider) Authenticate(_ context.Context, key string) (Session, error) {
	s, ok := f.sessions[key]
	if !ok || s.Family == "" {
		return Session{}, errors.New("unauthorized")
	}
	return s, nil
}

func (f *fakeProvider) ListDevices(_ context.Context, s Session) ([]map[string]any, error) {
	return f.devices, nil
}

func (f *fakeProvider) List(_ context.Context, s Session, collection, device, filter, sort string) ([]map[string]any, error) {
	f.got = append(f.got, fakeCall{session: s, collection: collection, device: device, filter: filter, sort: sort})
	return f.rows, nil
}

func TestAuthMiddleware(t *testing.T) {
	prov := &fakeProvider{sessions: map[string]Session{
		"key-a": {Family: "fam-a", Label: "Family A"},
		"key-b": {Family: "fam-b", Label: "Family B"},
	}}
	svc := NewService(prov)

	var saw Session
	inner := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		saw, _ = sessionFrom(r.Context())
		w.WriteHeader(http.StatusOK)
	})
	h := svc.auth(inner)

	for name, tc := range map[string]struct {
		auth   string
		code   int
		expect string
	}{
		"no key":      {"", http.StatusUnauthorized, ""},
		"unknown key": {"nope", http.StatusUnauthorized, ""},
		"key a":       {"key-a", http.StatusOK, "fam-a"},
		"key b":       {"key-b", http.StatusOK, "fam-b"},
	} {
		t.Run(name, func(t *testing.T) {
			saw = Session{}
			rec := httptest.NewRecorder()
			r := httptest.NewRequest(http.MethodPost, "/mcp", nil)
			if tc.auth != "" {
				r.Header.Set("Authorization", "Bearer "+tc.auth)
			}
			h.ServeHTTP(rec, r)
			if rec.Code != tc.code {
				t.Fatalf("status = %d, want %d", rec.Code, tc.code)
			}
			if tc.expect == "" {
				if saw.Family != "" {
					t.Fatalf("expected no session bound, got %+v", saw)
				}
				return
			}
			if saw.Family != tc.expect {
				t.Fatalf("expected family %q in context, got %+v", tc.expect, saw)
			}
		})
	}
}

func TestListChildrenReturnsFamilyChildren(t *testing.T) {
	prov := &fakeProvider{
		sessions: map[string]Session{"key-a": {Family: "fam-a", Label: "Family A"}},
		devices: []map[string]any{
			{"id": "d1", "name": "Marta", "platform": "android"},
			{"id": "d2", "name": "Olena", "platform": "android"},
		},
	}
	svc := NewService(prov)
	ctx := context.WithValue(context.Background(), sessionKey{}, Session{Family: "fam-a", Label: "Family A"})

	res, err := svc.handleListChildren(ctx, requestWithArgs(nil))
	if err != nil {
		t.Fatalf("handleListChildren: %v", err)
	}
	if res.IsError {
		t.Fatalf("unexpected error result: %v", res)
	}
	raw, _ := json.Marshal(res)
	for _, want := range []string{"Family A", "Marta", "Olena"} {
		if !strings.Contains(string(raw), want) {
			t.Fatalf("result missing %q: %s", want, raw)
		}
	}
}

func TestListPassesDeviceFilterSortToProvider(t *testing.T) {
	prov := &fakeProvider{
		sessions: map[string]Session{"key-a": {Family: "fam-a"}},
		rows:     []map[string]any{{"day": "2026-12-12"}},
	}
	svc := NewService(prov)
	ctx := context.WithValue(context.Background(), sessionKey{}, Session{Family: "fam-a"})

	_, err := svc.handleDayHistory(ctx, requestWithArgs(map[string]any{
		"child_id": "d1", "from": "2026-12-01", "to": "2026-12-12",
	}))
	if err != nil {
		t.Fatalf("handleDayHistory: %v", err)
	}
	if len(prov.got) != 1 {
		t.Fatalf("expected 1 provider call, got %d", len(prov.got))
	}
	c := prov.got[0]
	if c.collection != "days" || c.device != "d1" || c.sort != "-day" {
		t.Fatalf("unexpected provider call: %+v", c)
	}
	if c.filter != `day >= "2026-12-01" && day <= "2026-12-12"` {
		t.Fatalf("unexpected filter: %q", c.filter)
	}
}

func TestRequiresChildID(t *testing.T) {
	if _, err := requireChild(map[string]any{}); err == nil {
		t.Fatal("expected error for missing child_id")
	}
	if _, err := requireChild(map[string]any{"child_id": "  d1  "}); err != nil {
		t.Fatalf("expected trimmed id to pass: %v", err)
	}
}

func TestDayRangeHelper(t *testing.T) {
	if got := dayRange("day", "2026-01-01", "2026-01-31"); got != `day >= "2026-01-01" && day <= "2026-01-31"` {
		t.Fatalf("dayRange: %q", got)
	}
	if got := dayRange("day", "", ""); got != "" {
		t.Fatalf("empty dayRange should be empty, got %q", got)
	}
}

// requestWithArgs builds a CallToolRequest carrying the given arguments.
func requestWithArgs(args map[string]any) mcp.CallToolRequest {
	if args == nil {
		args = map[string]any{}
	}
	return mcp.CallToolRequest{Params: mcp.CallToolParams{Arguments: args}}
}
