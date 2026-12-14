package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

// mcp_keys holds the read-only access keys agents use to query a family's
// progress over the MCP server. Only a sha256 hash of each key is stored (the
// same pattern as devices.tokenHash): a parent types the plaintext into the
// dashboard `key` field, a request hook hashes it into keyHash and clears the
// plaintext, so the secret never persists. The collection is admin-only —
// parents and devices never manage it, and the MCP read route only ever
// compares hashes.
func init() {
	m.Register(func(app core.App) error {
		families, err := app.FindCollectionByNameOrId("families")
		if err != nil {
			return err
		}

		keys := baseCollection("mcp_keys",
			relation("family", families.Id, true, true),
			// The plaintext key a parent types in; the hash hook clears it.
			textField("key", false, 256),
			// The only thing persisted: sha256 of the key. Hidden so it never
			// shows up in API responses.
			&core.TextField{Name: "keyHash", Hidden: true, Required: true, Max: 120},
			textField("label", false, 200),
			&core.BoolField{Name: "enabled"},
		)
		// Admin-only: created and revoked in the PocketBase dashboard. Every
		// rule is locked so a parent or device client cannot read or touch them.
		keys.ListRule = nil
		keys.ViewRule = nil
		keys.CreateRule = nil
		keys.UpdateRule = nil
		keys.DeleteRule = nil
		keys.Indexes = []string{
			"CREATE UNIQUE INDEX idx_mcp_keys_keyHash ON mcp_keys (keyHash)",
			"CREATE INDEX idx_mcp_keys_family ON mcp_keys (family)",
		}
		return app.Save(keys)
	}, func(app core.App) error {
		collection, err := app.FindCollectionByNameOrId("mcp_keys")
		if err != nil {
			return nil
		}
		return app.Delete(collection)
	})
}
