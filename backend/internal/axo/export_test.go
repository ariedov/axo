package axo

import (
	"os"
	"testing"
)

const minimal = `{
  "app": "axo",
  "format": 2,
  "exportedAt": "2026-12-12T08:30:00.000Z",
  "data": {
    "points": 7,
    "tasks": {"day": "2026-12-12", "tasks": [
      {"id": "brush", "title": "Brush", "points": 2, "icon": "brush", "status": "verified"}
    ]},
    "taskDays": {"2026-12-12": {"day": "2026-12-12", "tasks": [
      {"id": "brush", "title": "Brush", "points": 2, "icon": "brush", "status": "verified"}
    ]}},
    "goals": [],
    "history": {"days": {"2026-12-12": {"completed": 1, "total": 1}}},
    "gamePlays": {"rounds": []}
  }
}`

func TestParseRejectsForeignFiles(t *testing.T) {
	cases := map[string]string{
		"wrong app":    `{"app":"something","format":2}`,
		"format zero":  `{"app":"axo","format":0}`,
		"newer format": `{"app":"axo","format":3}`,
		"invalid json": `{`,
	}
	for name, raw := range cases {
		if _, err := Parse([]byte(raw)); err == nil {
			t.Errorf("%s: expected an error", name)
		}
	}
}

func TestNormalizeMinimal(t *testing.T) {
	export, err := Parse([]byte(minimal))
	if err != nil {
		t.Fatalf("parse: %v", err)
	}
	snapshot := Normalize(export)

	if snapshot.CurrentDay != "2026-12-12" {
		t.Errorf("current day = %q", snapshot.CurrentDay)
	}
	if len(snapshot.Tasks) != 1 || snapshot.Tasks[0].TaskID != "brush" {
		t.Fatalf("tasks = %+v", snapshot.Tasks)
	}
	if !snapshot.ActiveTaskIDs["brush"] {
		t.Error("brush should be an active task")
	}
	if len(snapshot.Statuses) != 1 || snapshot.Statuses[0].Status != "verified" {
		t.Errorf("statuses = %+v", snapshot.Statuses)
	}
	if len(snapshot.Days) != 1 || snapshot.Days[0].Completed != 1 || snapshot.Days[0].Total != 1 {
		t.Errorf("days = %+v", snapshot.Days)
	}
	if snapshot.Settings.PenaltyPoints != DefaultPenaltyPoints {
		t.Errorf("penalty points default = %d", snapshot.Settings.PenaltyPoints)
	}
	if !snapshot.Settings.GameLimitEnabled || snapshot.Settings.RewardedPlays != DefaultRewardedPlays {
		t.Errorf("game limit defaults = %+v", snapshot.Settings)
	}
	if snapshot.Settings.AxoBond != DefaultAxoBond || snapshot.Settings.AxoEnergy != DefaultAxoEnergy {
		t.Errorf("axo defaults = %+v", snapshot.Settings)
	}
}

func TestNormalizeFixture(t *testing.T) {
	raw, err := os.ReadFile("../../testdata/export.json")
	if err != nil {
		t.Fatalf("fixture: %v", err)
	}
	export, err := Parse(raw)
	if err != nil {
		t.Fatalf("parse: %v", err)
	}
	snapshot := Normalize(export)

	if snapshot.Settings.Points != 42 || snapshot.Settings.AxoBond != 55 {
		t.Errorf("settings = %+v", snapshot.Settings)
	}
	if snapshot.Settings.ActivatedOn == nil || *snapshot.Settings.ActivatedOn != "2026-11-01" {
		t.Errorf("activatedOn = %v", snapshot.Settings.ActivatedOn)
	}
	if snapshot.Settings.AxoTally == nil || snapshot.Settings.AxoTally["submitted"] != 1 {
		t.Errorf("axo tally = %+v", snapshot.Settings.AxoTally)
	}
	if snapshot.Settings.GamesPlayed != 12 || snapshot.Settings.TimerMinutes != 35 {
		t.Errorf("achievements = %+v", snapshot.Settings)
	}
	if len(snapshot.Tasks) != 3 {
		t.Errorf("tasks = %+v", snapshot.Tasks)
	}
	// The newer occurrence wins: read has weekdays on 2026-12-12.
	for _, task := range snapshot.Tasks {
		if task.TaskID == "read" && len(task.Weekdays) != 3 {
			t.Errorf("read weekdays = %v", task.Weekdays)
		}
	}
	if len(snapshot.Statuses) != 5 {
		t.Errorf("statuses = %d", len(snapshot.Statuses))
	}
	if len(snapshot.Days) != 2 {
		t.Fatalf("days = %+v", snapshot.Days)
	}
	for _, day := range snapshot.Days {
		if day.Day == "2026-12-11" {
			if !day.Bonus || day.Completed != 2 || day.Highlight == "" {
				t.Errorf("2026-12-11 = %+v", day)
			}
		}
		if day.Day == "2026-12-12" && (day.Bonus || day.Completed != 1 || day.Total != 2) {
			t.Errorf("2026-12-12 = %+v", day)
		}
	}
	if len(snapshot.Badges) != 1 || snapshot.Badges[0].EarnedOn != "2026-11-01" {
		t.Errorf("badges = %+v", snapshot.Badges)
	}
	if len(snapshot.Timers) != 1 || snapshot.Timers[0].Reason != "Читання" {
		t.Errorf("timers = %+v", snapshot.Timers)
	}
	if len(snapshot.Plays) != 2 || len(snapshot.Goals) != 1 {
		t.Errorf("plays = %d goals = %d", len(snapshot.Plays), len(snapshot.Goals))
	}
}

func TestNormalizeFormatOneWithoutTaskDays(t *testing.T) {
	const old = `{
	  "app": "axo",
	  "format": 1,
	  "exportedAt": "2026-12-01T19:00:00.000Z",
	  "data": {
	    "points": 3,
	    "tasks": {"day": "2026-12-01", "tasks": [
	      {"id": "a", "title": "A", "points": 1, "emoji": "star", "status": "pending"}
	    ]},
	    "goals": [],
	    "history": {"days": {}},
	    "gamePlays": {"rounds": []}
	  }
	}`
	export, err := Parse([]byte(old))
	if err != nil {
		t.Fatalf("parse: %v", err)
	}
	snapshot := Normalize(export)
	if len(snapshot.Tasks) != 1 || snapshot.Tasks[0].Icon != "star" {
		t.Errorf("tasks = %+v", snapshot.Tasks)
	}
	if len(snapshot.Days) != 1 || snapshot.Days[0].Total != 1 || snapshot.Days[0].Completed != 0 {
		t.Errorf("days = %+v", snapshot.Days)
	}
}

func TestCountDayHonoursWeekdaysAndOptional(t *testing.T) {
	// 2026-12-12 is a Saturday (weekday 6).
	snapshot := &DaySnapshot{Day: "2026-12-12", Tasks: []Task{
		{ID: "mon", Status: "verified", Weekdays: []int{1}},
		{ID: "sat", Status: "verified", Weekdays: []int{6}},
		{ID: "any", Status: "pending"},
		{ID: "extra", Status: "pending", Optional: true},
	}}
	completed, total := countDay(snapshot)
	if completed != 1 || total != 2 {
		t.Errorf("countDay = %d/%d", completed, total)
	}
}

func TestNormalizeGoalCompletedOnAcceptsDayAndTimestamp(t *testing.T) {
	const raw = `{
	  "app":"axo","format":2,"exportedAt":"2026-12-12T10:00:00.000Z",
	  "data":{
	    "points":0,
	    "tasks":{"day":"2026-12-12","tasks":[]},
	    "goals":[
	      {"id":"day","title":"Day","cost":10,"icon":"gift","completedOn":"2026-12-10"},
	      {"id":"local","title":"Local","cost":10,"icon":"gift","completedOn":"2026-12-11T18:20:30.000"},
	      {"id":"zoned","title":"Zoned","cost":10,"icon":"gift","completedOn":"2026-12-12T23:30:00.000Z"},
	      {"id":"bad","title":"Bad","cost":10,"icon":"gift","completedOn":"tomorrow"}
	    ],
	    "history":{"days":{}},
	    "gamePlays":{"rounds":[]}
	  }
	}`
	export, err := Parse([]byte(raw))
	if err != nil {
		t.Fatalf("parse: %v", err)
	}
	snapshot := Normalize(export)
	got := map[string]*string{}
	for _, goal := range snapshot.Goals {
		got[goal.ID] = goal.CompletedOn
	}
	for id, want := range map[string]string{
		"day":   "2026-12-10",
		"local": "2026-12-11",
		"zoned": "2026-12-12",
	} {
		if got[id] == nil || *got[id] != want {
			t.Errorf("%s completedOn = %v, want %s", id, got[id], want)
		}
	}
	if got["bad"] != nil {
		t.Errorf("bad completedOn = %q, want nil", *got["bad"])
	}
}

func TestNormalizeDedupesRunningTimer(t *testing.T) {
	const raw = `{
	  "app":"axo","format":2,"exportedAt":"2026-12-12T10:00:00.000Z",
	  "data":{
	    "points":0,
	    "tasks":{"day":"2026-12-12","tasks":[]},
	    "goals":[],
	    "history":{"days":{}},
	    "gamePlays":{"rounds":[]},
	    "timer":{"enabled":true,"musicMuted":false,
	      "active":{"id":"t1","reason":"now","targetMillis":1000,"elapsedMillis":0,"startedAt":"2026-12-12T09:59:00.000Z","status":"running"},
	      "history":[{"id":"t1","reason":"now","targetMillis":1000,"elapsedMillis":0,"startedAt":"2026-12-12T09:59:00.000Z","status":"running"}]}
	  }
	}`
	export, err := Parse([]byte(raw))
	if err != nil {
		t.Fatalf("parse: %v", err)
	}
	snapshot := Normalize(export)
	if len(snapshot.Timers) != 1 {
		t.Fatalf("timers = %+v", snapshot.Timers)
	}
}
