package server

import (
	"fmt"
	"io"
	"net/http"
	"reflect"
	"strings"
	"time"

	"github.com/pocketbase/dbx"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tools/filesystem"
	"github.com/pocketbase/pocketbase/tools/types"

	"github.com/ariedov/axo/backend/internal/axo"
)

type importStats struct {
	Days     int `json:"days"`
	Tasks    int `json:"tasks"`
	Statuses int `json:"statuses"`
	Goals    int `json:"goals"`
	Plays    int `json:"plays"`
	Timers   int `json:"timers"`
	Badges   int `json:"badges"`
}

type uploadResponse struct {
	UploadID   string `json:"uploadId"`
	DeviceID   string `json:"deviceId"`
	ImportedAt string `json:"importedAt"`
	ExportedAt string `json:"exportedAt"`
	Day        string `json:"day"`
	importStats
}

func (s *Server) handleUpload(e *core.RequestEvent) error {
	device, err := s.deviceFromRequest(e)
	if err != nil {
		return err
	}

	limited := http.MaxBytesReader(e.Response, e.Request.Body, MaxUploadBytes)
	raw, err := io.ReadAll(limited)
	if err != nil {
		return e.BadRequestError("export is too large (25 MB max) or unreadable", nil)
	}
	export, err := axo.Parse(raw)
	if err != nil {
		return e.BadRequestError(err.Error(), nil)
	}
	snapshot := axo.Normalize(export)

	unlock := s.lockDevice(device.Id)
	defer unlock()

	stats, uploadID, err := s.importExport(device, snapshot, raw, e.Request.Header.Get("X-Axo-App-Version"), importOptions{})
	if err != nil {
		return e.InternalServerError("could not import the export", map[string]any{"reason": err.Error()})
	}

	return e.JSON(http.StatusOK, uploadResponse{
		UploadID:    uploadID,
		DeviceID:    device.Id,
		ImportedAt:  time.Now().UTC().Format(time.RFC3339),
		ExportedAt:  snapshot.ExportedAt.Format(time.RFC3339),
		Day:         snapshot.CurrentDay,
		importStats: *stats,
	})
}

// setIfChanged sets a field and reports whether the stored value actually
// changed, so re-uploading the same day does not rewrite every row.
func dateTime(value time.Time) types.DateTime {
	parsed, _ := types.ParseDateTime(value.UTC())
	return parsed
}

// assign applies a field map and reports whether anything changed.
func assign(record *core.Record, values map[string]any) bool {
	changed := false
	for key, value := range values {
		if setIfChanged(record, key, value) {
			changed = true
		}
	}
	return changed
}

func setIfChanged(record *core.Record, key string, value any) bool {
	before := record.Get(key)
	record.Set(key, value)
	after := record.Get(key)
	if before == nil && after == nil {
		return false
	}
	return !reflect.DeepEqual(before, after) && fmt.Sprint(before) != fmt.Sprint(after)
}

// importOptions tunes how a file lands. The phone's own uploads merge in place;
// a parent restoring a backup asks for the file to win over stored history.
type importOptions struct {
	// Authoritative lets the file overwrite rows the family already has,
	// including a parent's later verification. Task definitions are still only
	// created, never rewritten or archived, so restoring an old backup cannot
	// resurrect a task list the child has since changed or delete newer tasks.
	Authoritative bool
}

func (s *Server) importExport(device *core.Record, snap *axo.Snapshot, raw []byte, appVersion string, opts importOptions) (*importStats, string, error) {
	stats := &importStats{}
	var uploadID string

	err := s.app.RunInTransaction(func(tx core.App) error {
		if !opts.Authoritative {
			// Device bookkeeping and settings follow the phone, which is the
			// live device. A restore of an old backup only adds history: it
			// must not roll points, strikes or preferences back to its date.
			device.Set("lastUploadAt", types.NowDateTime())
			device.Set("lastExportAt", dateTime(snap.ExportedAt))
			if strings.TrimSpace(appVersion) != "" {
				device.Set("appVersion", strings.TrimSpace(appVersion))
			}
			if err := tx.Save(device); err != nil {
				return err
			}

			state, err := tx.FindFirstRecordByData("device_state", "device", device.Id)
			if err != nil {
				collection, err := tx.FindCollectionByNameOrId("device_state")
				if err != nil {
					return err
				}
				state = core.NewRecord(collection)
				state.Set("device", device.Id)
				defaultState(state)
			}
			applySettings(state, &snap.Settings)
			if err := tx.Save(state); err != nil {
				return err
			}
		}

		if err := importTasks(tx, device, snap, stats, opts); err != nil {
			return err
		}
		if err := importStatuses(tx, device, snap, stats, opts); err != nil {
			return err
		}
		if err := importDays(tx, device, snap, stats); err != nil {
			return err
		}
		if err := importGoals(tx, device, snap, stats, opts); err != nil {
			return err
		}
		if err := importPlays(tx, device, snap, stats); err != nil {
			return err
		}
		if err := importTimers(tx, device, snap, stats); err != nil {
			return err
		}
		if err := importBadges(tx, device, snap, stats); err != nil {
			return err
		}

		// Keep the exact uploaded file for audit and re-imports.
		collection, err := tx.FindCollectionByNameOrId("uploads")
		if err != nil {
			return err
		}
		upload := core.NewRecord(collection)
		upload.Set("device", device.Id)
		upload.Set("exportedAt", dateTime(snap.ExportedAt))
		upload.Set("format", snap.Format)
		upload.Set("appVersion", strings.TrimSpace(appVersion))
		upload.Set("daysCount", stats.Days)
		upload.Set("tasksCount", stats.Tasks)
		upload.Set("playsCount", stats.Plays)
		file, err := filesystem.NewFileFromBytes(raw, fmt.Sprintf("axo-%s.json", snap.ExportedAt.UTC().Format("2006-01-02")))
		if err == nil {
			upload.Set("raw", file)
		}
		if err := tx.Save(upload); err != nil {
			return err
		}
		uploadID = upload.Id
		return nil
	})
	if err != nil {
		return nil, "", err
	}
	return stats, uploadID, nil
}

func applySettings(state *core.Record, st *axo.Settings) {
	setIfChanged(state, "points", st.Points)
	setIfChanged(state, "onboardingComplete", st.OnboardingComplete)
	setIfChanged(state, "strikes", st.Strikes)
	if st.StrikeDay != nil {
		setIfChanged(state, "strikeDay", *st.StrikeDay)
	}
	setIfChanged(state, "penaltyPoints", st.PenaltyPoints)
	setIfChanged(state, "gameLimitEnabled", st.GameLimitEnabled)
	setIfChanged(state, "rewardedPlays", st.RewardedPlays)
	setIfChanged(state, "playLimitMinutes", st.PlayLimitMinutes)
	setIfChanged(state, "completionBonusEnabled", st.CompletionBonus)
	setIfChanged(state, "completionBonusPoints", st.CompletionBonusPoints)
	setIfChanged(state, "streakBonusEnabled", st.StreakBonus)
	setIfChanged(state, "streakBonusMaxPoints", st.StreakBonusMaxPoints)
	setIfChanged(state, "dayHighlightEnabled", st.DayHighlight)
	setIfChanged(state, "autoLockPreviousDaysEnabled", st.AutoLockPreviousDays)
	setIfChanged(state, "eveningReminderEnabled", st.EveningReminder)
	setIfChanged(state, "eveningReminderHour", st.EveningHour)
	setIfChanged(state, "eveningReminderMinute", st.EveningMinute)
	setIfChanged(state, "moodNudgesEnabled", st.MoodNudges)
	setIfChanged(state, "missesYouEnabled", st.MissesYou)
	if st.Language != nil && *st.Language != "" {
		setIfChanged(state, "language", *st.Language)
	}
	setIfChanged(state, "axoBond", st.AxoBond)
	setIfChanged(state, "axoEnergy", st.AxoEnergy)
	setIfChanged(state, "axoDay", st.AxoDay)
	setIfChanged(state, "axoLastActiveDay", st.AxoLastActiveDay)
	if st.AxoTally != nil {
		setIfChanged(state, "axoTally", st.AxoTally)
	}
	if st.ActivatedOn != nil {
		setIfChanged(state, "activatedOn", *st.ActivatedOn)
	}
	setIfChanged(state, "timerEnabled", st.TimerEnabled)
	setIfChanged(state, "timerMusicMuted", st.TimerMusicMuted)
	setIfChanged(state, "gamesPlayed", st.GamesPlayed)
	setIfChanged(state, "pointsEarned", st.PointsEarned)
	setIfChanged(state, "timerMinutes", st.TimerMinutes)
}

func importTasks(tx core.App, device *core.Record, snap *axo.Snapshot, stats *importStats, opts importOptions) error {
	collection, err := tx.FindCollectionByNameOrId("tasks")
	if err != nil {
		return err
	}
	existing, err := tx.FindRecordsByFilter("tasks", "device = {:device}", "", 0, 0, dbx.Params{"device": device.Id})
	if err != nil {
		return err
	}
	byID := make(map[string]*core.Record, len(existing))
	for _, record := range existing {
		byID[record.GetString("taskId")] = record
	}

	for _, def := range snap.Tasks {
		record := byID[def.TaskID]
		created := false
		if record == nil {
			record = core.NewRecord(collection)
			record.Set("device", device.Id)
			record.Set("taskId", def.TaskID)
			record.Set("source", "kid")
			created = true
		} else if opts.Authoritative {
			// A restore adds history; it never redefines a task the app has
			// since renamed, repriced or archived.
			continue
		}
		// The parent wins over an upload made before their change, the same way
		// statuses are protected: otherwise the child's next export would undo
		// a rename or reprice made seconds earlier. The child takes the task
		// back once its export is newer than the parent's edit.
		if !opts.Authoritative &&
			!created &&
			record.GetString("source") == "parent" &&
			record.GetDateTime("updated").Time().After(snap.ExportedAt) {
			continue
		}
		values := map[string]any{
			"title":     def.Title,
			"points":    def.Points,
			"icon":      def.Icon,
			"optional":  def.Optional,
			"todayOnly": def.TodayOnly,
			"weekdays":  def.Weekdays,
			"day":       def.Day,
		}
		if record.GetString("source") != "parent" {
			// A kid task missing from the newest snapshot was deleted in the app.
			values["archived"] = !snap.ActiveTaskIDs[def.TaskID]
		}
		changed := assign(record, values)
		if created || changed {
			if err := tx.Save(record); err != nil {
				return err
			}
			stats.Tasks++
		}
	}
	return nil
}

func importStatuses(tx core.App, device *core.Record, snap *axo.Snapshot, stats *importStats, opts importOptions) error {
	collection, err := tx.FindCollectionByNameOrId("task_statuses")
	if err != nil {
		return err
	}
	existing, err := tx.FindRecordsByFilter("task_statuses", "device = {:device}", "", 0, 0, dbx.Params{"device": device.Id})
	if err != nil {
		return err
	}
	byKey := make(map[string]*core.Record, len(existing))
	for _, record := range existing {
		byKey[record.GetString("day")+"|"+record.GetString("taskId")] = record
	}

	for _, state := range snap.Statuses {
		key := state.Day + "|" + state.TaskID
		record := byKey[key]
		created := false
		if record == nil {
			record = core.NewRecord(collection)
			record.Set("device", device.Id)
			record.Set("day", state.Day)
			record.Set("taskId", state.TaskID)
			created = true
		}
		// The parent wins over a upload made before their change, otherwise the
		// child's next export would undo a verification made seconds earlier.
		// A restoring parent asked for the file to win, so skip that guard.
		if !opts.Authoritative && !created && record.GetString("updatedBy") == "parent" && record.GetDateTime("updated").Time().After(snap.ExportedAt) {
			continue
		}
		// A normal upload is the phone taking ownership of the row; a parent
		// restore is a parent edit, so the phone applies it like any other.
		updatedBy := "kid"
		if opts.Authoritative {
			updatedBy = "parent"
		}
		changed := assign(record, map[string]any{
			"status":    state.Status,
			"title":     state.Title,
			"points":    state.Points,
			"icon":      state.Icon,
			"optional":  state.Optional,
			"updatedBy": updatedBy,
		})
		if created || changed {
			if err := tx.Save(record); err != nil {
				return err
			}
			stats.Statuses++
		}
	}
	return nil
}

func importDays(tx core.App, device *core.Record, snap *axo.Snapshot, stats *importStats) error {
	collection, err := tx.FindCollectionByNameOrId("days")
	if err != nil {
		return err
	}
	existing, err := tx.FindRecordsByFilter("days", "device = {:device}", "", 0, 0, dbx.Params{"device": device.Id})
	if err != nil {
		return err
	}
	byDay := make(map[string]*core.Record, len(existing))
	for _, record := range existing {
		byDay[record.GetString("day")] = record
	}

	for _, day := range snap.Days {
		record := byDay[day.Day]
		created := false
		if record == nil {
			record = core.NewRecord(collection)
			record.Set("device", device.Id)
			record.Set("day", day.Day)
			created = true
		}
		changed := assign(record, map[string]any{
			"completed": day.Completed,
			"total":     day.Total,
			"bonus":     day.Bonus,
			"locked":    day.Locked,
			"highlight": day.Highlight,
		})
		if created || changed {
			if err := tx.Save(record); err != nil {
				return err
			}
			stats.Days++
		}
	}
	return nil
}

func importGoals(tx core.App, device *core.Record, snap *axo.Snapshot, stats *importStats, opts importOptions) error {
	collection, err := tx.FindCollectionByNameOrId("goals")
	if err != nil {
		return err
	}
	existing, err := tx.FindRecordsByFilter("goals", "device = {:device}", "", 0, 0, dbx.Params{"device": device.Id})
	if err != nil {
		return err
	}
	byID := make(map[string]*core.Record, len(existing))
	for _, record := range existing {
		byID[record.GetString("goalId")] = record
	}
	seen := map[string]bool{}
	for _, goal := range snap.Goals {
		seen[goal.ID] = true
		record := byID[goal.ID]
		created := false
		if record == nil {
			record = core.NewRecord(collection)
			record.Set("device", device.Id)
			record.Set("goalId", goal.ID)
			record.Set("source", "kid")
			created = true
		}
		// A parent's edit or archive made after this export wins, the same way
		// task edits and status decisions are protected from a stale upload.
		if !opts.Authoritative &&
			!created &&
			record.GetString("source") == "parent" &&
			record.GetDateTime("updated").Time().After(snap.ExportedAt) {
			continue
		}
		values := map[string]any{
			"title":    goal.Title,
			"cost":     goal.Cost,
			"icon":     goal.Icon,
			"archived": false,
		}
		if !opts.Authoritative {
			values["source"] = "kid"
		}
		if goal.CompletedOn != nil {
			values["completedOn"] = *goal.CompletedOn
		}
		changed := assign(record, values)
		if created || changed {
			if err := tx.Save(record); err != nil {
				return err
			}
			stats.Goals++
		}
	}
	for id, record := range byID {
		if seen[id] || record.GetBool("archived") {
			continue
		}
		if !opts.Authoritative &&
			record.GetString("source") == "parent" &&
			record.GetDateTime("updated").Time().After(snap.ExportedAt) {
			continue
		}
		record.Set("archived", true)
		if err := tx.Save(record); err != nil {
			return err
		}
	}
	return nil
}

func importPlays(tx core.App, device *core.Record, snap *axo.Snapshot, stats *importStats) error {
	if len(snap.Plays) == 0 {
		return nil
	}
	collection, err := tx.FindCollectionByNameOrId("game_plays")
	if err != nil {
		return err
	}
	existing, err := tx.FindRecordsByFilter("game_plays", "device = {:device}", "", 0, 0, dbx.Params{"device": device.Id})
	if err != nil {
		return err
	}
	seen := make(map[string]bool, len(existing))
	for _, record := range existing {
		seen[playKey(record.GetString("gameId"), record.GetDateTime("at").Time())] = true
	}
	for _, play := range snap.Plays {
		key := playKey(play.GameID, play.At)
		if seen[key] {
			continue
		}
		seen[key] = true
		record := core.NewRecord(collection)
		record.Set("device", device.Id)
		record.Set("gameId", play.GameID)
		record.Set("at", dateTime(play.At))
		if err := tx.Save(record); err != nil {
			return err
		}
		stats.Plays++
	}
	return nil
}

func playKey(gameID string, at time.Time) string {
	return gameID + "|" + fmt.Sprint(at.UTC().UnixMilli())
}

func importTimers(tx core.App, device *core.Record, snap *axo.Snapshot, stats *importStats) error {
	if len(snap.Timers) == 0 {
		return nil
	}
	collection, err := tx.FindCollectionByNameOrId("timer_sessions")
	if err != nil {
		return err
	}
	existing, err := tx.FindRecordsByFilter("timer_sessions", "device = {:device}", "", 0, 0, dbx.Params{"device": device.Id})
	if err != nil {
		return err
	}
	byID := make(map[string]*core.Record, len(existing))
	for _, record := range existing {
		byID[record.GetString("sessionId")] = record
	}
	for _, session := range snap.Timers {
		record := byID[session.ID]
		created := false
		if record == nil {
			record = core.NewRecord(collection)
			record.Set("device", device.Id)
			record.Set("sessionId", session.ID)
			created = true
		}
		values := map[string]any{
			"reason":        session.Reason,
			"targetMillis":  session.TargetMillis,
			"elapsedMillis": session.ElapsedMS,
			"startedAt":     session.StartedAt,
			"status":        session.Status,
		}
		if session.EndedAt != nil {
			values["endedAt"] = *session.EndedAt
		}
		if session.RunningSince != nil {
			values["runningSince"] = *session.RunningSince
		}
		changed := assign(record, values)
		if created || changed {
			if err := tx.Save(record); err != nil {
				return err
			}
			stats.Timers++
		}
	}
	return nil
}

func importBadges(tx core.App, device *core.Record, snap *axo.Snapshot, stats *importStats) error {
	if len(snap.Badges) == 0 {
		return nil
	}
	collection, err := tx.FindCollectionByNameOrId("badges")
	if err != nil {
		return err
	}
	existing, err := tx.FindRecordsByFilter("badges", "device = {:device}", "", 0, 0, dbx.Params{"device": device.Id})
	if err != nil {
		return err
	}
	byID := make(map[string]*core.Record, len(existing))
	for _, record := range existing {
		byID[record.GetString("badgeId")] = record
	}
	for _, badge := range snap.Badges {
		record := byID[badge.BadgeID]
		created := false
		if record == nil {
			record = core.NewRecord(collection)
			record.Set("device", device.Id)
			record.Set("badgeId", badge.BadgeID)
			created = true
		}
		changed := assign(record, map[string]any{"earnedOn": badge.EarnedOn})
		if created || changed {
			if err := tx.Save(record); err != nil {
				return err
			}
			stats.Badges++
		}
	}
	return nil
}
