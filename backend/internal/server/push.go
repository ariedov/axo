package server

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"net/http"
	"net/url"
	"os"
	"strings"
	"time"

	"github.com/pocketbase/dbx"
	"github.com/pocketbase/pocketbase/core"
	"golang.org/x/oauth2/google"
)

// Parent -> child event kinds. The copy is composed on the phone in its own
// language; the server only carries a stable kind plus the structured fields
// the phone needs (`data`), so a Ukrainian child and an English child get the
// same event with their own words.
const (
	EventTaskAdded     = "task_added"
	EventTaskUpdated   = "task_updated"
	EventTaskArchived  = "task_archived"
	EventTaskVerified  = "task_verified"
	EventTaskSubmitted = "task_submitted"
	EventStrikeAdded   = "strike_added"
	EventStrikeCleared = "strike_cleared"
	EventPointsAdded   = "points_added"
	EventPointsRemoved = "points_removed"
	EventGoalAdded     = "goal_added"
	EventGoalUpdated   = "goal_updated"
	EventGoalArchived  = "goal_archived"
	EventGoalRedeemed  = "goal_redeemed"
)

// errTokenInvalid marks an FCM registration that is no longer usable
// (uninstalled app, expired token), so the server can drop the subscription
// instead of pushing to it forever.
var errTokenInvalid = errors.New("push token is no longer valid")

// pusher delivers a data-only FCM message to one device token. Data-only means
// Google/Apple never render a notification from the payload; the app does, so
// task titles pass through only as bytes the app turns into its own copy.
type pusher interface {
	// Send delivers `data` (values must be strings) to `token`. Send must
	// return errTokenInvalid when the token itself is the problem.
	Send(ctx context.Context, token string, data map[string]string) error
	// Disabled reports whether no credentials are configured, so callers can
	// skip the push and rely on the pull path.
	Disabled() bool
}

// nullPusher is used when no service account is configured: everything still
// works through the `push_events` outbox that the phone drains on /changes.
type nullPusher struct{}

func (nullPusher) Send(context.Context, string, map[string]string) error { return nil }
func (nullPusher) Disabled() bool                                        { return true }

// firebasePusher talks to the FCM HTTP v1 API with a service account. The oauth
// transport refreshes the access token for us, so no token is stored here.
type firebasePusher struct {
	projectID string
	client    *http.Client
}

const fcmSendPath = "https://fcm.googleapis.com/v1/projects/%s/messages:send"

// newFirebasePusher builds the FCM client from the service account file
// `credentials` (the JSON Firebase Admin SDK key). Missing or malformed files
// only log here — callers fall back to nullPusher.
func newFirebasePusher(credentials string) (pusher, error) {
	raw, err := os.ReadFile(credentials)
	if err != nil {
		return nil, fmt.Errorf("read service account: %w", err)
	}
	var meta struct {
		ProjectID string `json:"project_id"`
	}
	if err := json.Unmarshal(raw, &meta); err != nil || meta.ProjectID == "" {
		return nil, fmt.Errorf("service account has no project_id")
	}
	cfg, err := google.JWTConfigFromJSON(raw, "https://www.googleapis.com/auth/firebase.messaging")
	if err != nil {
		return nil, fmt.Errorf("parse service account: %w", err)
	}
	ctx := context.Background()
	return &firebasePusher{
		projectID: meta.ProjectID,
		client:    cfg.Client(ctx),
		// TokenSource is safe for concurrent use; we just never store a token
		// field, the oauth transport refreshes on 401 itself.
	}, nil
}

func (f *firebasePusher) Disabled() bool { return false }

func (f *firebasePusher) Send(ctx context.Context, token string, data map[string]string) error {
	payload := map[string]any{
		"validate_only": false,
		"message": map[string]any{
			"token": token,
			"data":  data,
		},
	}
	body, err := json.Marshal(payload)
	if err != nil {
		return fmt.Errorf("marshal message: %w", err)
	}
	req, err := http.NewRequestWithContext(
		ctx,
		http.MethodPost,
		fmt.Sprintf(fcmSendPath, url.PathEscape(f.projectID)),
		bytes.NewReader(body),
	)
	if err != nil {
		return fmt.Errorf("build send request: %w", err)
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json")

	resp, err := f.client.Do(req)
	if err != nil {
		return fmt.Errorf("send push: %w", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode == http.StatusOK {
		return nil
	}

	// A non-200 means the message is gone, not retryable from here. The only
	// interesting distinction is a dead token (uninstall / rotation), which we
	// want to unsubscribe.
	var apiErr struct {
		Error struct {
			Code    int    `json:"code"`
			Message string `json:"message"`
		} `json:"error"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&apiErr); err == nil {
		message := apiErr.Error.Message
		if apiErr.Error.Code == http.StatusNotFound {
			return errTokenInvalid
		}
		switch {
		case strings.Contains(message, "UNREGISTERED"),
			strings.Contains(message, "INVALID_ARGUMENT"),
			strings.Contains(message, "UNMATCHED"):
			return errTokenInvalid
		}
		return fmt.Errorf("FCM refused the push (%d): %s", resp.StatusCode, message)
	}
	return fmt.Errorf("FCM refused the push (%d)", resp.StatusCode)
}

// pushRegisterRequest is the payload of POST /api/axo/push/register.
type pushRegisterRequest struct {
	Token    string `json:"token"`
	Platform string `json:"platform"`
}

// handlePushRegister stores the phone's FCM token against its device record.
// The kid app calls this after linking (and whenever the token refreshes), so
// a parent's action can push to the phone. A new token replaces the old one;
// one device keeps exactly one subscription.
func (s *Server) handlePushRegister(e *core.RequestEvent) error {
	device, err := s.deviceFromRequest(e)
	if err != nil {
		return err
	}

	var body pushRegisterRequest
	if err := e.BindBody(&body); err != nil {
		return e.BadRequestError(`expected {"token":"…","platform":"…"}`, nil)
	}
	token := strings.TrimSpace(body.Token)
	if token == "" || len(token) > 512 {
		return e.BadRequestError("Token is required.", nil)
	}
	platform := strings.TrimSpace(body.Platform)
	if platform != "android" && platform != "ios" {
		platform = "other"
	}

	existing, err := s.app.FindFirstRecordByFilter(
		"push_subscriptions",
		"device = {:device}",
		dbx.Params{"device": device.Id},
	)
	if err == nil {
		if existing.GetString("token") == token && existing.GetString("platform") == platform {
			return e.JSON(http.StatusOK, map[string]any{"registered": true})
		}
		existing.Set("token", token)
		existing.Set("platform", platform)
		if err := s.app.Save(existing); err != nil {
			return e.InternalServerError("could not store the push token", map[string]any{"reason": err.Error()})
		}
		return e.JSON(http.StatusOK, map[string]any{"registered": true})
	}

	collection, err := s.app.FindCollectionByNameOrId("push_subscriptions")
	if err != nil {
		return e.InternalServerError("push is not configured", nil)
	}
	record := core.NewRecord(collection)
	record.Set("device", device.Id)
	record.Set("token", token)
	record.Set("platform", platform)
	if err := s.app.Save(record); err != nil {
		return e.InternalServerError("could not store the push token", map[string]any{"reason": err.Error()})
	}
	return e.JSON(http.StatusOK, map[string]any{"registered": true})
}

// recordEvent files a parent-authored event into the child's outbox and, when
// the phone has a push subscription, fires an FCM data message for it. The
// row is the source of truth: a missed push is still collected when the child
// pulls /changes. Pushes never block the parent's request.
func (s *Server) recordEvent(deviceID, kind, title string, data map[string]any) {
	taskID, _ := data["taskId"].(string)

	// Coalesce: a parent editing a task three times in a minute is one
	// notification, not three. Only merge while the first is still waiting for
	// the phone; once acked, the next change is its own event.
	if taskID != "" {
		existing, err := s.app.FindFirstRecordByFilter(
			"push_events",
			`device = {:device} && kind = {:kind} && taskId = {:taskId} && ackedAt = ""`,
			dbx.Params{"device": deviceID, "kind": kind, "taskId": taskID},
		)
		if err == nil {
			// Keep the newest state; leave the row un-acked.
			existing.Set("title", title)
			existing.Set("data", data)
			if saveErr := s.app.Save(existing); saveErr == nil {
				s.pushTo(deviceID, existing)
			}
			return
		}
	}

	collection, err := s.app.FindCollectionByNameOrId("push_events")
	if err != nil {
		log.Printf("push_events collection missing: %v", err)
		return
	}
	record := core.NewRecord(collection)
	record.Set("device", deviceID)
	record.Set("kind", kind)
	record.Set("taskId", taskID)
	record.Set("title", title)
	record.Set("data", data)
	// ackedAt stays empty: empty means "still waiting for the phone".
	if err := s.app.Save(record); err != nil {
		log.Printf("could not record push event %s/%s: %v", deviceID, kind, err)
		return
	}
	s.pushTo(deviceID, record)
}

// eventData decodes a `push_events.data` payload. PocketBase hands JSON fields
// back as raw JSON, not a Go map, so this is the one place that turns bytes
// into the structured payload the push and the tests use.
func eventData(record *core.Record) map[string]any {
	raw := record.GetString("data")
	if raw == "" {
		return nil
	}
	var out map[string]any
	if err := json.Unmarshal([]byte(raw), &out); err != nil {
		return nil
	}
	return out
}

// pushTo sends one event row to every subscription of the device, in the
// background, and forgets tokens the phone has abandoned.
func (s *Server) pushTo(deviceID string, event *core.Record) {
	if s.pusher == nil || s.pusher.Disabled() {
		return
	}
	subs, err := s.app.FindRecordsByFilter(
		"push_subscriptions",
		"device = {:device}",
		"updated",
		0, 0,
		dbx.Params{"device": deviceID},
	)
	if err != nil || len(subs) == 0 {
		return
	}
	for _, sub := range subs {
		go s.deliver(sub, event)
	}
}

// fcmDataFromFields builds the data-only FCM payload for a push event. Every
// value must be a string (FCM rejects non-strings). `app: "axo"` is the marker
// the phone's foreground and background handlers look for before accepting a
// message, so an unrelated message on the same token never surfaces.
func fcmDataFromFields(eventID, kind, taskID string, data map[string]any) map[string]string {
	payload := map[string]string{
		"app":   "axo",
		"event": eventID,
		"kind":  kind,
	}
	if taskID != "" {
		payload["taskId"] = taskID
	}
	for key, value := range data {
		switch value := value.(type) {
		case string:
			payload[key] = value
		case float64:
			payload[key] = fmt.Sprintf("%g", value)
		case bool:
			payload[key] = fmt.Sprintf("%t", value)
		default:
			payload[key] = fmt.Sprint(value)
		}
	}
	return payload
}

func fcmData(event *core.Record) map[string]string {
	return fcmDataFromFields(
		event.Id,
		event.GetString("kind"),
		event.GetString("taskId"),
		eventData(event),
	)
}

func (s *Server) deliver(sub *core.Record, event *core.Record) {
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()

	data := fcmData(event)

	if err := s.pusher.Send(ctx, sub.GetString("token"), data); err != nil {
		switch {
		case errors.Is(err, errTokenInvalid):
			log.Printf("dropping dead push token for %s", sub.GetString("device"))
			_ = s.app.Delete(sub)
		default:
			log.Printf("push failed: %v", err)
		}
	}
}

// handleEventsApplied marks the events the kid app has shown as acked, so they
// are not handed out again. Ids of another device are ignored, so a token
// cannot probe other families' events. Mirrors the strike ack flow.
func (s *Server) handleEventsApplied(e *core.RequestEvent) error {
	device, err := s.deviceFromRequest(e)
	if err != nil {
		return err
	}

	var body strikeAckRequest
	if err := e.BindBody(&body); err != nil {
		return e.BadRequestError(`expected {"ids":["…"]}`, nil)
	}

	applied := 0
	now := time.Now().UTC()
	for _, id := range body.IDs {
		if id == "" {
			continue
		}
		record, err := s.app.FindRecordById("push_events", id)
		if err != nil || record.GetString("device") != device.Id {
			continue
		}
		if !record.GetDateTime("ackedAt").IsZero() {
			continue
		}
		record.Set("ackedAt", now)
		if err := s.app.Save(record); err != nil {
			return e.InternalServerError("could not ack the event", map[string]any{"reason": err.Error()})
		}
		applied++
	}

	return e.JSON(http.StatusOK, map[string]any{"applied": applied})
}

// parentBy returns the display name of the parent behind a request, used to
// say who gave a strike. Falls back to "parent" when the auth record is gone.
func (s *Server) parentBy(e *core.RecordRequestEvent) string {
	if e.Auth == nil {
		return "parent"
	}
	name := strings.TrimSpace(e.Auth.GetString("name"))
	if name == "" {
		name = strings.TrimSpace(e.Auth.GetString("email"))
	}
	if name == "" {
		return "parent"
	}
	return name
}

// notifyTaskCreated is the request hook for the parent app creating a task.
func (s *Server) notifyTaskCreated(e *core.RecordRequestEvent) error {
	if err := e.Next(); err != nil {
		return err
	}
	record := e.Record
	if record.GetBool("archived") {
		return nil
	}
	s.notifyTask(e.Record, EventTaskAdded)
	return nil
}

// notifyTaskUpdated covers renames and archiving from the parent app.
func (s *Server) notifyTaskUpdated(e *core.RecordRequestEvent) error {
	if err := e.Next(); err != nil {
		return err
	}
	kind := EventTaskUpdated
	if e.Record.GetBool("archived") {
		kind = EventTaskArchived
	}
	s.notifyTask(e.Record, kind)
	return nil
}

func (s *Server) notifyTask(record *core.Record, kind string) {
	if record.GetString("device") == "" || record.GetString("taskId") == "" {
		return
	}
	s.recordEvent(
		record.GetString("device"),
		kind,
		record.GetString("title"),
		map[string]any{
			"taskId":    record.GetString("taskId"),
			"taskTitle": record.GetString("title"),
			"optional":  record.GetBool("optional"),
		},
	)
}

// notifyTaskStatus fires when a parent marks a task ready or verified. Kid
// rows (`updatedBy != "parent"`) never reach a request hook anyway — the
// phone writes through /upload — but the guard keeps the intent explicit.
func (s *Server) notifyTaskStatus(e *core.RecordRequestEvent) error {
	if err := e.Next(); err != nil {
		return err
	}
	record := e.Record
	if record.GetString("updatedBy") != "parent" {
		return nil
	}
	var kind string
	switch record.GetString("status") {
	case "verified":
		kind = EventTaskVerified
	case "submitted":
		kind = EventTaskSubmitted
	default:
		return nil
	}
	if record.GetString("device") == "" || record.GetString("taskId") == "" {
		return nil
	}
	s.recordEvent(
		record.GetString("device"),
		kind,
		record.GetString("title"),
		map[string]any{
			"taskId":    record.GetString("taskId"),
			"taskTitle": record.GetString("title"),
			"day":       record.GetString("day"),
			"points":    record.GetInt("points"),
		},
	)
	return nil
}

// notifyStrike files a push event when a parent gives or forgives strikes.
func (s *Server) notifyStrike(e *core.RecordRequestEvent) error {
	if err := e.Next(); err != nil {
		return err
	}
	record := e.Record
	device := record.GetString("device")
	if device == "" {
		return nil
	}
	by := strings.TrimSpace(record.GetString("by"))
	if by == "" {
		by = s.parentBy(e)
	}
	switch record.GetString("action") {
	case "add":
		s.recordEvent(device, EventStrikeAdded, "strike by "+by, map[string]any{"by": by})
	case "clear":
		s.recordEvent(device, EventStrikeCleared, "strikes forgiven", map[string]any{"by": by})
	}
	return nil
}

// notifyPointCommand files a push event when a parent awards or retracts
// points. The signed delta rides along so the phone renders the right copy.
func (s *Server) notifyPointCommand(e *core.RecordRequestEvent) error {
	if err := e.Next(); err != nil {
		return err
	}
	record := e.Record
	device := record.GetString("device")
	if device == "" {
		return nil
	}
	by := strings.TrimSpace(record.GetString("by"))
	if by == "" {
		by = s.parentBy(e)
	}
	delta := record.GetInt("delta")
	kind := EventPointsAdded
	if delta < 0 {
		kind = EventPointsRemoved
	}
	title := record.GetString("title")
	s.recordEvent(device, kind, title, map[string]any{
		"title":  title,
		"points": delta,
		"by":     by,
	})
	return nil
}

// notifyGoalCreated tells the phone a parent added a goal.
func (s *Server) notifyGoalCreated(e *core.RecordRequestEvent) error {
	if err := e.Next(); err != nil {
		return err
	}
	record := e.Record
	if record.GetBool("archived") {
		return nil
	}
	s.notifyGoal(record, EventGoalAdded)
	return nil
}

// notifyGoalContentChanged reports whether any field the parent app edits (or
// marks redeemed) actually differs from the stored row, so a no-op save does
// not create a push event for the child.
func notifyGoalContentChanged(before, after *core.Record) bool {
	for _, key := range []string{"title", "cost", "icon", "completedOn", "archived"} {
		if strings.TrimSpace(fmt.Sprint(before.Get(key))) != strings.TrimSpace(fmt.Sprint(after.Get(key))) {
			return true
		}
	}
	return false
}

// notifyGoalUpdated covers edits, archiving and marking a goal redeemed from
// the parent app. Redeeming gets its own kind so the child's notification says
// the goal was awarded instead of just "goal changed".
func (s *Server) notifyGoalUpdated(e *core.RecordRequestEvent) error {
	before := e.Record.Original()
	wasCompleted := strings.TrimSpace(before.GetString("completedOn")) != ""
	changed := notifyGoalContentChanged(before, e.Record)
	if err := e.Next(); err != nil {
		return err
	}
	if !changed {
		return nil
	}
	kind := EventGoalUpdated
	switch {
	case e.Record.GetBool("archived"):
		kind = EventGoalArchived
	case !wasCompleted && strings.TrimSpace(e.Record.GetString("completedOn")) != "":
		kind = EventGoalRedeemed
	}
	s.notifyGoal(e.Record, kind)
	if kind == EventGoalRedeemed {
		s.queueGoalRedemptionPoints(e, e.Record)
	}
	return nil
}

// queueGoalRedemptionPoints charges the child's points for a goal a parent
// marked redeemed. Points stay phone-owned, so this writes a regular
// point_commands row; the kid app applies the delta and acks it like any other
// parent point change. goalId lets the phone skip the charge when the child
// already redeemed and paid for that goal locally.
func (s *Server) queueGoalRedemptionPoints(e *core.RecordRequestEvent, record *core.Record) {
	device := record.GetString("device")
	cost := record.GetInt("cost")
	if device == "" || cost < 1 {
		return
	}
	collection, err := s.app.FindCollectionByNameOrId("point_commands")
	if err != nil {
		log.Printf("could not queue goal redemption points: %v", err)
		return
	}
	title := strings.TrimSpace(record.GetString("title"))
	if title == "" {
		title = "Goal redeemed"
	}
	command := core.NewRecord(collection)
	command.Set("device", device)
	command.Set("delta", -cost)
	command.Set("title", title)
	command.Set("goalId", record.GetString("goalId"))
	command.Set("by", s.parentBy(e))
	if err := s.app.Save(command); err != nil {
		log.Printf("could not queue goal redemption points for %s: %v", record.Id, err)
	}
}

func (s *Server) notifyGoal(record *core.Record, kind string) {
	device := record.GetString("device")
	goalID := record.GetString("goalId")
	if device == "" || goalID == "" {
		return
	}
	s.recordEvent(device, kind, record.GetString("title"), map[string]any{
		"goalId":      goalID,
		"title":       record.GetString("title"),
		"cost":        record.GetInt("cost"),
		"icon":        record.GetString("icon"),
		"completedOn": record.GetString("completedOn"),
	})
}
