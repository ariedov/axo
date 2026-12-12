package server_test

import (
	"net/http"
	"os"
	"path/filepath"
	"testing"

	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tests"

	"github.com/ariedov/axo/backend/internal/server"
)

// webBuild writes a minimal Flutter-web-shaped bundle and returns its dir.
func webBuild(t *testing.T) string {
	t.Helper()
	dir := t.TempDir()
	files := map[string]string{
		"index.html":                `<!DOCTYPE html><title>Axo</title><script src="/main.dart.js"></script>`,
		"main.dart.js":              "console.log('axo');",
		"manifest.json":             `{"name":"Axo"}`,
		"favicon.png":               "png",
		"assets/AssetManifest.json": `{"assets/fonts/Nunito-VariableFont_wght.ttf":[]}`,
	}
	for name, body := range files {
		full := filepath.Join(dir, filepath.FromSlash(name))
		if err := os.MkdirAll(filepath.Dir(full), 0o755); err != nil {
			t.Fatalf("mkdir: %v", err)
		}
		if err := os.WriteFile(full, []byte(body), 0o644); err != nil {
			t.Fatalf("write %s: %v", name, err)
		}
	}
	return dir
}

// The parent app is served from the same origin as the API: the bundle answers
// at /, deep links fall back to index.html, real assets keep their bytes, and
// none of it shadows /api.
func TestWebAppIsServedAtTheRoot(t *testing.T) {
	f := newFixture(t)
	web := webBuild(t)

	// Register the bundle on the fixture app's router, exactly as main.go does
	// (after the API routes).
	f.app.OnServe().BindFunc(func(e *core.ServeEvent) error {
		server.ServeWeb(e.Router, web)
		return e.Next()
	})

	scenarios := []tests.ApiScenario{
		{
			Name:            "the app answers at the root",
			Method:          http.MethodGet,
			URL:             "/",
			ExpectedStatus:  200,
			ExpectedContent: []string{`<title>Axo</title>`},
		},
		{
			Name:            "index.html is reachable directly",
			Method:          http.MethodGet,
			URL:             "/index.html",
			ExpectedStatus:  301,
			ExpectedContent: []string{},
		},
		{
			Name:            "a deep link falls back to the app shell",
			Method:          http.MethodGet,
			URL:             "/children/dev1",
			ExpectedStatus:  200,
			ExpectedContent: []string{`<title>Axo</title>`},
		},
		{
			Name:            "hashed assets keep their own bytes",
			Method:          http.MethodGet,
			URL:             "/main.dart.js",
			ExpectedStatus:  200,
			ExpectedContent: []string{`console.log('axo');`},
		},
		{
			Name:            "nested assets are served",
			Method:          http.MethodGet,
			URL:             "/assets/AssetManifest.json",
			ExpectedStatus:  200,
			ExpectedContent: []string{`Nunito-VariableFont_wght.ttf`},
		},
		{
			Name:               "a missing asset is a 404, not the app shell",
			Method:             http.MethodGet,
			URL:                "/main.deadbeef.js",
			ExpectedStatus:     404,
			NotExpectedContent: []string{`<title>Axo</title>`},
		},
		{
			Name:            "the API still answers on the same origin",
			Method:          http.MethodGet,
			URL:             "/api/health",
			ExpectedStatus:  200,
			ExpectedContent: []string{`"code":200`},
		},
		{
			Name:               "an unknown API path stays a JSON 404, not the app shell",
			Method:             http.MethodGet,
			URL:                "/api/axo/nothing-here",
			ExpectedStatus:     404,
			ExpectedContent:    []string{`"status":404`},
			NotExpectedContent: []string{`<title>Axo</title>`},
		},
	}
	for _, scenario := range scenarios {
		scenario.TestAppFactory = func(t testing.TB) *tests.TestApp { return f.app }
		scenario.DisableTestAppCleanup = true
		t.Run(scenario.Name, scenario.Test)
	}
}

// Without a build the backend must stay a plain API server rather than claim
// the root route and 404 everything.
func TestNoWebBuildLeavesTheRootAlone(t *testing.T) {
	f := newFixture(t)
	f.app.OnServe().BindFunc(func(e *core.ServeEvent) error {
		server.ServeWeb(e.Router, t.TempDir())
		return e.Next()
	})

	scenario := tests.ApiScenario{
		Name:                  "no build, no root route",
		Method:                http.MethodGet,
		URL:                   "/",
		ExpectedStatus:        404,
		ExpectedContent:       []string{`"status":404`},
		TestAppFactory:        func(t testing.TB) *tests.TestApp { return f.app },
		DisableTestAppCleanup: true,
	}
	scenario.Test(t)
}
