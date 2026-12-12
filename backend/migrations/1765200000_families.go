// Package migrations creates the Axo backend schema.
package migrations

import (
	"fmt"
	"strings"

	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

// Family scoping: every parent account belongs to one family, and every child
// device belongs to exactly one family. Parents see only their own family's
// devices, because every rule below filters through @request.auth.family.
func familyRule() *string { return rule("id = @request.auth.family") }

func deviceFamilyRule() *string { return rule("device.family = @request.auth.family") }

// familyCollections are the device-scoped collections a parent may read.
var familyCollections = []string{
	"task_statuses",
	"tasks",
	"days",
	"goals",
	"game_plays",
	"timer_sessions",
	"badges",
	"uploads",
	"device_state",
}

func init() {
	m.Register(func(app core.App) error {
		users, err := app.FindCollectionByNameOrId("users")
		if err != nil {
			return err
		}
		devices, err := app.FindCollectionByNameOrId("devices")
		if err != nil {
			return err
		}
		linkCodes, err := app.FindCollectionByNameOrId("link_codes")
		if err != nil {
			return err
		}

		families := baseCollection("families",
			textField("name", true, 120),
		)
		families.ListRule = familyRule()
		families.ViewRule = familyRule()
		// Families are created by hand (dashboard or `family:create`), never by
		// a parent signing up, and a parent may only rename their own.
		families.CreateRule = nil
		families.UpdateRule = familyRule()
		families.DeleteRule = nil
		if err := app.Save(families); err != nil {
			return err
		}

		// A parent's own record is read-only: the update rule stays locked so
		// nobody can move themselves into another family by editing `family`.
		users.UpdateRule = nil
		users.Fields.Add(&core.RelationField{
			Name:         "family",
			CollectionId: families.Id,
			MaxSelect:    1,
		})
		if err := app.Save(users); err != nil {
			return err
		}

		devices.Fields.Add(&core.RelationField{
			Name:          "family",
			CollectionId:  families.Id,
			MaxSelect:     1,
			CascadeDelete: true,
		})
		devices.Indexes = append(devices.Indexes, "CREATE INDEX idx_devices_family ON devices (family)")
		devices.ListRule = rule("family = @request.auth.family")
		devices.ViewRule = rule("family = @request.auth.family")
		devices.UpdateRule = rule("family = @request.auth.family")
		devices.DeleteRule = rule("family = @request.auth.family")
		if err := app.Save(devices); err != nil {
			return err
		}

		linkCodes.Fields.Add(&core.RelationField{
			Name:         "family",
			CollectionId: families.Id,
			MaxSelect:    1,
		})
		linkCodes.Indexes = append(linkCodes.Indexes, "CREATE INDEX idx_link_codes_family ON link_codes (family)")
		linkCodes.ListRule = rule("family = @request.auth.family")
		linkCodes.ViewRule = rule("family = @request.auth.family")
		linkCodes.DeleteRule = rule("family = @request.auth.family")
		if err := app.Save(linkCodes); err != nil {
			return err
		}

		for _, name := range familyCollections {
			collection, err := app.FindCollectionByNameOrId(name)
			if err != nil {
				return err
			}
			collection.ListRule = deviceFamilyRule()
			collection.ViewRule = deviceFamilyRule()
			// Uploads, state, plays, timers and badges are written by the kid
			// app's device token or by the importer, never by a parent client.
			switch name {
			case "device_state", "game_plays", "timer_sessions", "badges", "uploads":
				collection.CreateRule = nil
				collection.UpdateRule = nil
			case "days":
				collection.CreateRule = nil
				collection.UpdateRule = deviceFamilyRule()
			default:
				collection.CreateRule = deviceFamilyRule()
				collection.UpdateRule = deviceFamilyRule()
			}
			collection.DeleteRule = deviceFamilyRule()
			if err := app.Save(collection); err != nil {
				return err
			}
		}

		return backfillFamilies(app, families)
	}, func(app core.App) error {
		devices, err := app.FindCollectionByNameOrId("devices")
		if err == nil {
			devices.ListRule = ownerRule()
			devices.ViewRule = ownerRule()
			devices.UpdateRule = ownerRule()
			devices.DeleteRule = ownerRule()
			devices.Indexes = removeIndexesWith(devices.Indexes, "idx_devices_family")
			devices.Fields.RemoveByName("family")
			if err := app.Save(devices); err != nil {
				return err
			}
		}

		linkCodes, err := app.FindCollectionByNameOrId("link_codes")
		if err == nil {
			linkCodes.ListRule = ownerRule()
			linkCodes.ViewRule = ownerRule()
			linkCodes.DeleteRule = ownerRule()
			linkCodes.Indexes = removeIndexesWith(linkCodes.Indexes, "idx_link_codes_family")
			linkCodes.Fields.RemoveByName("family")
			if err := app.Save(linkCodes); err != nil {
				return err
			}
		}

		users, err := app.FindCollectionByNameOrId("users")
		if err == nil {
			users.UpdateRule = rule("id = @request.auth.id")
			users.Fields.RemoveByName("family")
			if err := app.Save(users); err != nil {
				return err
			}
		}

		for _, name := range familyCollections {
			collection, err := app.FindCollectionByNameOrId(name)
			if err != nil {
				continue
			}
			collection.ListRule = deviceOwnerRule()
			collection.ViewRule = deviceOwnerRule()
			collection.DeleteRule = deviceOwnerRule()
			switch name {
			case "tasks", "task_statuses", "goals":
				collection.CreateRule = deviceOwnerRule()
				collection.UpdateRule = deviceOwnerRule()
			case "days":
				collection.CreateRule = nil
				collection.UpdateRule = deviceOwnerRule()
			default:
				collection.CreateRule = nil
				collection.UpdateRule = nil
			}
			if err := app.Save(collection); err != nil {
				return err
			}
		}

		families, err := app.FindCollectionByNameOrId("families")
		if err != nil {
			return nil
		}
		return app.Delete(families)
	})
}

// backfillFamilies gives every existing parent account its own family and
// attaches the devices and codes it already owned, so an upgrade never mixes
// two previously separate accounts.
func backfillFamilies(app core.App, families *core.Collection) error {
	users, err := app.FindAllRecords("users")
	if err != nil {
		return err
	}
	for _, user := range users {
		if user.GetString("family") != "" {
			continue
		}
		family := core.NewRecord(families)
		family.Set("name", familyName(user))
		if err := app.Save(family); err != nil {
			return err
		}
		user.Set("family", family.Id)
		if err := app.Save(user); err != nil {
			return err
		}
	}

	for _, name := range []string{"devices", "link_codes"} {
		records, err := app.FindAllRecords(name)
		if err != nil {
			return err
		}
		for _, record := range records {
			if record.GetString("family") != "" {
				continue
			}
			ownerID := record.GetString("user")
			if ownerID == "" {
				continue
			}
			owner, err := app.FindRecordById("users", ownerID)
			if err != nil {
				continue
			}
			record.Set("family", owner.GetString("family"))
			if err := app.Save(record); err != nil {
				return err
			}
		}
	}
	return nil
}

func familyName(user *core.Record) string {
	if name := strings.TrimSpace(user.GetString("name")); name != "" {
		return name
	}
	email := user.GetString("email")
	if at := strings.Index(email, "@"); at > 0 {
		email = email[:at]
	}
	if email == "" {
		return "Family"
	}
	return fmt.Sprintf("%s family", email)
}

func removeIndexesWith(indexes []string, needle string) []string {
	kept := make([]string, 0, len(indexes))
	for _, index := range indexes {
		if strings.Contains(index, needle) {
			continue
		}
		kept = append(kept, index)
	}
	return kept
}
