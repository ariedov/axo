package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

// The kid app can lock every previous day automatically at midnight. The
// setting rides along in the export like the other parent preferences, so
// device_state keeps a copy.
func init() {
	m.Register(func(app core.App) error {
		state, err := app.FindCollectionByNameOrId("device_state")
		if err != nil {
			return err
		}
		if state.Fields.GetByName("autoLockPreviousDaysEnabled") == nil {
			state.Fields.Add(&core.BoolField{Name: "autoLockPreviousDaysEnabled"})
		}
		return app.Save(state)
	}, func(app core.App) error {
		state, err := app.FindCollectionByNameOrId("device_state")
		if err != nil {
			return nil
		}
		state.Fields.RemoveByName("autoLockPreviousDaysEnabled")
		return app.Save(state)
	})
}
