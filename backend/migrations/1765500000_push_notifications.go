package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

// Push notifications carry a parent's action to the child's phone. Two things
// make delivery reliable instead of fire-and-forget:
//
//   - `push_events` is a durable, per-device outbox. A parent action gets a
//     row here. The child's phone collects still-unacked rows through
//     `GET /api/axo/changes` on every sync, then acks them, so an event that
//     missed its push (phone offline, credentials unset) still arrives the
//     next time the app talks to the server. This is the same pattern as
//     `strike_commands`, and the phone dedupes by event id either way.
//   - `push_subscriptions` holds the device's FCM token. It is registered by
//     the kid app (`POST /api/axo/push/register`), never by a parent. When it
//     exists, a push is fired alongside the event row; when FCM is not
//     configured server-side, or the token is dead, only the outbox row
//     remains and the pull still delivers.
//
// The `data` field is the structured payload the phone needs to compose its
// own localized copy (task title, points, day, the parent who gave a strike);
// `title` is a human-readable fragment for the dashboard only.
func init() {
	m.Register(func(app core.App) error {
		devices, err := app.FindCollectionByNameOrId("devices")
		if err != nil {
			return err
		}

		subscriptions := baseCollection("push_subscriptions",
			relation("device", devices.Id, true, true),
			textField("token", true, 512),
			&core.SelectField{Name: "platform", MaxSelect: 1, Values: []string{"android", "ios", "other"}},
		)
		subscriptions.ListRule = deviceFamilyRule()
		subscriptions.ViewRule = deviceFamilyRule()
		// The phone writes its own token through the device-token endpoint; a
		// parent never does. Create/update/delete stay locked so only the
		// server code (which saves directly, bypassing the rules) touches them.
		subscriptions.CreateRule = nil
		subscriptions.UpdateRule = nil
		subscriptions.DeleteRule = nil
		subscriptions.Indexes = []string{
			"CREATE UNIQUE INDEX idx_push_subscriptions_device ON push_subscriptions (device)",
		}
		if err := app.Save(subscriptions); err != nil {
			return err
		}

		events := baseCollection("push_events",
			relation("device", devices.Id, true, true),
			&core.SelectField{Name: "kind", MaxSelect: 1, Required: true,
				Values: []string{"task_added", "task_updated", "task_archived",
					"task_verified", "task_submitted", "strike_added", "strike_cleared"}},
			// Top-level task id so a pending "same task, same kind" event can be
			// found for coalescing; the rest of the payload lives in `data`.
			textField("taskId", false, 120),
			textField("title", false, 200),
			&core.JSONField{Name: "data", MaxSize: 10000},
			dateField("ackedAt", false),
		)
		events.ListRule = deviceFamilyRule()
		events.ViewRule = deviceFamilyRule()
		events.CreateRule = nil
		events.UpdateRule = nil
		events.DeleteRule = nil
		events.Indexes = []string{
			"CREATE INDEX idx_push_events_device ON push_events (device)",
			"CREATE INDEX idx_push_events_device_acked ON push_events (device, ackedAt)",
		}
		return app.Save(events)
	}, func(app core.App) error {
		for _, name := range []string{"push_events", "push_subscriptions"} {
			collection, err := app.FindCollectionByNameOrId(name)
			if err != nil {
				continue
			}
			if err := app.Delete(collection); err != nil {
				return err
			}
		}
		return nil
	})
}
