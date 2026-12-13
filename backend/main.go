// Command axo-backend is a PocketBase server for the Axo parent companion app:
// parent accounts, child device linking and structured storage of the kid app's
// backups.
package main

import (
	"fmt"
	"log"
	"os"
	"strings"

	"github.com/pocketbase/dbx"
	"github.com/pocketbase/pocketbase"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/plugins/migratecmd"
	"github.com/spf13/cobra"

	"github.com/ariedov/axo/backend/internal/server"
	_ "github.com/ariedov/axo/backend/migrations"
)

func main() {
	app := pocketbase.NewWithConfig(pocketbase.Config{
		DefaultDataDir: "./pb_data",
	})

	// AXO_PUBLIC_URL carries the same value in container setups; the flag wins.
	publicURL := ""
	app.RootCmd.PersistentFlags().StringVar(
		&publicURL,
		"axoPublicURL",
		os.Getenv("AXO_PUBLIC_URL"),
		"public base URL used in QR link pages (defaults to $AXO_PUBLIC_URL, then the request host)",
	)

	// Firebase service account JSON for FCM push notifications. Push stays off
	// when unset: events are still recorded and reach the child through pulls.
	fcmCredentials := ""
	app.RootCmd.PersistentFlags().StringVar(
		&fcmCredentials,
		"axoFcmCredentials",
		os.Getenv("AXO_FCM_CREDENTIALS"),
		"service account JSON file for Firebase Cloud Messaging (defaults to $AXO_FCM_CREDENTIALS; pushes skipped when unset)",
	)

	// The parent app is built as a Flutter web bundle and served from this same
	// origin; AXO_PUBLIC_DIR is the same setting in container/ENV form.
	publicDir := ""
	app.RootCmd.PersistentFlags().StringVar(
		&publicDir,
		"axoPublicDir",
		os.Getenv("AXO_PUBLIC_DIR"),
		"directory with the parent app's web build to serve at / (defaults to $AXO_PUBLIC_DIR, none when unset)",
	)

	migratecmd.MustRegister(app, app.RootCmd, migratecmd.Config{Automigrate: false})

	// Accounts and families are created by hand, never through a public signup.
	// One family can hold several parents and several child devices; everything
	// a parent reads is scoped to their own family by the collection rules.
	createFamily := &cobra.Command{
		Use:   "family:create <name>",
		Short: "Create a family that parents and child devices can join",
		Args:  cobra.ExactArgs(1),
		Run: func(cmd *cobra.Command, args []string) {
			if err := app.Bootstrap(); err != nil {
				log.Fatal(err)
			}
			family, err := newFamily(app, args[0])
			if err != nil {
				log.Fatal(err)
			}
			fmt.Printf("Created family %s (%s)\n", family.GetString("name"), family.Id)
		},
	}
	app.RootCmd.AddCommand(createFamily)

	createParent := &cobra.Command{
		Use:   "parent:create <email> <password>",
		Short: "Create a parent account for the companion app",
		Args:  cobra.ExactArgs(2),
		Long: `Creates a parent account. Without --family the parent gets a new family of
their own; pass the id printed by family:create to add a second parent to an
existing family.`,
		Run: func(cmd *cobra.Command, args []string) {
			if err := app.Bootstrap(); err != nil {
				log.Fatal(err)
			}
			collection, err := app.FindCollectionByNameOrId("users")
			if err != nil {
				log.Fatal(err)
			}
			name, _ := cmd.Flags().GetString("name")
			familyID, _ := cmd.Flags().GetString("family")

			record := core.NewRecord(collection)
			record.Set("email", args[0])
			record.Set("password", args[1])
			record.Set("passwordConfirm", args[1])
			if name != "" {
				record.Set("name", name)
			}

			if familyID == "" {
				label := name
				if label == "" {
					label = strings.Split(args[0], "@")[0] + " family"
				}
				family, err := newFamily(app, label)
				if err != nil {
					log.Fatal(err)
				}
				familyID = family.Id
			} else if _, err := app.FindRecordById("families", familyID); err != nil {
				log.Fatalf("no family %q: %v", familyID, err)
			}
			record.Set("family", familyID)

			if err := app.Save(record); err != nil {
				log.Fatal(err)
			}
			fmt.Printf("Created parent %s (%s) in family %s\n", args[0], record.Id, familyID)
		},
	}
	createParent.Flags().String("name", "", "display name for the parent")
	createParent.Flags().String("family", "", "existing family id to join (default: a new family)")
	app.RootCmd.AddCommand(createParent)

	addParent := &cobra.Command{
		Use:   "family:add <parent-email> <family-id>",
		Short: "Move an existing parent account into a family",
		Args:  cobra.ExactArgs(2),
		Run: func(cmd *cobra.Command, args []string) {
			if err := app.Bootstrap(); err != nil {
				log.Fatal(err)
			}
			family, err := app.FindRecordById("families", args[1])
			if err != nil {
				log.Fatalf("no family %q: %v", args[1], err)
			}
			parent, err := app.FindAuthRecordByEmail("users", args[0])
			if err != nil {
				log.Fatalf("no parent %q: %v", args[0], err)
			}
			parent.Set("family", family.Id)
			if err := app.Save(parent); err != nil {
				log.Fatal(err)
			}
			fmt.Printf("Added %s to family %s (%s)\n", args[0], family.GetString("name"), family.Id)
		},
	}
	app.RootCmd.AddCommand(addParent)

	showFamily := &cobra.Command{
		Use:   "family:show <family-id>",
		Short: "List the parents and child devices of a family",
		Args:  cobra.ExactArgs(1),
		Run: func(cmd *cobra.Command, args []string) {
			if err := app.Bootstrap(); err != nil {
				log.Fatal(err)
			}
			family, err := app.FindRecordById("families", args[0])
			if err != nil {
				log.Fatalf("no family %q: %v", args[0], err)
			}
			fmt.Printf("%s (%s)\n", family.GetString("name"), family.Id)
			parents, _ := app.FindRecordsByFilter("users", "family = {:family}", "email", 0, 0,
				dbx.Params{"family": family.Id})
			for _, parent := range parents {
				fmt.Printf("  parent  %s\n", parent.GetString("email"))
			}
			children, _ := app.FindRecordsByFilter("devices", "family = {:family}", "name", 0, 0,
				dbx.Params{"family": family.Id})
			for _, child := range children {
				fmt.Printf("  child   %s (%s)\n", child.GetString("name"), child.Id)
			}
		},
	}
	app.RootCmd.AddCommand(showFamily)

	// A parent's own backup file, replayed into a child's history. Unlike the
	// phone's uploads this replaces what is stored for the days in the file,
	// so a phone reset does not cost the family its record. Nothing the file
	// does not mention is deleted.
	importBackup := &cobra.Command{
		Use:   "import <device-id> <axo-YYYY-MM-DD.json>",
		Short: "Restore a kid app backup into one child's history",
		Long: `Restore a backup file into a child's history.

The file wins over what the server already stored for those days, including a
parent's later verification: the import is an explicit "this file is the
record". Task definitions, settings, points and strikes are left as they are,
and nothing the file does not mention is deleted.`,
		Args: cobra.ExactArgs(2),
		Run: func(cmd *cobra.Command, args []string) {
			if err := app.Bootstrap(); err != nil {
				log.Fatal(err)
			}
			file, err := os.Open(args[1])
			if err != nil {
				log.Fatal(err)
			}
			defer file.Close()
			stats, err := server.ImportBackup(app, file, args[0])
			if err != nil {
				log.Fatal(err)
			}
			fmt.Printf("imported %s into %s: %d days, %d statuses, %d goals, %d plays, %d timers, %d badges\n",
				args[1], args[0], stats.Days, stats.Statuses, stats.Goals, stats.Plays, stats.Timers, stats.Badges)
		},
	}
	app.RootCmd.AddCommand(importBackup)

	app.OnServe().BindFunc(func(e *core.ServeEvent) error {
		server.Register(app, e.Router, publicURL, fcmCredentials)
		// Registered after the API routes, so the SPA wildcard only catches
		// what the API did not claim.
		server.ServeWeb(e.Router, publicDir)
		return e.Next()
	})

	if err := app.Start(); err != nil {
		log.Fatal(err)
	}
}

// newFamily creates a family record; parents and devices then point at its id.
func newFamily(app core.App, name string) (*core.Record, error) {
	collection, err := app.FindCollectionByNameOrId("families")
	if err != nil {
		return nil, err
	}
	family := core.NewRecord(collection)
	family.Set("name", strings.TrimSpace(name))
	if err := app.Save(family); err != nil {
		return nil, err
	}
	return family, nil
}
