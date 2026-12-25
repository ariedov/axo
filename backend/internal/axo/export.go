// Package axo reads the kid app's format-2 backup ("export") and turns it into
// flat rows that can be stored relationally in PocketBase.
package axo

import (
	"encoding/json"
	"errors"
	"fmt"
	"sort"
	"strings"
	"time"
)

const (
	AppID = "axo"

	// MaxFormat is the newest backup format this backend understands.
	MaxFormat = 2

	// App defaults, mirrored from the kid app's lib/config.dart so missing
	// fields from older backups land on the same values the app uses.
	DefaultPenaltyPoints         = 10
	DefaultGameLimitEnabled      = true
	DefaultRewardedPlays         = 5
	DefaultPlayLimitMinutes      = 15
	DefaultCompletionBonus       = true
	DefaultCompletionBonusPoints = 10
	DefaultStreakBonus           = true
	DefaultStreakBonusMaxPoints  = 20
	DefaultDayHighlight          = true
	DefaultAutoLockPreviousDays  = true
	DefaultEveningReminder       = true
	DefaultEveningReminderHour   = 21
	DefaultEveningReminderMin    = 0
	DefaultMoodNudges            = true
	DefaultMissesYou             = true
	DefaultAxoEnergy             = 20
	DefaultAxoBond               = 20
)

// Statuses accepted by the kid app.
var TaskStatuses = []string{"pending", "submitted", "verified"}

// Export is the top level of axo-YYYY-MM-DD.json.
type Export struct {
	App        string    `json:"app"`
	Format     int       `json:"format"`
	ExportedAt time.Time `json:"exportedAt"`
	Data       Data      `json:"data"`
}

// Data is the "data" object of the export.
type Data struct {
	Points             int                    `json:"points"`
	OnboardingComplete bool                   `json:"onboardingComplete"`
	Tasks              *DaySnapshot           `json:"tasks"`
	TaskDays           map[string]DaySnapshot `json:"taskDays"`
	Goals              []Goal                 `json:"goals"`
	History            History                `json:"history"`
	GamePlays          GamePlays              `json:"gamePlays"`
	Strikes            int                    `json:"strikes"`
	StrikeDay          *string                `json:"strikeDay"`
	PenaltyPoints      *int                   `json:"penaltyPoints"`
	GameLimitEnabled   *bool                  `json:"gameLimitEnabled"`
	RewardedPlays      *int                   `json:"rewardedPlays"`
	PlayLimitMinutes   *int                   `json:"playLimitMinutes"`
	CompletionBonus    *bool                  `json:"completionBonusEnabled"`
	CompletionPoints   *int                   `json:"completionBonusPoints"`
	StreakBonus        *bool                  `json:"streakBonusEnabled"`
	StreakBonusMax     *int                   `json:"streakBonusMaxPoints"`
	DayHighlight       *bool                  `json:"dayHighlightEnabled"`
	AutoLockPrevDays   *bool                  `json:"autoLockPreviousDaysEnabled"`
	EveningReminder    *bool                  `json:"eveningReminderEnabled"`
	EveningHour        *int                   `json:"eveningReminderHour"`
	EveningMinute      *int                   `json:"eveningReminderMinute"`
	MoodNudges         *bool                  `json:"moodNudgesEnabled"`
	MissesYou          *bool                  `json:"missesYouEnabled"`
	Axo                *AxoState              `json:"axo"`
	Language           *string                `json:"language"`
	Timer              *TimerSnapshot         `json:"timer"`
	Achievements       *Achievements          `json:"achievements"`
}

// DaySnapshot is one day of tasks: {"day": "2026-12-12", "tasks": [...]}.
type DaySnapshot struct {
	Day   string `json:"day"`
	Tasks []Task `json:"tasks"`
}

// Task is a task definition with the status it had on that day.
type Task struct {
	ID        string `json:"id"`
	Title     string `json:"title"`
	Points    int    `json:"points"`
	Icon      string `json:"icon"`
	Emoji     string `json:"emoji"`
	Status    string `json:"status"`
	TodayOnly bool   `json:"todayOnly"`
	Optional  bool   `json:"optional"`
	Weekdays  []int  `json:"weekdays"`
}

func (t Task) icon() string {
	if t.Icon != "" {
		return t.Icon
	}
	if t.Emoji != "" {
		return t.Emoji
	}
	return "star"
}

// ValidWeekdays keeps only 1..7, sorted and deduplicated, like the app does.
func (t Task) validWeekdays() []int {
	if len(t.Weekdays) == 0 {
		return nil
	}
	seen := map[int]bool{}
	var days []int
	for _, d := range t.Weekdays {
		if d >= 1 && d <= 7 && !seen[d] {
			seen[d] = true
			days = append(days, d)
		}
	}
	sort.Ints(days)
	return days
}

// Goal is a reward the child saves points for.
type Goal struct {
	ID          string  `json:"id"`
	Title       string  `json:"title"`
	Cost        int     `json:"cost"`
	Icon        string  `json:"icon"`
	CompletedOn *string `json:"completedOn"`
}

// History holds per-day completion counts plus parent bookkeeping.
type History struct {
	ActivatedOn *string                `json:"activatedOn"`
	Days        map[string]DayProgress `json:"days"`
	BonusDays   []string               `json:"bonusDays"`
	LockedDays  []string               `json:"lockedDays"`
	Highlights  map[string]string      `json:"highlights"`
}

type DayProgress struct {
	Completed int `json:"completed"`
	Total     int `json:"total"`
}

type GamePlays struct {
	Rounds []GamePlay `json:"rounds"`
}

type GamePlay struct {
	GameID string    `json:"gameId"`
	At     time.Time `json:"at"`
}

type TimerSnapshot struct {
	Enabled    bool           `json:"enabled"`
	MusicMuted bool           `json:"musicMuted"`
	Active     *TimerSession  `json:"active"`
	History    []TimerSession `json:"history"`
}

type TimerSession struct {
	ID           string  `json:"id"`
	Reason       string  `json:"reason"`
	TargetMillis int64   `json:"targetMillis"`
	ElapsedMS    int64   `json:"elapsedMillis"`
	StartedAt    string  `json:"startedAt"`
	EndedAt      *string `json:"endedAt"`
	RunningSince *string `json:"runningSince"`
	Status       string  `json:"status"`
}

type Achievements struct {
	Earned       map[string]string `json:"earned"`
	GamesPlayed  int               `json:"gamesPlayed"`
	PointsEarned int               `json:"pointsEarned"`
	TimerMinutes int               `json:"timerMinutes"`
}

type AxoState struct {
	Bond          int          `json:"bond"`
	Energy        int          `json:"energy"`
	Day           string       `json:"day"`
	LastActiveDay string       `json:"lastActiveDay"`
	Tally         *AxoDayTally `json:"tally"`
}

// AxoDayTally is what Axo noticed today; it resets at midnight in the app.
type AxoDayTally struct {
	Submitted    int  `json:"submitted"`
	Verified     int  `json:"verified"`
	ScoredRounds int  `json:"scoredRounds"`
	TimerRounds  int  `json:"timerSessions"`
	Highlight    bool `json:"highlight"`
	AllDone      bool `json:"allDone"`
}

// Parse validates the envelope and decodes an export.
func Parse(raw []byte) (*Export, error) {
	var probe struct {
		App    string `json:"app"`
		Format int    `json:"format"`
	}
	if err := json.Unmarshal(raw, &probe); err != nil {
		return nil, fmt.Errorf("invalid JSON: %w", err)
	}
	if probe.App != AppID {
		return nil, errors.New(`not an Axo backup: "app" must be "axo"`)
	}
	if probe.Format < 1 {
		return nil, errors.New("unknown backup format")
	}
	if probe.Format > MaxFormat {
		return nil, fmt.Errorf("backup format %d is newer than supported (%d)", probe.Format, MaxFormat)
	}

	var export Export
	if err := json.Unmarshal(raw, &export); err != nil {
		return nil, fmt.Errorf("invalid export: %w", err)
	}
	if export.Format == 0 {
		export.Format = probe.Format
	}
	if export.Data.TaskDays == nil {
		export.Data.TaskDays = map[string]DaySnapshot{}
	}
	if export.Data.History.Days == nil {
		export.Data.History.Days = map[string]DayProgress{}
	}
	return &export, nil
}

// TaskDef is one sibling task row.
type TaskDef struct {
	TaskID    string
	Title     string
	Points    int
	Icon      string
	Optional  bool
	TodayOnly bool
	Weekdays  []int
	Day       string // set for one-offs
}

// TaskState is one task status for one day.
type TaskState struct {
	Day      string
	TaskID   string
	Title    string
	Points   int
	Icon     string
	Optional bool
	Status   string
}

// Day is a per-day rollup row.
type Day struct {
	Day       string
	Completed int
	Total     int
	Bonus     bool
	Locked    bool
	Highlight string
}

// Badge is an earned badge.
type Badge struct {
	BadgeID  string
	EarnedOn string
}

// Settings is the single per-device state row.
type Settings struct {
	Points                int
	OnboardingComplete    bool
	Strikes               int
	StrikeDay             *string
	PenaltyPoints         int
	GameLimitEnabled      bool
	RewardedPlays         int
	PlayLimitMinutes      int
	CompletionBonus       bool
	CompletionBonusPoints int
	StreakBonus           bool
	StreakBonusMaxPoints  int
	DayHighlight          bool
	AutoLockPreviousDays  bool
	EveningReminder       bool
	EveningHour           int
	EveningMinute         int
	MoodNudges            bool
	MissesYou             bool
	Language              *string
	AxoBond               int
	AxoEnergy             int
	AxoDay                string
	AxoLastActiveDay      string
	AxoTally              map[string]any
	ActivatedOn           *string
	TimerEnabled          bool
	TimerMusicMuted       bool
	GamesPlayed           int
	PointsEarned          int
	TimerMinutes          int
}

// Snapshot is a fully normalised export.
type Snapshot struct {
	ExportedAt time.Time
	Format     int

	// ActiveTaskIDs are the tasks in the newest day snapshot. Anything else is
	// treated as deleted in the kid app so the parent app can hide it.
	ActiveTaskIDs map[string]bool
	// CurrentDay is the newest day the export contains.
	CurrentDay string

	Settings Settings
	Tasks    []TaskDef
	Statuses []TaskState
	Days     []Day
	Goals    []Goal
	Plays    []GamePlay
	Timers   []TimerSession
	Badges   []Badge
}

func ior(v *int, fallback int) int {
	if v == nil {
		return fallback
	}
	return *v
}

func bor(v *bool, fallback bool) bool {
	if v == nil {
		return fallback
	}
	return *v
}

// Normalize flattens the export into rows. Days are validated as YYYY-MM-DD and
// unknown statuses fall back to "pending" so one bad row cannot fail an upload.
func Normalize(e *Export) *Snapshot {
	s := &Snapshot{ExportedAt: e.ExportedAt.UTC(), Format: e.Format}
	d := &e.Data

	settings := &s.Settings
	settings.Points = d.Points
	settings.OnboardingComplete = d.OnboardingComplete
	settings.Strikes = d.Strikes
	settings.StrikeDay = cleanDayPtr(d.StrikeDay)
	settings.PenaltyPoints = ior(d.PenaltyPoints, DefaultPenaltyPoints)
	settings.GameLimitEnabled = bor(d.GameLimitEnabled, DefaultGameLimitEnabled)
	settings.RewardedPlays = ior(d.RewardedPlays, DefaultRewardedPlays)
	settings.PlayLimitMinutes = ior(d.PlayLimitMinutes, DefaultPlayLimitMinutes)
	settings.CompletionBonus = bor(d.CompletionBonus, DefaultCompletionBonus)
	settings.CompletionBonusPoints = ior(d.CompletionPoints, DefaultCompletionBonusPoints)
	settings.StreakBonus = bor(d.StreakBonus, DefaultStreakBonus)
	settings.StreakBonusMaxPoints = ior(d.StreakBonusMax, DefaultStreakBonusMaxPoints)
	settings.DayHighlight = bor(d.DayHighlight, DefaultDayHighlight)
	settings.AutoLockPreviousDays = bor(d.AutoLockPrevDays, DefaultAutoLockPreviousDays)
	settings.EveningReminder = bor(d.EveningReminder, DefaultEveningReminder)
	settings.EveningHour = ior(d.EveningHour, DefaultEveningReminderHour)
	settings.EveningMinute = ior(d.EveningMinute, DefaultEveningReminderMin)
	settings.MoodNudges = bor(d.MoodNudges, DefaultMoodNudges)
	settings.MissesYou = bor(d.MissesYou, DefaultMissesYou)
	settings.Language = d.Language
	settings.ActivatedOn = cleanDayPtr(d.History.ActivatedOn)
	settings.AxoBond = DefaultAxoBond
	settings.AxoEnergy = DefaultAxoEnergy
	if d.Axo != nil {
		settings.AxoBond = d.Axo.Bond
		settings.AxoEnergy = d.Axo.Energy
		settings.AxoDay = d.Axo.Day
		settings.AxoLastActiveDay = d.Axo.LastActiveDay
		if d.Axo.Tally != nil {
			settings.AxoTally = map[string]any{
				"submitted":     d.Axo.Tally.Submitted,
				"verified":      d.Axo.Tally.Verified,
				"scoredRounds":  d.Axo.Tally.ScoredRounds,
				"timerSessions": d.Axo.Tally.TimerRounds,
				"highlight":     d.Axo.Tally.Highlight,
				"allDone":       d.Axo.Tally.AllDone,
			}
		}
	}
	if d.Timer != nil {
		settings.TimerEnabled = d.Timer.Enabled
		settings.TimerMusicMuted = d.Timer.MusicMuted
		if d.Timer.Active != nil {
			s.Timers = append(s.Timers, *d.Timer.Active)
		}
		s.Timers = append(s.Timers, d.Timer.History...)
	}
	if d.Achievements != nil {
		settings.GamesPlayed = d.Achievements.GamesPlayed
		settings.PointsEarned = d.Achievements.PointsEarned
		settings.TimerMinutes = d.Achievements.TimerMinutes
		keys := make([]string, 0, len(d.Achievements.Earned))
		for id := range d.Achievements.Earned {
			keys = append(keys, id)
		}
		sort.Strings(keys)
		for _, id := range keys {
			day := strings.TrimSpace(d.Achievements.Earned[id])
			if id == "" || day == "" {
				continue
			}
			s.Badges = append(s.Badges, Badge{BadgeID: id, EarnedOn: day})
		}
	}

	// Every day we know about, whether from taskDays, the current snapshot, or
	// the history rollup.
	days := map[string]*DaySnapshot{}
	for day, snap := range d.TaskDays {
		if !validDay(day) {
			continue
		}
		copied := snap
		copied.Day = day
		days[day] = &copied
	}
	if d.Tasks != nil && validDay(d.Tasks.Day) {
		if _, ok := days[d.Tasks.Day]; !ok {
			days[d.Tasks.Day] = d.Tasks
		}
	}
	dayNames := make([]string, 0, len(days))
	for day := range days {
		dayNames = append(dayNames, day)
	}
	sort.Strings(dayNames)

	// Definitions: the newest occurrence of each task wins, so renames and
	// point changes made later are what the parent app sees. One-offs keep the
	// day they belong to.
	defs := map[string]*TaskDef{}
	var defOrder []string
	for _, day := range dayNames {
		for _, task := range days[day].Tasks {
			if strings.TrimSpace(task.ID) == "" {
				continue
			}
			if _, ok := defs[task.ID]; !ok {
				defOrder = append(defOrder, task.ID)
			}
			def := &TaskDef{
				TaskID:    task.ID,
				Title:     strings.TrimSpace(task.Title),
				Points:    task.Points,
				Icon:      task.icon(),
				Optional:  task.Optional,
				TodayOnly: task.TodayOnly,
				Weekdays:  task.validWeekdays(),
			}
			if task.TodayOnly {
				def.Day = day
			}
			defs[task.ID] = def
		}
	}
	for _, id := range defOrder {
		s.Tasks = append(s.Tasks, *defs[id])
	}

	// Per-day statuses.
	for _, day := range dayNames {
		for _, task := range days[day].Tasks {
			if strings.TrimSpace(task.ID) == "" {
				continue
			}
			status := strings.ToLower(strings.TrimSpace(task.Status))
			if !validStatus(status) {
				status = "pending"
			}
			s.Statuses = append(s.Statuses, TaskState{
				Day:      day,
				TaskID:   task.ID,
				Title:    strings.TrimSpace(task.Title),
				Points:   task.Points,
				Icon:     task.icon(),
				Optional: task.Optional,
				Status:   status,
			})
		}
	}

	// Which tasks are still live: the newest snapshot is the app's current list.
	s.ActiveTaskIDs = map[string]bool{}
	if len(dayNames) > 0 {
		s.CurrentDay = dayNames[len(dayNames)-1]
	}
	active := d.Tasks
	if active == nil && s.CurrentDay != "" {
		active = days[s.CurrentDay]
	}
	if active != nil {
		for _, task := range active.Tasks {
			if task.ID != "" {
				s.ActiveTaskIDs[task.ID] = true
			}
		}
	}

	// Day rollup: history wins; days only present in taskDays get computed.
	bonus := toSet(d.History.BonusDays)
	locked := toSet(d.History.LockedDays)
	daySet := map[string]bool{}
	for day := range d.History.Days {
		if validDay(day) {
			daySet[day] = true
		}
	}
	for day := range days {
		daySet[day] = true
	}
	for day := range d.History.Highlights {
		if validDay(day) {
			daySet[day] = true
		}
	}
	allDays := make([]string, 0, len(daySet))
	for day := range daySet {
		allDays = append(allDays, day)
	}
	sort.Strings(allDays)
	for _, day := range allDays {
		row := Day{Day: day, Bonus: bonus[day], Locked: locked[day], Highlight: d.History.Highlights[day]}
		if progress, ok := d.History.Days[day]; ok {
			row.Completed = progress.Completed
			row.Total = progress.Total
		} else if snap, ok := days[day]; ok {
			row.Completed, row.Total = countDay(snap)
		}
		s.Days = append(s.Days, row)
	}

	for _, goal := range d.Goals {
		if strings.TrimSpace(goal.ID) == "" {
			continue
		}
		completed := cleanGoalDayPtr(goal.CompletedOn)
		s.Goals = append(s.Goals, Goal{
			ID:          goal.ID,
			Title:       strings.TrimSpace(goal.Title),
			Cost:        goal.Cost,
			Icon:        strings.TrimSpace(goal.Icon),
			CompletedOn: completed,
		})
	}

	for _, play := range d.GamePlays.Rounds {
		if play.GameID == "" || play.At.IsZero() {
			continue
		}
		s.Plays = append(s.Plays, play)
	}

	// Timer sessions appear twice in the app when one is running (active +
	// history); keep the first occurrence per id.
	seenTimer := map[string]bool{}
	timers := s.Timers[:0]
	for _, session := range s.Timers {
		if session.ID == "" || seenTimer[session.ID] {
			continue
		}
		seenTimer[session.ID] = true
		timers = append(timers, session)
	}
	s.Timers = timers

	return s
}

// countDay mirrors DayProgress.fromTasks: only mandatory tasks scheduled that
// weekday count, and only verified ones are completed.
func countDay(snap *DaySnapshot) (completed, total int) {
	day, err := time.Parse("2006-01-02", snap.Day)
	if err != nil {
		return 0, 0
	}
	for _, task := range snap.Tasks {
		if task.Optional {
			continue
		}
		if len(task.validWeekdays()) > 0 && !containsInt(task.validWeekdays(), int(day.Weekday())) {
			continue
		}
		total++
		if task.Status == "verified" {
			completed++
		}
	}
	return completed, total
}

func containsInt(values []int, want int) bool {
	for _, v := range values {
		if v == want {
			return true
		}
	}
	return false
}

// BeforeUpload, a task with no matching row must not wipe the child's day.
func validStatus(status string) bool {
	for _, s := range TaskStatuses {
		if s == status {
			return true
		}
	}
	return false
}

func validDay(day string) bool {
	_, err := time.Parse("2006-01-02", day)
	return err == nil
}

func cleanDayPtr(day *string) *string {
	if day == nil {
		return nil
	}
	trimmed := strings.TrimSpace(*day)
	if !validDay(trimmed) {
		return nil
	}
	return &trimmed
}

// A redeemed goal keeps the day it was redeemed on. Older kid apps stored a
// full local ISO timestamp there, so accept both forms and keep just the day.
func cleanGoalDayPtr(value *string) *string {
	if value == nil {
		return nil
	}
	trimmed := strings.TrimSpace(*value)
	if trimmed == "" {
		return nil
	}
	if validDay(trimmed) {
		return &trimmed
	}
	for _, layout := range []string{time.RFC3339Nano, "2006-01-02T15:04:05.999999999"} {
		if parsed, err := time.Parse(layout, trimmed); err == nil {
			day := parsed.Format("2006-01-02")
			return &day
		}
	}
	return nil
}

func toSet(days []string) map[string]bool {
	set := make(map[string]bool, len(days))
	for _, day := range days {
		if validDay(day) {
			set[day] = true
		}
	}
	return set
}
