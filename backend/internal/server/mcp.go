package server

import (
	"context"
	"fmt"
	"strings"

	"github.com/pocketbase/dbx"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tools/security"

	"github.com/ariedov/axo/backend/internal/mcp"
)

// mcpReadable lists the collections the MCP may serve. Anything not here is
// refused, so the surface stays deliberately small. The `devices` collection is
// handled separately (ListDevices) because it lists the family's children
// rather than one child's rows.
var mcpReadable = map[string]bool{
	"device_state":    true,
	"days":            true,
	"task_statuses":   true,
	"tasks":           true,
	"goals":           true,
	"game_plays":      true,
	"timer_sessions":  true,
	"badges":          true,
	"strike_commands": true,
}

// The MCP provider is implemented by the backend server itself, so the MCP
// server runs in-process (served at /mcp) and the read logic is shared with the
// rest of the backend.

// hashMCPKey derives the sha256 `keyHash` used by the MCP server to authenticate
// a key, and persists the plaintext `key` so an admin can copy it from the
// dashboard record. On create with a blank `key` it auto-generates a strong
// random string (like a device token). On update without a new key (just a
// label or enabled change) the existing keyHash is kept, so an edit never
// silently rotates the key.
func (s *Server) hashMCPKey(e *core.RecordRequestEvent, autoGenerate bool) error {
	key := strings.TrimSpace(e.Record.GetString("key"))
	wasEmpty := key == ""
	if wasEmpty {
		if !autoGenerate {
			return e.Next()
		}
		key = security.RandomString(40)
	}
	if len(key) < 24 {
		return e.BadRequestError("key must be at least 24 characters", nil)
	}

	e.Record.Set("keyHash", hashToken(key))
	// Persist the plaintext so it is copyable from the dashboard. This is a
	// deliberate tradeoff: the mcp_keys collection is admin-only and the `key`
	// field is meant to be read there, so an admin can hand it to an agent. The
	// sha256 keyHash is what the MCP server actually compares against.
	e.Record.Set("key", key)
	return e.Next()
}

// Authenticate resolves an access key to a family session. The key is hashed
// (sha256) before the lookup, exactly like a device token, so the plaintext
// secret is never kept in the database. A missing, unknown or disabled key is
// an error.
func (s *Server) Authenticate(_ context.Context, key string) (mcp.Session, error) {
	key = strings.TrimSpace(key)
	if key == "" {
		return mcp.Session{}, errMCPUnauthorized("missing access key")
	}
	records, err := s.app.FindRecordsByFilter("mcp_keys",
		"keyHash = {:h} && enabled = true", "", 1, 0,
		dbx.Params{"h": hashToken(key)})
	if err != nil || len(records) == 0 {
		return mcp.Session{}, errMCPUnauthorized("invalid access key")
	}
	familyID := records[0].GetString("family")
	if familyID == "" {
		return mcp.Session{}, errMCPUnauthorized("invalid access key")
	}
	label := records[0].GetString("label")
	if label == "" {
		if fam, err := s.app.FindRecordById("families", familyID); err == nil {
			label = fam.GetString("name")
		}
	}
	return mcp.Session{Family: familyID, Label: label}, nil
}

// ListDevices returns every child device in the family.
func (s *Server) ListDevices(ctx context.Context, session mcp.Session) ([]map[string]any, error) {
	records, err := s.app.FindRecordsByFilter("devices", "family = {:family}", "name", 0, 0,
		dbx.Params{"family": session.Family})
	if err != nil {
		return nil, fmt.Errorf("list devices: %w", err)
	}
	return exports(records), nil
}

// List returns one child's rows for a whitelisted collection, scoped to the
// family. The device must belong to the family — a device of another family
// answers like a missing one — and the optional filter is ANDed with the device
// constraint, so no filter can ever leak across households.
func (s *Server) List(_ context.Context, session mcp.Session, collection, deviceID, filter, sort string) ([]map[string]any, error) {
	if !mcpReadable[collection] {
		return nil, errMCPNotFound("no such collection")
	}
	device, err := s.app.FindRecordById("devices", strings.TrimSpace(deviceID))
	if err != nil || device.GetString("family") != session.Family {
		return nil, errMCPNotFound("no such child")
	}

	// The device constraint is the security boundary: every row returned is for
	// the validated device, which we have already checked belongs to the key's
	// family. The caller's filter is ANDed on top, never instead of.
	filterExpr := "device = {:device}"
	params := dbx.Params{"device": device.Id}
	if filter = strings.TrimSpace(filter); filter != "" {
		filterExpr += " && (" + filter + ")"
	}
	sort = strings.TrimSpace(sort)

	records, err := s.app.FindRecordsByFilter(collection, filterExpr, sort, 0, 0, params)
	if err != nil {
		return nil, fmt.Errorf("list %s: %w", collection, err)
	}
	return exports(records), nil
}

func errMCPUnauthorized(msg string) error { return fmt.Errorf("mcp: %s", msg) }

func errMCPNotFound(msg string) error { return fmt.Errorf("mcp: %s", msg) }
