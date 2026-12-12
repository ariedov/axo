package server

import (
	"fmt"
	"html"
	"net/http"
	"strings"
	"time"

	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tools/types"
)

type newLinkResponse struct {
	ID        string `json:"id"`
	Code      string `json:"code"`
	URL       string `json:"url"`
	ExpiresAt string `json:"expiresAt"`
}

func (s *Server) handleNewLink(e *core.RequestEvent) error {
	if e.Auth == nil {
		return e.UnauthorizedError("sign in first", nil)
	}
	// Codes carry the family, so any parent of that family can show one and the
	// device lands in the same family whoever scanned it.
	familyID := e.Auth.GetString("family")
	if familyID == "" {
		return e.ForbiddenError("this account is not in a family yet", nil)
	}
	collection, err := s.app.FindCollectionByNameOrId("link_codes")
	if err != nil {
		return err
	}

	var record *core.Record
	for attempt := 0; attempt < 5; attempt++ {
		candidate := newCode()
		if _, err := s.app.FindFirstRecordByData("link_codes", "code", candidate); err == nil {
			continue
		}
		record = core.NewRecord(collection)
		record.Set("user", e.Auth.Id)
		record.Set("family", familyID)
		record.Set("code", candidate)
		record.Set("status", "pending")
		record.Set("expiresAt", types.NowDateTime().Add(CodeTTL))
		if err := s.app.Save(record); err == nil {
			break
		}
		record = nil
	}
	if record == nil {
		return e.InternalServerError("could not create a link code", nil)
	}

	return e.JSON(http.StatusOK, newLinkResponse{
		ID:        record.Id,
		Code:      record.GetString("code"),
		URL:       s.baseURL(e) + "/link/" + record.GetString("code"),
		ExpiresAt: record.GetDateTime("expiresAt").Time().UTC().Format(time.RFC3339),
	})
}

type claimRequest struct {
	Code       string `json:"code"`
	Name       string `json:"name"`
	Platform   string `json:"platform"`
	AppVersion string `json:"appVersion"`
}

type claimResponse struct {
	DeviceID   string `json:"deviceId"`
	DeviceName string `json:"deviceName"`
	Token      string `json:"token"`
	Server     string `json:"server"`
}

func (s *Server) handleClaim(e *core.RequestEvent) error {
	if !s.limiter.allow(e.RemoteIP()) {
		return e.TooManyRequestsError("too many attempts, wait a minute", nil)
	}

	var payload claimRequest
	if err := e.BindBody(&payload); err != nil {
		return e.BadRequestError("invalid JSON body", nil)
	}
	code := strings.ToUpper(strings.TrimSpace(payload.Code))
	if !validCode(code) {
		return e.NotFoundError("link code not found or already used", nil)
	}

	codeRecord, err := s.app.FindFirstRecordByData("link_codes", "code", code)
	if err != nil {
		return e.NotFoundError("link code not found or already used", nil)
	}
	if codeRecord.GetString("status") != "pending" {
		return e.NotFoundError("link code not found or already used", nil)
	}
	if codeRecord.GetString("family") == "" {
		return e.NotFoundError("link code not found or already used", nil)
	}
	if time.Now().After(codeRecord.GetDateTime("expiresAt").Time()) {
		codeRecord.Set("status", "expired")
		_ = s.app.Save(codeRecord)
		return e.NotFoundError("link code expired, show a new one", nil)
	}

	devices, err := s.app.FindCollectionByNameOrId("devices")
	if err != nil {
		return err
	}
	states, err := s.app.FindCollectionByNameOrId("device_state")
	if err != nil {
		return err
	}

	name := strings.TrimSpace(payload.Name)
	if name == "" {
		name = "Axo"
	}
	platform := strings.ToLower(strings.TrimSpace(payload.Platform))
	switch platform {
	case "android", "ios", "web":
	default:
		platform = "other"
	}

	plain, hash := newDeviceToken()
	device := core.NewRecord(devices)
	device.Set("user", codeRecord.GetString("user"))
	device.Set("family", codeRecord.GetString("family"))
	device.Set("name", name)
	device.Set("platform", platform)
	device.Set("appVersion", strings.TrimSpace(payload.AppVersion))
	device.Set("linkedAt", types.NowDateTime())
	device.Set("tokenHash", hash)

	err = s.app.RunInTransaction(func(tx core.App) error {
		if err := tx.Save(device); err != nil {
			return err
		}
		state := core.NewRecord(states)
		state.Set("device", device.Id)
		defaultState(state)
		if err := tx.Save(state); err != nil {
			return err
		}
		codeRecord.Set("status", "claimed")
		codeRecord.Set("device", device.Id)
		return tx.Save(codeRecord)
	})
	if err != nil {
		return e.InternalServerError("could not link the device", nil)
	}

	return e.JSON(http.StatusOK, claimResponse{
		DeviceID:   device.Id,
		DeviceName: device.GetString("name"),
		Token:      plain,
		Server:     s.baseURL(e),
	})
}

func (s *Server) handleDeviceMe(e *core.RequestEvent) error {
	device, err := s.deviceFromRequest(e)
	if err != nil {
		return err
	}
	state, _ := s.app.FindFirstRecordByData("device_state", "device", device.Id)
	response := map[string]any{"device": device.PublicExport()}
	if state != nil {
		response["state"] = state.PublicExport()
	}
	return e.JSON(http.StatusOK, response)
}

// handleLinkPage is what a phone camera opens: it bounces the browser into the
// kid app with the Axo custom scheme, carrying the code and server address.
func (s *Server) handleLinkPage(e *core.RequestEvent) error {
	code := strings.ToUpper(strings.TrimSpace(e.Request.PathValue("code")))
	if !validCode(code) {
		return e.HTML(http.StatusNotFound, linkPage("Link not found", "Ask the parent app for a fresh QR code.", ""))
	}
	record, err := s.app.FindFirstRecordByData("link_codes", "code", code)
	if err != nil || record.GetString("status") != "pending" || time.Now().After(record.GetDateTime("expiresAt").Time()) {
		return e.HTML(http.StatusGone, linkPage("Link expired", "This QR code is no longer valid. Ask the parent app for a new one.", ""))
	}

	server := s.baseURL(e)
	target := fmt.Sprintf("axo://connect?code=%s&server=%s", code, urlEncode(server))
	page := linkPage(
		"Connect Axo",
		"Opening the Axo app on this phone…",
		target,
	)
	return e.HTML(http.StatusOK, page)
}

func linkPage(title, message, target string) string {
	button := ""
	script := ""
	if target != "" {
		button = fmt.Sprintf(`<a class="button" href="%s">Open Axo</a>`, html.EscapeString(target))
		script = fmt.Sprintf(`<script>location.replace(%q);</script>`, target)
	}
	return fmt.Sprintf(`<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>%s</title>
<style>
body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#FDF3F4;color:#3D2C2E;font-family:system-ui,-apple-system,Segoe UI,sans-serif}
.card{max-width:22rem;padding:2rem;text-align:center}
h1{font-size:1.4rem;margin:0 0 .6rem}
p{color:#7A6064;line-height:1.5}
.button{display:inline-block;margin-top:1.2rem;padding:.8rem 1.4rem;border-radius:999px;background:#F9AFBB;color:#3D2C2E;text-decoration:none;font-weight:600}
</style>
</head>
<body><div class="card"><h1>%s</h1><p>%s</p>%s</div>%s</body>
</html>`, html.EscapeString(title), html.EscapeString(title), html.EscapeString(message), button, script)
}

func urlEncode(value string) string {
	replacer := strings.NewReplacer(
		"%", "%25", " ", "%20", "&", "%26", "=", "%3D", "?", "%3F", "#", "%23", "+", "%2B",
	)
	return replacer.Replace(value)
}
