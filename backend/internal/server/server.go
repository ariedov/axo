// Package server exposes the Axo-specific HTTP API on top of PocketBase.
package server

import (
	"crypto/sha256"
	"encoding/hex"
	"log"
	"strings"
	"sync"
	"time"

	"github.com/pocketbase/pocketbase/apis"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tools/router"
	"github.com/pocketbase/pocketbase/tools/security"

	"github.com/ariedov/axo/backend/internal/axo"
	"github.com/ariedov/axo/backend/internal/mcp"
)

const (
	// CodeTTL is how long a QR code can be claimed.
	CodeTTL = 10 * time.Minute

	// CodeLength and CodeAlphabet keep codes short enough for a QR payload but
	// unguessable enough for a ten minute window (32^12 = 60 bits).
	CodeLength   = 12
	CodeAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

	// MaxUploadBytes caps a single export upload.
	MaxUploadBytes = 25 << 20
)

// Server holds the handlers and their configuration.
type Server struct {
	app       core.App
	publicURL string
	limiter   *limiter
	devices   sync.Map // device id -> *sync.Mutex, serialises imports
	pusher    pusher   // FCM delivery; nullPusher when credentials are unset
}

// Register wires all Axo routes.
func Register(app core.App, r *router.Router[*core.RequestEvent], publicURL, fcmCredentials string) {
	if err := RepairGoalCompletions(app); err != nil {
		log.Printf("goal completion repair skipped: %v", err)
	}
	s := &Server{
		app:       app,
		publicURL: strings.TrimRight(publicURL, "/"),
		limiter:   newLimiter(20, time.Minute),
	}
	if pusher, err := newFirebasePusher(fcmCredentials); err != nil {
		if fcmCredentials != "" {
			log.Printf("push notifications disabled: %v", err)
		}
		s.pusher = nullPusher{}
	} else {
		s.pusher = pusher
		log.Printf("push notifications enabled")
	}

	api := r.Group("/api/axo")
	api.POST("/link/new", s.handleNewLink).Bind(apis.RequireAuth("users"))
	api.POST("/link/claim", s.handleClaim)
	// A parent unlinking a child revokes the phone's token; the record and its
	// history stay in the family.
	api.POST("/link/revoke", s.handleRevokeLink).Bind(apis.RequireAuth("users"))
	api.GET("/device/me", s.handleDeviceMe)
	api.POST("/upload", s.handleUpload)
	api.POST("/import", s.handleParentImport).Bind(apis.RequireAuth("users"))
	api.GET("/changes", s.handleChanges)
	api.POST("/strikes/applied", s.handleStrikeCommandsApplied)
	api.POST("/points/applied", s.handlePointCommandsApplied)
	// The kid app registers its FCM token and acks the events it has shown;
	// both are device-token calls, like the rest of the kid contract.
	api.POST("/push/register", s.handlePushRegister)
	api.POST("/events/applied", s.handleEventsApplied)

	r.GET("/link/{code}", s.handleLinkPage)

	// The read-only MCP server for agents lives in this process, served at /mcp.
	// It authenticates the agent's Bearer access key against mcp_keys and reads
	// directly, scoped to the key's family — no separate service, no config, and
	// no write path. Registering GET/POST/OPTIONS on the exact path (rather than
	// a catch-all) keeps it unambiguous against the web SPA's `GET /{path...}`
	// wildcard that ServeWeb mounts afterwards.
	mcpHTTP := mcp.NewService(s).Handler()
	mcpMount := func(e *core.RequestEvent) error {
		mcpHTTP.ServeHTTP(e.Response, e.Request)
		return nil
	}
	r.GET("/mcp", mcpMount)
	r.POST("/mcp", mcpMount)
	r.OPTIONS("/mcp", mcpMount)

	// A parent names a child by renaming its device record; the app trims and
	// checks length, this keeps a blank name out of the database as well.
	validateDeviceName := func(e *core.RecordRequestEvent) error {
		name := strings.TrimSpace(e.Record.GetString("name"))
		if name == "" {
			return e.BadRequestError("Give the child a name.", nil)
		}
		e.Record.Set("name", name)
		return e.Next()
	}
	// A parent gives a strike with "add" or forgives with "clear"; anything else
	// would sit in the child's queue forever.
	app.OnRecordCreateRequest("strike_commands").BindFunc(func(e *core.RecordRequestEvent) error {
		action := strings.TrimSpace(e.Record.GetString("action"))
		if action != "add" && action != "clear" {
			return e.BadRequestError(`"action" must be "add" or "clear"`, nil)
		}
		e.Record.Set("action", action)
		if strings.TrimSpace(e.Record.GetString("by")) == "" && e.Auth != nil {
			name := strings.TrimSpace(e.Auth.GetString("name"))
			if name == "" {
				name = e.Auth.GetString("email")
			}
			e.Record.Set("by", name)
		}
		return e.Next()
	})

	app.OnRecordCreateRequest("devices").BindFunc(validateDeviceName)
	app.OnRecordUpdateRequest("devices").BindFunc(validateDeviceName)

	// A parent awards or retracts points with a reason; the phone applies the
	// delta, so zero changes and blank reasons are refused up front.
	app.OnRecordCreateRequest("point_commands").BindFunc(func(e *core.RecordRequestEvent) error {
		if e.Record.GetInt("delta") == 0 {
			return e.BadRequestError(`"delta" must not be zero`, nil)
		}
		title := strings.TrimSpace(e.Record.GetString("title"))
		if title == "" {
			return e.BadRequestError(`"title" must say what the points are for`, nil)
		}
		e.Record.Set("title", title)
		if strings.TrimSpace(e.Record.GetString("by")) == "" && e.Auth != nil {
			name := strings.TrimSpace(e.Auth.GetString("name"))
			if name == "" {
				name = e.Auth.GetString("email")
			}
			e.Record.Set("by", name)
		}
		return e.Next()
	})

	// Parent-written goals take ownership so a stale upload cannot rewrite or
	// archive them, the same protection tasks get through their source field.
	validateGoal := func(e *core.RecordRequestEvent) error {
		title := strings.TrimSpace(e.Record.GetString("title"))
		if title == "" {
			return e.BadRequestError("Give the goal a name.", nil)
		}
		if e.Record.GetInt("cost") < 1 {
			return e.BadRequestError("A goal must cost at least 1 point.", nil)
		}
		completedOn := strings.TrimSpace(e.Record.GetString("completedOn"))
		e.Record.Set("completedOn", completedOn)
		e.Record.Set("title", title)
		e.Record.Set("source", "parent")
		return e.Next()
	}
	app.OnRecordCreateRequest("goals").BindFunc(validateGoal)
	app.OnRecordUpdateRequest("goals").BindFunc(validateGoal)

	// Parent-authored notifications. Request hooks are the right boundary: they
	// fire only for PocketBase REST calls, which is how the parent app writes.
	// The kid's own uploads and a parent's file restores go through the custom
	// handlers and save directly, so a child's export can never notify itself.
	app.OnRecordCreateRequest("tasks").BindFunc(s.notifyTaskCreated)
	app.OnRecordUpdateRequest("tasks").BindFunc(s.notifyTaskUpdated)
	app.OnRecordCreateRequest("task_statuses").BindFunc(s.notifyTaskStatus)
	app.OnRecordUpdateRequest("task_statuses").BindFunc(s.notifyTaskStatus)
	app.OnRecordCreateRequest("strike_commands").BindFunc(s.notifyStrike)
	app.OnRecordCreateRequest("point_commands").BindFunc(s.notifyPointCommand)
	app.OnRecordCreateRequest("goals").BindFunc(s.notifyGoalCreated)
	app.OnRecordUpdateRequest("goals").BindFunc(s.notifyGoalUpdated)

	// A parent creates an MCP access key in the dashboard. Leaving `key` blank
	// auto-generates a strong random key; a provided key is hashed instead. The
	// plaintext is kept in the `key` field so it is copyable from the dashboard
	// record; the sha256 `keyHash` is what /mcp authenticates against. Editing
	// just the label or enabled flag (no new key) keeps the existing keyHash
	// rather than rotating it.
	app.OnRecordCreateRequest("mcp_keys").BindFunc(func(e *core.RecordRequestEvent) error {
		return s.hashMCPKey(e, true)
	})
	app.OnRecordUpdateRequest("mcp_keys").BindFunc(func(e *core.RecordRequestEvent) error {
		return s.hashMCPKey(e, false)
	})

	// Housekeeping: mark stale codes so the dashboard stays readable.
	app.Cron().MustAdd("axo_expire_link_codes", "*/10 * * * *", func() {
		records, err := app.FindRecordsByFilter("link_codes", "status = 'pending' && expiresAt < {:now}", "", 0, 0,
			map[string]any{"now": time.Now().UTC().Format("2006-01-02 15:04:05.000Z")})
		if err != nil {
			return
		}
		for _, record := range records {
			record.Set("status", "expired")
			_ = app.Save(record)
		}
	})
}

// baseURL prefers the configured public URL and falls back to the request host.
func (s *Server) baseURL(e *core.RequestEvent) string {
	if s.publicURL != "" {
		return s.publicURL
	}
	scheme := "http"
	if e.Request.TLS != nil {
		scheme = "https"
	}
	if proto := e.Request.Header.Get("X-Forwarded-Proto"); proto != "" {
		scheme = strings.TrimSpace(strings.Split(proto, ",")[0])
	}
	host := e.Request.Host
	if forwarded := e.Request.Header.Get("X-Forwarded-Host"); forwarded != "" {
		host = strings.TrimSpace(strings.Split(forwarded, ",")[0])
	}
	return scheme + "://" + host
}

func hashToken(token string) string {
	sum := sha256.Sum256([]byte(token))
	return hex.EncodeToString(sum[:])
}

func newDeviceToken() (plain, hash string) {
	plain = "axo_" + security.RandomString(40)
	return plain, hashToken(plain)
}

// deviceFromRequest authenticates a kid app request by its device token.
func (s *Server) deviceFromRequest(e *core.RequestEvent) (*core.Record, error) {
	token := strings.TrimSpace(e.Request.Header.Get("X-Axo-Device-Token"))
	if header := strings.TrimSpace(e.Request.Header.Get("Authorization")); header != "" {
		token = strings.TrimSpace(strings.TrimPrefix(header, "Bearer"))
	}
	if token == "" {
		return nil, e.UnauthorizedError("missing device token", nil)
	}
	device, err := s.app.FindFirstRecordByData("devices", "tokenHash", hashToken(token))
	if err != nil {
		return nil, e.UnauthorizedError("invalid device token", nil)
	}
	return device, nil
}

func newCode() string {
	return security.RandomStringWithAlphabet(CodeLength, CodeAlphabet)
}

func validCode(code string) bool {
	if len(code) != CodeLength {
		return false
	}
	for _, char := range code {
		if !strings.ContainsRune(CodeAlphabet, char) {
			return false
		}
	}
	return true
}

// lockDevice serialises imports for one device so two uploads cannot race.
func (s *Server) lockDevice(id string) func() {
	value, _ := s.devices.LoadOrStore(id, &sync.Mutex{})
	mutex := value.(*sync.Mutex)
	mutex.Lock()
	return mutex.Unlock
}

func defaultState(record *core.Record) {
	record.Set("penaltyPoints", axo.DefaultPenaltyPoints)
	record.Set("gameLimitEnabled", axo.DefaultGameLimitEnabled)
	record.Set("rewardedPlays", axo.DefaultRewardedPlays)
	record.Set("playLimitMinutes", axo.DefaultPlayLimitMinutes)
	record.Set("completionBonusEnabled", axo.DefaultCompletionBonus)
	record.Set("completionBonusPoints", axo.DefaultCompletionBonusPoints)
	record.Set("streakBonusEnabled", axo.DefaultStreakBonus)
	record.Set("streakBonusMaxPoints", axo.DefaultStreakBonusMaxPoints)
	record.Set("dayHighlightEnabled", axo.DefaultDayHighlight)
	record.Set("autoLockPreviousDaysEnabled", axo.DefaultAutoLockPreviousDays)
	record.Set("eveningReminderEnabled", axo.DefaultEveningReminder)
	record.Set("eveningReminderHour", axo.DefaultEveningReminderHour)
	record.Set("eveningReminderMinute", axo.DefaultEveningReminderMin)
	record.Set("moodNudgesEnabled", axo.DefaultMoodNudges)
	record.Set("missesYouEnabled", axo.DefaultMissesYou)
	record.Set("axoBond", axo.DefaultAxoBond)
	record.Set("axoEnergy", axo.DefaultAxoEnergy)
	record.Set("timerEnabled", true)
	record.Set("timerMusicMuted", false)
	record.Set("language", "uk")
}

// limiter is a tiny fixed-window rate limiter for unauthenticated endpoints.
type limiter struct {
	mu     sync.Mutex
	hits   map[string][]time.Time
	max    int
	window time.Duration
}

func newLimiter(max int, window time.Duration) *limiter {
	return &limiter{hits: map[string][]time.Time{}, max: max, window: window}
}

func (l *limiter) allow(key string) bool {
	now := time.Now()
	l.mu.Lock()
	defer l.mu.Unlock()
	kept := l.hits[key][:0]
	for _, at := range l.hits[key] {
		if now.Sub(at) < l.window {
			kept = append(kept, at)
		}
	}
	if len(kept) >= l.max {
		l.hits[key] = kept
		return false
	}
	l.hits[key] = append(kept, now)
	return true
}
