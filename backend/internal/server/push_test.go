package server

import "testing"

// The data-only FCM payload must carry the `app: axo` marker the phone's
// handlers require, and every value must be a string (FCM rejects numbers and
// booleans in the data map).
func TestFCMDataPayloadIncludesTheAppMarker(t *testing.T) {
	payload := fcmDataFromFields(
		"evt1",
		"task_verified",
		"sweep",
		map[string]any{
			"taskId":    "sweep",
			"taskTitle": "Sweep",
			"day":       "2026-12-12",
			"points":    float64(3),
			"optional":  true,
		},
	)

	checks := map[string]string{
		"app":       "axo",
		"event":     "evt1",
		"kind":      "task_verified",
		"taskId":    "sweep",
		"taskTitle": "Sweep",
		"day":       "2026-12-12",
		"points":    "3",
		"optional":  "true",
	}
	for key, want := range checks {
		if got := payload[key]; got != want {
			t.Errorf("payload[%q] = %q, want %q", key, got, want)
		}
	}
}
