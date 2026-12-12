package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

// Parent-given strikes travel to the child as commands, the same way
// parent-created tasks do: a parent writes a row, the kid app applies it to its
// own strike state through the code path it already uses (penalty points, Axo
// reaction, strike day) and reports back with `appliedAt`.
//
// The kid app stays the only writer of `device_state`, so an upload can never
// undo a parent's decision and a parent can never fight the child's export.
func init() {
	m.Register(func(app core.App) error {
		devices, err := app.FindCollectionByNameOrId("devices")
		if err != nil {
			return err
		}

		commands := baseCollection("strike_commands",
			relation("device", devices.Id, true, true),
			textField("action", true, 10),
			textField("by", false, 120),
			dateField("appliedAt", false),
		)
		commands.ListRule = deviceFamilyRule()
		commands.ViewRule = deviceFamilyRule()
		// A parent of the family gives or forgives a strike; only the kid app's
		// ack endpoint marks it applied, so update and delete stay locked.
		commands.CreateRule = deviceFamilyRule()
		commands.UpdateRule = nil
		commands.DeleteRule = nil
		commands.Indexes = []string{
			"CREATE INDEX idx_strike_commands_device ON strike_commands (device)",
		}
		return app.Save(commands)
	}, func(app core.App) error {
		collection, err := app.FindCollectionByNameOrId("strike_commands")
		if err != nil {
			return nil
		}
		return app.Delete(collection)
	})
}
