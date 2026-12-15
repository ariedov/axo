package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

// Parents can award or retract points and create/edit goals from the parent
// app. Points travel as commands (point_commands), the same way strikes do:
// the child's phone is the only writer of device_state, so the parent queues a
// delta plus a reason, the phone applies it through adjustPoints, remembers the
// id and acks it.
//
// Goals are ordinary rows the parent writes; the phone merges them through
// /changes and uploads the local result. `source` lets the importer protect a
// parent's newer edit (or archive) from a stale upload, just like tasks.
//
// Push events gain the kinds for both so the child's phone is notified.
func init() {
	m.Register(func(app core.App) error {
		devices, err := app.FindCollectionByNameOrId("devices")
		if err != nil {
			return err
		}

		points := baseCollection("point_commands",
			relation("device", devices.Id, true, true),
			intField("delta", true),
			textField("title", true, 200),
			textField("by", false, 120),
			dateField("appliedAt", false),
		)
		points.ListRule = deviceFamilyRule()
		points.ViewRule = deviceFamilyRule()
		// A parent of the family queues a point change; only the kid app's ack
		// endpoint marks it applied, so update and delete stay locked.
		points.CreateRule = deviceFamilyRule()
		points.UpdateRule = nil
		points.DeleteRule = nil
		points.Indexes = []string{
			"CREATE INDEX idx_point_commands_device ON point_commands (device)",
		}
		if err := app.Save(points); err != nil {
			return err
		}

		goals, err := app.FindCollectionByNameOrId("goals")
		if err != nil {
			return err
		}
		goalSource := &core.SelectField{
			Name:      "source",
			MaxSelect: 1,
			Values:    []string{"kid", "parent"},
		}
		goals.Fields.Add(goalSource)
		if err := app.Save(goals); err != nil {
			return err
		}

		events, err := app.FindCollectionByNameOrId("push_events")
		if err != nil {
			return err
		}
		kindField, ok := events.Fields.GetByName("kind").(*core.SelectField)
		if !ok {
			return nil
		}
		kindField.Values = append(kindField.Values,
			"points_added", "points_removed",
			"goal_added", "goal_updated", "goal_archived",
		)
		return app.Save(events)
	}, func(app core.App) error {
		if collection, err := app.FindCollectionByNameOrId("point_commands"); err == nil {
			if err := app.Delete(collection); err != nil {
				return err
			}
		}
		if goals, err := app.FindCollectionByNameOrId("goals"); err == nil {
			goals.Fields.RemoveByName("source")
			if err := app.Save(goals); err != nil {
				return err
			}
		}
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
			switch value {
			case "points_added", "points_removed",
				"goal_added", "goal_updated", "goal_archived":
				continue
			}
			kept = append(kept, value)
		}
		kindField.Values = kept
		return app.Save(events)
	})
}
