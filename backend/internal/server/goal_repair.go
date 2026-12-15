package server

import (
	"fmt"
	"io"
	"log"
	"strings"

	"github.com/pocketbase/dbx"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tools/filesystem"

	"github.com/ariedov/axo/backend/internal/axo"
)

// RepairGoalCompletions fills in goal.completedOn rows left blank by older kid
// uploads. Those uploads stored a full ISO timestamp, which the old normaliser
// dropped, so redeemed goals looked active in the parent app. Recent raw
// uploads still contain the original values; recover them there so deploying
// the backend fixes existing history without a kid resync.
func RepairGoalCompletions(app core.App) error {
	all, err := app.FindAllRecords("goals")
	if err != nil {
		return fmt.Errorf("find goals: %w", err)
	}
	byDevice := map[string][]*core.Record{}
	for _, goal := range all {
		if strings.TrimSpace(goal.GetString("completedOn")) != "" {
			continue
		}
		device := goal.GetString("device")
		if device == "" {
			continue
		}
		byDevice[device] = append(byDevice[device], goal)
	}
	if len(byDevice) == 0 {
		return nil
	}

	fsys, err := app.NewFilesystem()
	if err != nil {
		return fmt.Errorf("open upload filesystem: %w", err)
	}
	defer fsys.Close()

	repaired := 0
	for device, deviceGoals := range byDevice {
		uploads, err := app.FindRecordsByFilter(
			"uploads",
			"device = {:device}",
			"-exportedAt,-created",
			20,
			0,
			dbx.Params{"device": device},
		)
		if err != nil {
			log.Printf("goal completion repair: uploads for %s: %v", device, err)
			continue
		}

		pending := map[string]*core.Record{}
		for _, goal := range deviceGoals {
			id := goal.GetString("goalId")
			if id != "" {
				pending[id] = goal
			}
		}
		for _, upload := range uploads {
			if len(pending) == 0 {
				break
			}
			filename := upload.GetString("raw")
			if filename == "" {
				if names := upload.GetStringSlice("raw"); len(names) > 0 {
					filename = names[0]
				}
			}
			if filename == "" {
				continue
			}

			raw, err := readUpload(fsys, upload.BaseFilesPath()+"/"+filename)
			if err != nil {
				log.Printf("goal completion repair: read upload %s: %v", upload.Id, err)
				continue
			}
			export, err := axo.Parse(raw)
			if err != nil {
				log.Printf("goal completion repair: parse upload %s: %v", upload.Id, err)
				continue
			}
			snapshot := axo.Normalize(export)
			for _, goal := range snapshot.Goals {
				if goal.CompletedOn == nil {
					continue
				}
				day := strings.TrimSpace(*goal.CompletedOn)
				record := pending[goal.ID]
				if record == nil || day == "" {
					continue
				}
				record.Set("completedOn", day)
				if err := app.Save(record); err != nil {
					return fmt.Errorf("save goal %s: %w", record.Id, err)
				}
				delete(pending, goal.ID)
				repaired++
			}
		}
	}
	if repaired > 0 {
		log.Printf("goal completion repair: restored %d redeemed goal dates", repaired)
	}
	return nil
}

func readUpload(fsys *filesystem.System, key string) ([]byte, error) {
	reader, err := fsys.GetReader(key)
	if err != nil {
		return nil, err
	}
	defer reader.Close()
	return io.ReadAll(reader)
}
