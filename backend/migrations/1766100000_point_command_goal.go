package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

// A point command created by marking a goal redeemed carries the goal id, so
// the kid app can skip the charge when that goal was already redeemed (and
// paid for) locally before the parent's command arrived.
func init() {
	m.Register(func(app core.App) error {
		commands, err := app.FindCollectionByNameOrId("point_commands")
		if err != nil {
			return err
		}
		if commands.Fields.GetByName("goalId") == nil {
			commands.Fields.Add(textField("goalId", false, 120))
		}
		return app.Save(commands)
	}, func(app core.App) error {
		commands, err := app.FindCollectionByNameOrId("point_commands")
		if err != nil {
			return nil
		}
		commands.Fields.RemoveByName("goalId")
		return app.Save(commands)
	})
}
