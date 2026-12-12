// Package migrations creates the Axo backend schema.
package migrations

import (
	"github.com/pocketbase/pocketbase/core"
	m "github.com/pocketbase/pocketbase/migrations"
)

// Rule helpers: PB uses nil to lock a rule and an empty string to allow all.
func rule(expr string) *string { return &expr }

func ownerRule() *string { return rule("user = @request.auth.id") }
func deviceOwnerRule() *string {
	return rule(`device.user = @request.auth.id`)
}

func intField(name string, required bool) core.Field {
	return &core.NumberField{Name: name, Required: required, OnlyInt: true}
}

func textField(name string, required bool, max int) core.Field {
	return &core.TextField{Name: name, Required: required, Max: max}
}

func dateField(name string, required bool) core.Field {
	return &core.DateField{Name: name, Required: required}
}

func relation(name, collectionID string, required bool, cascade bool) core.Field {
	return &core.RelationField{
		Name:          name,
		CollectionId:  collectionID,
		Required:      required,
		MaxSelect:     1,
		CascadeDelete: cascade,
	}
}

func baseCollection(name string, fields ...core.Field) *core.Collection {
	collection := core.NewBaseCollection(name)
	for _, field := range fields {
		collection.Fields.Add(field)
	}
	// PocketBase v0.40 no longer adds timestamp fields implicitly.
	collection.Fields.Add(&core.AutodateField{Name: "created", System: true, OnCreate: true})
	collection.Fields.Add(&core.AutodateField{Name: "updated", System: true, OnCreate: true, OnUpdate: true})
	return collection
}

func init() {
	m.Register(func(app core.App) error {
		users, err := app.FindCollectionByNameOrId("users")
		if err != nil {
			return err
		}
		users.ListRule = rule("id = @request.auth.id")
		users.ViewRule = rule("id = @request.auth.id")
		// Signups are created by hand from the PocketBase dashboard.
		users.CreateRule = nil
		users.UpdateRule = rule("id = @request.auth.id")
		users.DeleteRule = nil
		users.Fields.Add(&core.TextField{Name: "name", Max: 120})
		if err := app.Save(users); err != nil {
			return err
		}

		devices := baseCollection("devices",
			relation("user", users.Id, true, true),
			textField("name", true, 120),
			&core.SelectField{Name: "platform", MaxSelect: 1, Values: []string{"android", "ios", "web", "other"}},
			textField("appVersion", false, 40),
			dateField("linkedAt", false),
			dateField("lastUploadAt", false),
			dateField("lastExportAt", false),
			&core.TextField{Name: "tokenHash", Hidden: true, Max: 120},
		)
		devices.ListRule = ownerRule()
		devices.ViewRule = ownerRule()
		devices.CreateRule = nil
		devices.UpdateRule = ownerRule()
		devices.DeleteRule = ownerRule()
		devices.Indexes = []string{
			"CREATE UNIQUE INDEX idx_devices_tokenHash ON devices (tokenHash)",
			"CREATE INDEX idx_devices_user ON devices (user)",
		}
		if err := app.Save(devices); err != nil {
			return err
		}

		linkCodes := baseCollection("link_codes",
			relation("user", users.Id, true, true),
			relation("device", devices.Id, false, false),
			textField("code", true, 32),
			&core.SelectField{Name: "status", MaxSelect: 1, Required: true, Values: []string{"pending", "claimed", "expired"}},
			dateField("expiresAt", true),
		)
		linkCodes.ListRule = ownerRule()
		linkCodes.ViewRule = ownerRule()
		linkCodes.CreateRule = nil
		linkCodes.UpdateRule = nil
		linkCodes.DeleteRule = ownerRule()
		linkCodes.Indexes = []string{
			"CREATE UNIQUE INDEX idx_link_codes_code ON link_codes (code)",
			"CREATE INDEX idx_link_codes_user ON link_codes (user)",
		}
		if err := app.Save(linkCodes); err != nil {
			return err
		}

		state := baseCollection("device_state",
			relation("device", devices.Id, true, true),
			intField("points", false),
			&core.BoolField{Name: "onboardingComplete"},
			intField("strikes", false),
			textField("strikeDay", false, 10),
			intField("penaltyPoints", false),
			&core.BoolField{Name: "gameLimitEnabled"},
			intField("rewardedPlays", false),
			intField("playLimitMinutes", false),
			&core.BoolField{Name: "completionBonusEnabled"},
			intField("completionBonusPoints", false),
			&core.BoolField{Name: "streakBonusEnabled"},
			intField("streakBonusMaxPoints", false),
			&core.BoolField{Name: "dayHighlightEnabled"},
			&core.BoolField{Name: "eveningReminderEnabled"},
			intField("eveningReminderHour", false),
			intField("eveningReminderMinute", false),
			&core.BoolField{Name: "moodNudgesEnabled"},
			&core.BoolField{Name: "missesYouEnabled"},
			&core.TextField{Name: "language", Max: 8},
			intField("axoBond", false),
			intField("axoEnergy", false),
			textField("axoDay", false, 10),
			textField("axoLastActiveDay", false, 10),
			&core.JSONField{Name: "axoTally", MaxSize: 2048},
			textField("activatedOn", false, 10),
			&core.BoolField{Name: "timerEnabled"},
			&core.BoolField{Name: "timerMusicMuted"},
			intField("gamesPlayed", false),
			intField("pointsEarned", false),
			intField("timerMinutes", false),
		)
		state.ListRule = deviceOwnerRule()
		state.ViewRule = deviceOwnerRule()
		state.CreateRule = nil
		state.UpdateRule = nil
		state.DeleteRule = nil
		state.Indexes = []string{
			"CREATE UNIQUE INDEX idx_device_state_device ON device_state (device)",
		}
		if err := app.Save(state); err != nil {
			return err
		}

		tasks := baseCollection("tasks",
			relation("device", devices.Id, true, true),
			textField("taskId", true, 120),
			textField("title", false, 200),
			intField("points", false),
			textField("icon", false, 60),
			&core.BoolField{Name: "optional"},
			&core.BoolField{Name: "todayOnly"},
			&core.JSONField{Name: "weekdays", MaxSize: 1024},
			textField("day", false, 10),
			&core.BoolField{Name: "archived"},
			&core.SelectField{Name: "source", MaxSelect: 1, Values: []string{"kid", "parent"}},
		)
		tasks.ListRule = deviceOwnerRule()
		tasks.ViewRule = deviceOwnerRule()
		tasks.CreateRule = deviceOwnerRule()
		tasks.UpdateRule = deviceOwnerRule()
		tasks.DeleteRule = deviceOwnerRule()
		tasks.Indexes = []string{
			"CREATE UNIQUE INDEX idx_tasks_device_taskId ON tasks (device, taskId)",
			"CREATE INDEX idx_tasks_device ON tasks (device)",
		}
		if err := app.Save(tasks); err != nil {
			return err
		}

		statuses := baseCollection("task_statuses",
			relation("device", devices.Id, true, true),
			textField("day", true, 10),
			textField("taskId", true, 120),
			&core.SelectField{Name: "status", MaxSelect: 1, Required: true, Values: []string{"pending", "submitted", "verified"}},
			textField("title", false, 200),
			intField("points", false),
			textField("icon", false, 60),
			&core.BoolField{Name: "optional"},
			&core.SelectField{Name: "updatedBy", MaxSelect: 1, Values: []string{"kid", "parent"}},
		)
		statuses.ListRule = deviceOwnerRule()
		statuses.ViewRule = deviceOwnerRule()
		statuses.CreateRule = deviceOwnerRule()
		statuses.UpdateRule = deviceOwnerRule()
		statuses.DeleteRule = deviceOwnerRule()
		statuses.Indexes = []string{
			"CREATE UNIQUE INDEX idx_task_statuses_uniq ON task_statuses (device, day, taskId)",
			"CREATE INDEX idx_task_statuses_device_day ON task_statuses (device, day)",
		}
		if err := app.Save(statuses); err != nil {
			return err
		}

		days := baseCollection("days",
			relation("device", devices.Id, true, true),
			textField("day", true, 10),
			intField("completed", false),
			intField("total", false),
			&core.BoolField{Name: "bonus"},
			&core.BoolField{Name: "locked"},
			textField("highlight", false, 1000),
		)
		days.ListRule = deviceOwnerRule()
		days.ViewRule = deviceOwnerRule()
		days.CreateRule = nil
		days.UpdateRule = deviceOwnerRule()
		days.DeleteRule = nil
		days.Indexes = []string{
			"CREATE UNIQUE INDEX idx_days_device_day ON days (device, day)",
			"CREATE INDEX idx_days_device ON days (device)",
		}
		if err := app.Save(days); err != nil {
			return err
		}

		goals := baseCollection("goals",
			relation("device", devices.Id, true, true),
			textField("goalId", true, 120),
			textField("title", false, 200),
			intField("cost", false),
			textField("icon", false, 60),
			textField("completedOn", false, 10),
			&core.BoolField{Name: "archived"},
		)
		goals.ListRule = deviceOwnerRule()
		goals.ViewRule = deviceOwnerRule()
		goals.CreateRule = deviceOwnerRule()
		goals.UpdateRule = deviceOwnerRule()
		goals.DeleteRule = deviceOwnerRule()
		goals.Indexes = []string{
			"CREATE UNIQUE INDEX idx_goals_device_goalId ON goals (device, goalId)",
		}
		if err := app.Save(goals); err != nil {
			return err
		}

		plays := baseCollection("game_plays",
			relation("device", devices.Id, true, true),
			textField("gameId", true, 60),
			dateField("at", true),
		)
		plays.ListRule = deviceOwnerRule()
		plays.ViewRule = deviceOwnerRule()
		plays.CreateRule = nil
		plays.UpdateRule = nil
		plays.DeleteRule = nil
		plays.Indexes = []string{
			"CREATE UNIQUE INDEX idx_game_plays_uniq ON game_plays (device, gameId, at)",
			"CREATE INDEX idx_game_plays_device_at ON game_plays (device, at)",
		}
		if err := app.Save(plays); err != nil {
			return err
		}

		timers := baseCollection("timer_sessions",
			relation("device", devices.Id, true, true),
			textField("sessionId", true, 120),
			textField("reason", false, 500),
			intField("targetMillis", false),
			intField("elapsedMillis", false),
			textField("startedAt", false, 40),
			textField("endedAt", false, 40),
			textField("runningSince", false, 40),
			&core.SelectField{Name: "status", MaxSelect: 1, Values: []string{"running", "paused", "completed", "abandoned"}},
		)
		timers.ListRule = deviceOwnerRule()
		timers.ViewRule = deviceOwnerRule()
		timers.CreateRule = nil
		timers.UpdateRule = nil
		timers.DeleteRule = nil
		timers.Indexes = []string{
			"CREATE UNIQUE INDEX idx_timer_sessions_device_session ON timer_sessions (device, sessionId)",
		}
		if err := app.Save(timers); err != nil {
			return err
		}

		badges := baseCollection("badges",
			relation("device", devices.Id, true, true),
			textField("badgeId", true, 120),
			textField("earnedOn", false, 10),
		)
		badges.ListRule = deviceOwnerRule()
		badges.ViewRule = deviceOwnerRule()
		badges.CreateRule = nil
		badges.UpdateRule = nil
		badges.DeleteRule = nil
		badges.Indexes = []string{
			"CREATE UNIQUE INDEX idx_badges_device_badge ON badges (device, badgeId)",
		}
		if err := app.Save(badges); err != nil {
			return err
		}

		uploads := baseCollection("uploads",
			relation("device", devices.Id, true, true),
			dateField("exportedAt", false),
			intField("format", false),
			textField("appVersion", false, 40),
			&core.FileField{Name: "raw", MaxSelect: 1, MaxSize: 25 << 20, MimeTypes: []string{"application/json", "text/plain"}},
			intField("daysCount", false),
			intField("tasksCount", false),
			intField("playsCount", false),
		)
		uploads.ListRule = deviceOwnerRule()
		uploads.ViewRule = deviceOwnerRule()
		uploads.CreateRule = nil
		uploads.UpdateRule = nil
		uploads.DeleteRule = deviceOwnerRule()
		uploads.Indexes = []string{
			"CREATE INDEX idx_uploads_device ON uploads (device)",
		}
		return app.Save(uploads)
	}, func(app core.App) error {
		for _, name := range []string{"uploads", "badges", "timer_sessions", "game_plays", "goals", "days", "task_statuses", "tasks", "device_state", "link_codes", "devices"} {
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
