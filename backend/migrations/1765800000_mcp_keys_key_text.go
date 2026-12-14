package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

// Earlier migration 1765700000 re-typed mcp_keys.key as a `password` field so
// the dashboard would show the password autogenerate button. That doesn't work:
// PocketBase's record editor only renders a password `input` for auth
// collections (where it is special-cased), so on this base collection the `key`
// field ended up invisible in the dashboard (present in the schema, but never
// rendered).
//
// It is back to a plain `text` field, which the dashboard renders normally.
// Key generation is unchanged: leave `key` blank when creating the record and
// the backend auto-generates a strong key, hashes it into `keyHash`, and keeps
// the plaintext in `key` so an admin can copy it from the dashboard record. No
// UI hook can inject a dashboard generate button in this PocketBase version, so
// minting a random key is done by leaving the field blank.
func init() {
	m.Register(func(app core.App) error {
		collection, err := app.FindCollectionByNameOrId("mcp_keys")
		if err != nil {
			return err
		}
		collection.Fields.RemoveByName("key")
		collection.Fields.Add(textField("key", false, 256))
		return app.Save(collection)
	}, func(app core.App) error {
		collection, err := app.FindCollectionByNameOrId("mcp_keys")
		if err != nil {
			return nil
		}
		collection.Fields.RemoveByName("key")
		collection.Fields.Add(&core.PasswordField{
			Name: "key",
			Min:  24,
			Max:  71,
		})
		return app.Save(collection)
	})
}
