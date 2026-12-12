package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

// A parent can unlink a child. Unlinking takes the phone's token away, so its
// next upload is refused, but it keeps the device, its history and its settings
// in the family: nothing the child recorded is deleted, and a new link code can
// attach the same phone to the same record again.
//
// `unlinkedAt` is what tells the two states apart; `linkedAt` alone cannot,
// because an older device may never have written it.
func init() {
	m.Register(func(app core.App) error {
		devices, err := app.FindCollectionByNameOrId("devices")
		if err != nil {
			return err
		}
		devices.Fields.Add(dateField("unlinkedAt", false))
		return app.Save(devices)
	}, func(app core.App) error {
		devices, err := app.FindCollectionByNameOrId("devices")
		if err != nil {
			return nil
		}
		devices.Fields.RemoveByName("unlinkedAt")
		return app.Save(devices)
	})
}
