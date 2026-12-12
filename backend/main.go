// Command axo-backend is a PocketBase server for the Axo parent companion app:
// parent accounts, child device linking and structured storage of the kid app's
// backups.
package main

import (
	"fmt"
	"log"
	"os"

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

	migratecmd.MustRegister(app, app.RootCmd, migratecmd.Config{Automigrate: false})

	// Parent accounts are created by hand, never through a public signup form.
	createParent := &cobra.Command{
		Use:   "parent:create <email> <password>",
		Short: "Create a parent account for the companion app",
		Args:  cobra.ExactArgs(2),
		Run: func(cmd *cobra.Command, args []string) {
			if err := app.Bootstrap(); err != nil {
				log.Fatal(err)
			}
			collection, err := app.FindCollectionByNameOrId("users")
			if err != nil {
				log.Fatal(err)
			}
			record := core.NewRecord(collection)
			record.Set("email", args[0])
			record.Set("password", args[1])
			record.Set("passwordConfirm", args[1])
			if name, _ := cmd.Flags().GetString("name"); name != "" {
				record.Set("name", name)
			}
			if err := app.Save(record); err != nil {
				log.Fatal(err)
			}
			fmt.Printf("Created parent %s (%s)\n", args[0], record.Id)
		},
	}
	createParent.Flags().String("name", "", "display name for the parent")
	app.RootCmd.AddCommand(createParent)

	app.OnServe().BindFunc(func(e *core.ServeEvent) error {
		server.Register(app, e.Router, publicURL)
		return e.Next()
	})

	if err := app.Start(); err != nil {
		log.Fatal(err)
	}
}
