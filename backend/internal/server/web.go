package server

import (
	"log"
	"os"
	"path"
	"path/filepath"
	"strings"

	"github.com/pocketbase/pocketbase/apis"
	"github.com/pocketbase/pocketbase/core"
	"github.com/pocketbase/pocketbase/tools/router"
)

// ServeWeb puts the parent app's Flutter web build at the site root, so the app
// and the API share one origin: no CORS, no second host, and a relative /api
// works from the browser.
//
// The build is a single-page app, so a path with no file behind it falls back
// to index.html (apis.Static with indexFallback). Requests that look like a
// file — they carry an extension — are left alone and 404 honestly instead of
// returning HTML under a .js name.
//
// A missing dir is not an error: the backend then serves the API alone, which
// is what the tests and a dev build want.
func ServeWeb(r *router.Router[*core.RequestEvent], dir string) {
	if dir == "" {
		return
	}
	index, err := os.Stat(filepath.Join(dir, "index.html"))
	if err != nil || index.IsDir() {
		log.Printf("axo: no web app in %q, serving the API only", dir)
		return
	}

	fsys := os.DirFS(dir)
	shell := apis.Static(fsys, true)
	asset := apis.Static(fsys, false)
	r.GET("/{path...}", func(e *core.RequestEvent) error {
		urlPath := e.Request.URL.Path

		// /api belongs to the server: an unknown endpoint must stay a JSON 404
		// rather than turn into the app shell, or a typo would look like a
		// successful request to the app.
		if urlPath == "/api" || strings.HasPrefix(urlPath, "/api/") {
			return e.NotFoundError("The requested resource wasn't found.", nil)
		}

		// Flutter keeps stable file names across releases (main.dart.js,
		// flutter_bootstrap.js), so a browser that cached them would run last
		// deploy's app. Make them revalidate; only fonts and images, which
		// rarely change, get to sit in the cache.
		if ext := path.Ext(strings.TrimSuffix(urlPath, "/")); ext != "" {
			switch ext {
			case ".ttf", ".otf", ".woff", ".woff2", ".png", ".jpg", ".jpeg",
				".svg", ".ico", ".webp":
				e.Response.Header().Set("Cache-Control", "public, max-age=86400")
			default:
				e.Response.Header().Set("Cache-Control", "no-cache")
			}
			// A path with an extension is a file request: serve the real bytes
			// or 404, never the HTML shell under a .js or .wasm name.
			return asset(e)
		}
		e.Response.Header().Set("Cache-Control", "no-cache")
		return shell(e)
	})
}
