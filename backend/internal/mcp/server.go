// Package mcp implements the read-only Axo MCP server. It runs inside the
// backend (served at /mcp) and lets an agent inspect a family's current and
// past progress. Agents authenticate with a per-family access key as a Bearer
// token; the backend resolves the key to a family and scopes every read to it.
// There is no write path: every tool is a read, and the provider only ever
// queries.
package mcp

import (
	"context"
	"errors"
	"net/http"
	"regexp"
	"strings"

	"github.com/mark3labs/mcp-go/mcp"
	"github.com/mark3labs/mcp-go/server"
)

// Version reported by the MCP server.
const Version = "0.1.0"

// Session is what the auth middleware resolves from an agent's access key: the
// family its reads are scoped to, plus a label for tool output.
type Session struct {
	Family string
	Label  string
}

// Provider is what the backend supplies to the MCP server: key authentication
// and family-scoped reads. Keeping it an interface keeps the MCP protocol layer
// independent of PocketBase.
type Provider interface {
	// Authenticate validates a family access key and returns its session, or
	// an error if the key is unknown or disabled.
	Authenticate(ctx context.Context, key string) (Session, error)
	// ListDevices returns the family's child devices.
	ListDevices(ctx context.Context, session Session) ([]map[string]any, error)
	// List returns one child's rows for a whitelisted collection, scoped to
	// the session's family.
	List(ctx context.Context, session Session, collection, deviceID, filter, sort string) ([]map[string]any, error)
}

// Service wires the provider into the MCP server and its authentication layer.
type Service struct {
	provider Provider
}

// NewService builds the read-only Axo MCP service.
func NewService(provider Provider) *Service {
	return &Service{provider: provider}
}

// Handler returns the authenticated Streamable HTTP handler for the MCP
// endpoint. It is mounted at /mcp; every request must carry a family access key
// as Authorization: Bearer <key> (or ?access_token=<key>).
func (svc *Service) Handler() http.Handler {
	ms := server.NewMCPServer("axo-mcp", Version,
		server.WithInstructions(
			"Read-only Axo progress for your family. Every result is scoped to the "+
				"family bound to the access key in use. There is no write capability: "+
				"changes to the child's data are made only in the parent app."),
	)
	svc.register(ms)

	s := server.NewStreamableHTTPServer(ms,
		server.WithStateful(true),
		server.WithStreamableHTTPCORS(server.WithCORSAllowedOrigins("*"),
			server.WithCORSAllowedMethods("GET", "POST", "OPTIONS"),
			server.WithCORSAllowedHeaders("Content-Type", "Authorization", "Mcp-Session-Id")),
	)
	return svc.auth(s)
}

type sessionKey struct{}

// auth resolves the agent's access key to a family session before the MCP layer
// sees the request, and pins it onto the request context so every tool call in
// the session is scoped to it.
func (svc *Service) auth(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		key := strings.TrimSpace(strings.TrimPrefix(r.Header.Get("Authorization"), "Bearer"))
		if key == "" {
			key = strings.TrimSpace(r.URL.Query().Get("access_token"))
		}
		sess, err := svc.provider.Authenticate(r.Context(), key)
		if err != nil {
			http.Error(w, `{"error":"unauthorized"}`, http.StatusUnauthorized)
			return
		}
		next.ServeHTTP(w, r.WithContext(context.WithValue(r.Context(), sessionKey{}, sess)))
	})
}

// session returns the family session bound to the current request's key.
func sessionFrom(ctx context.Context) (Session, error) {
	sess, ok := ctx.Value(sessionKey{}).(Session)
	if !ok || sess.Family == "" {
		return Session{}, errors.New("internal: request has no family session")
	}
	return sess, nil
}

// Input guards keep values that flow into filter expressions to the narrow,
// safe set they legitimately have.
var (
	reID   = regexp.MustCompile(`^[A-Za-z0-9]+$`)
	reDate = regexp.MustCompile(`^[0-9]{4}-[0-9]{2}-[0-9]{2}$`)
)

// requireChild checks a child id argument is present and safe. Child ids come
// from list_children and are PocketBase record ids, so the allowed set is
// deliberately narrow; it also keeps the value safe inside a filter expression.
func requireChild(args map[string]any) (string, error) {
	id := strings.TrimSpace(strArg(args, "child_id"))
	if id == "" {
		return "", errors.New("child_id is required (a device id from list_children)")
	}
	if !reID.MatchString(id) {
		return "", errors.New("child_id is not a valid device id")
	}
	return id, nil
}

// dateArg returns a YYYY-MM-DD argument, validated so it is safe inside a
// filter expression. Empty means "no bound".
func dateArg(args map[string]any, name string) (string, error) {
	v := strings.TrimSpace(strArg(args, name))
	if v == "" {
		return "", nil
	}
	if !reDate.MatchString(v) {
		return "", errors.New(name + " must be YYYY-MM-DD")
	}
	return v, nil
}

func strArg(args map[string]any, name string) string {
	if v, ok := args[name]; ok {
		if s, ok := v.(string); ok {
			return strings.TrimSpace(s)
		}
	}
	return ""
}

// tool registers one read-only tool.
func (svc *Service) tool(ms *server.MCPServer, name, desc string, opts []mcp.ToolOption, h server.ToolHandlerFunc) {
	opts = append([]mcp.ToolOption{mcp.WithDescription(desc)}, opts...)
	ms.AddTool(mcp.NewTool(name, opts...), h)
}

func (svc *Service) register(ms *server.MCPServer) {
	childArg := func(desc string) mcp.ToolOption {
		return mcp.WithString("child_id", mcp.Description(desc), mcp.Required())
	}
	fromArg := mcp.WithString("from", mcp.Description("Start of range, YYYY-MM-DD (inclusive). Omit for no lower bound."))
	toArg := mcp.WithString("to", mcp.Description("End of range, YYYY-MM-DD (inclusive). Omit for no upper bound."))

	svc.tool(ms, "list_children", "List every child device in this family, with their device id (use it as child_id), platform and last upload time.",
		nil, svc.handleListChildren)

	svc.tool(ms, "get_child_state", "Current state of one child: points, strikes, streak/game/completion preferences, Axo bond and energy, games played, lifetime points earned and timer minutes.",
		[]mcp.ToolOption{childArg("The child's device id, from list_children.")},
		svc.handleChildState)

	svc.tool(ms, "get_day_history", "Per-day completion history for one child (day, completed/total counts, bonus, highlight note, locked). Newest first; optionally bounded by from/to.",
		[]mcp.ToolOption{childArg("The child's device id, from list_children."), fromArg, toArg},
		svc.handleDayHistory)

	svc.tool(ms, "get_day_details", "Task-by-task status for one child on one calendar day (status, title, points, icon, who last changed it). Use for today's current progress or a past day.",
		[]mcp.ToolOption{childArg("The child's device id, from list_children."),
			mcp.WithString("day", mcp.Description("Calendar day, YYYY-MM-DD."), mcp.Required())},
		svc.handleDayDetails)

	svc.tool(ms, "list_tasks", "The child's current task definitions (title, points, icon, optional, todayOnly, weekdays), excluding archived ones.",
		[]mcp.ToolOption{childArg("The child's device id, from list_children.")},
		svc.handleListTasks)

	svc.tool(ms, "get_goal_history", "The child's goals and rewards (title, cost, icon, completedOn, archived).",
		[]mcp.ToolOption{childArg("The child's device id, from list_children.")},
		svc.handleGoals)

	svc.tool(ms, "get_game_plays", "Games the child played (gameId and when), newest first; optionally bounded by from/to.",
		[]mcp.ToolOption{childArg("The child's device id, from list_children."), fromArg, toArg},
		svc.handleGamePlays)

	svc.tool(ms, "get_timer_sessions", "The child's focus/study timer sessions (reason, target/elapsed millis, status, started and ended), newest first; optionally bounded by from/to.",
		[]mcp.ToolOption{childArg("The child's device id, from list_children."), fromArg, toArg},
		svc.handleTimers)

	svc.tool(ms, "get_badges", "Badges the child has earned (badge id and the day it was earned).",
		[]mcp.ToolOption{childArg("The child's device id, from list_children.")},
		svc.handleBadges)

	svc.tool(ms, "get_strike_history", "Strike and forgiveness commands for one child (add/clear, who, when, whether the phone applied it), newest first.",
		[]mcp.ToolOption{childArg("The child's device id, from list_children.")},
		svc.handleStrikes)
}

func result(err error) (*mcp.CallToolResult, error) {
	return mcp.NewToolResultError(err.Error()), nil
}

func (svc *Service) handleListChildren(ctx context.Context, req mcp.CallToolRequest) (*mcp.CallToolResult, error) {
	sess, err := sessionFrom(ctx)
	if err != nil {
		return result(err)
	}
	items, err := svc.provider.ListDevices(ctx, sess)
	if err != nil {
		return result(err)
	}
	out := make([]map[string]any, 0, len(items))
	for _, it := range items {
		out = append(out, map[string]any{
			"id":           it["id"],
			"name":         it["name"],
			"platform":     it["platform"],
			"appVersion":   it["appVersion"],
			"linkedAt":     it["linkedAt"],
			"unlinkedAt":   it["unlinkedAt"],
			"lastUploadAt": it["lastUploadAt"],
		})
	}
	return mcp.NewToolResultJSON(map[string]any{"family": sess.Label, "children": out})
}

func (svc *Service) handleChildState(ctx context.Context, req mcp.CallToolRequest) (*mcp.CallToolResult, error) {
	sess, err := sessionFrom(ctx)
	if err != nil {
		return result(err)
	}
	child, err := requireChild(req.GetArguments())
	if err != nil {
		return result(err)
	}
	items, err := svc.provider.List(ctx, sess, "device_state", child, "", "")
	if err != nil {
		return result(err)
	}
	if len(items) == 0 {
		return mcp.NewToolResultJSON(map[string]any{"child_id": child, "state": nil})
	}
	return mcp.NewToolResultJSON(map[string]any{"child_id": child, "state": items[0]})
}

func (svc *Service) handleDayHistory(ctx context.Context, req mcp.CallToolRequest) (*mcp.CallToolResult, error) {
	sess, err := sessionFrom(ctx)
	if err != nil {
		return result(err)
	}
	child, err := requireChild(req.GetArguments())
	if err != nil {
		return result(err)
	}
	from, err := dateArg(req.GetArguments(), "from")
	if err != nil {
		return result(err)
	}
	to, err := dateArg(req.GetArguments(), "to")
	if err != nil {
		return result(err)
	}
	filter := dayRange("day", from, to)
	items, err := svc.provider.List(ctx, sess, "days", child, filter, "-day")
	if err != nil {
		return result(err)
	}
	return mcp.NewToolResultJSON(map[string]any{"child_id": child, "days": items})
}

func (svc *Service) handleDayDetails(ctx context.Context, req mcp.CallToolRequest) (*mcp.CallToolResult, error) {
	sess, err := sessionFrom(ctx)
	if err != nil {
		return result(err)
	}
	child, err := requireChild(req.GetArguments())
	if err != nil {
		return result(err)
	}
	day, err := dateArg(req.GetArguments(), "day")
	if err != nil {
		return result(err)
	}
	if day == "" {
		return result(errors.New("day is required (YYYY-MM-DD)"))
	}
	items, err := svc.provider.List(ctx, sess, "task_statuses", child, "day = "+q(day), "taskId")
	if err != nil {
		return result(err)
	}
	return mcp.NewToolResultJSON(map[string]any{"child_id": child, "day": day, "tasks": items})
}

func (svc *Service) handleListTasks(ctx context.Context, req mcp.CallToolRequest) (*mcp.CallToolResult, error) {
	sess, err := sessionFrom(ctx)
	if err != nil {
		return result(err)
	}
	child, err := requireChild(req.GetArguments())
	if err != nil {
		return result(err)
	}
	items, err := svc.provider.List(ctx, sess, "tasks", child, "archived = false", "created")
	if err != nil {
		return result(err)
	}
	return mcp.NewToolResultJSON(map[string]any{"child_id": child, "tasks": items})
}

func (svc *Service) handleGoals(ctx context.Context, req mcp.CallToolRequest) (*mcp.CallToolResult, error) {
	sess, err := sessionFrom(ctx)
	if err != nil {
		return result(err)
	}
	child, err := requireChild(req.GetArguments())
	if err != nil {
		return result(err)
	}
	items, err := svc.provider.List(ctx, sess, "goals", child, "", "completedOn")
	if err != nil {
		return result(err)
	}
	return mcp.NewToolResultJSON(map[string]any{"child_id": child, "goals": items})
}

func (svc *Service) handleGamePlays(ctx context.Context, req mcp.CallToolRequest) (*mcp.CallToolResult, error) {
	sess, err := sessionFrom(ctx)
	if err != nil {
		return result(err)
	}
	child, err := requireChild(req.GetArguments())
	if err != nil {
		return result(err)
	}
	from, err := dateArg(req.GetArguments(), "from")
	if err != nil {
		return result(err)
	}
	to, err := dateArg(req.GetArguments(), "to")
	if err != nil {
		return result(err)
	}
	items, err := svc.provider.List(ctx, sess, "game_plays", child, dayRange("at", from, to), "-at")
	if err != nil {
		return result(err)
	}
	return mcp.NewToolResultJSON(map[string]any{"child_id": child, "plays": items})
}

func (svc *Service) handleTimers(ctx context.Context, req mcp.CallToolRequest) (*mcp.CallToolResult, error) {
	sess, err := sessionFrom(ctx)
	if err != nil {
		return result(err)
	}
	child, err := requireChild(req.GetArguments())
	if err != nil {
		return result(err)
	}
	from, err := dateArg(req.GetArguments(), "from")
	if err != nil {
		return result(err)
	}
	to, err := dateArg(req.GetArguments(), "to")
	if err != nil {
		return result(err)
	}
	items, err := svc.provider.List(ctx, sess, "timer_sessions", child, dayRange("startedAt", from, to), "-created")
	if err != nil {
		return result(err)
	}
	return mcp.NewToolResultJSON(map[string]any{"child_id": child, "timers": items})
}

func (svc *Service) handleBadges(ctx context.Context, req mcp.CallToolRequest) (*mcp.CallToolResult, error) {
	sess, err := sessionFrom(ctx)
	if err != nil {
		return result(err)
	}
	child, err := requireChild(req.GetArguments())
	if err != nil {
		return result(err)
	}
	items, err := svc.provider.List(ctx, sess, "badges", child, "", "earnedOn")
	if err != nil {
		return result(err)
	}
	return mcp.NewToolResultJSON(map[string]any{"child_id": child, "badges": items})
}

func (svc *Service) handleStrikes(ctx context.Context, req mcp.CallToolRequest) (*mcp.CallToolResult, error) {
	sess, err := sessionFrom(ctx)
	if err != nil {
		return result(err)
	}
	child, err := requireChild(req.GetArguments())
	if err != nil {
		return result(err)
	}
	items, err := svc.provider.List(ctx, sess, "strike_commands", child, "", "-created")
	if err != nil {
		return result(err)
	}
	return mcp.NewToolResultJSON(map[string]any{"child_id": child, "strikes": items})
}

// filter helpers build PocketBase filter expressions. Values are quoted so
// dates and free text are safe; the provider scopes them to the family.

func q(s string) string { return `"` + s + `"` }

// dayRange yields `field >= "from" && field <= "to"` for optional YYYY-MM-DD
// bounds, comparing lexically the way PocketBase treats text dates.
func dayRange(field, from, to string) string {
	var parts []string
	if from != "" {
		parts = append(parts, field+" >= "+q(from))
	}
	if to != "" {
		parts = append(parts, field+" <= "+q(to))
	}
	return strings.Join(parts, " && ")
}
