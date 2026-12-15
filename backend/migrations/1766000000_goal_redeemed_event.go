package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

// Parent-marked goal redemptions get their own push event kind so the child
// app can show a "goal redeemed" notification instead of a generic goal edit.
func init() {
	m.Register(func(app core.App) error {
		events, err := app.FindCollectionByNameOrId("push_events")
		if err != nil {
			return err
		}
		kindField, ok := events.Fields.GetByName("kind").(*core.SelectField)
		if !ok {
			return nil
		}
		has := false
		for _, value := range kindField.Values {
			if value == "goal_redeemed" {
				has = true
				break
			}
		}
		if !has {
			kindField.Values = append(kindField.Values, "goal_redeemed")
		}
		return app.Save(events)
	}, func(app core.App) error {
		events, err := app.FindCollectionByNameOrId("push_events")
		if err != nil {
			return nil
		}
		kindField, ok := events.Fields.GetByName("kind").(*core.SelectField)
		if !ok {
			return nil
		}
		kept := kindField.Values[:0]
		for _, value := range kindField.Values {
			if value != "goal_redeemed" {
				kept = append(kept, value)
			}
		}
		kindField.Values = kept
		return app.Save(events)
	})
}
