package main

import (
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"golang.org/x/net/webdav"
)

func testHandler(t *testing.T, root string, user, pass string, allow string) http.Handler {
	t.Helper()
	allowList, err := parseAllowList(allow)
	if err != nil {
		t.Fatalf("allow list parse failed: %v", err)
	}
	opt := options{root: root, prefix: "/file", user: user, pass: pass}
	handler := &webdav.Handler{
		Prefix:     "/file",
		FileSystem: webdav.Dir(root),
		LockSystem: webdav.NewMemLS(),
	}
	mux := http.NewServeMux()
	mux.Handle("/file/", handler)
	mux.Handle("/file", http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, "/file/", http.StatusMovedPermanently)
	}))
	return withIPAllow(withAuth(mux, opt.user, opt.pass), allowList)
}

func TestPropfindReturnsMultiStatus(t *testing.T) {
	root := t.TempDir()
	handler := testHandler(t, root, "", "", "")

	request := httptest.NewRequest("PROPFIND", "/file/", nil)
	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, request)

	if recorder.Code != http.StatusMultiStatus {
		t.Fatalf("PROPFIND status = %d, want 207", recorder.Code)
	}
	if !strings.Contains(recorder.Body.String(), "<D:multistatus") {
		t.Errorf("body is not multistatus: %s", recorder.Body.String())
	}
}

func TestPutGetDelete(t *testing.T) {
	root := t.TempDir()
	handler := testHandler(t, root, "", "", "")

	put := httptest.NewRequest(http.MethodPut, "/file/Catatan.txt", strings.NewReader("isi berkas"))
	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, put)
	if recorder.Code != http.StatusCreated {
		t.Fatalf("PUT status = %d, want 201", recorder.Code)
	}

	path := filepath.Join(root, "Catatan.txt")
	content, err := os.ReadFile(path)
	if err != nil {
		t.Fatalf("file not written: %v", err)
	}
	if string(content) != "isi berkas" {
		t.Errorf("content = %q, want %q", string(content), "isi berkas")
	}

	get := httptest.NewRequest(http.MethodGet, "/file/Catatan.txt", nil)
	recorder = httptest.NewRecorder()
	handler.ServeHTTP(recorder, get)
	if recorder.Code != http.StatusOK {
		t.Fatalf("GET status = %d, want 200", recorder.Code)
	}
	body, _ := io.ReadAll(recorder.Body)
	if string(body) != "isi berkas" {
		t.Errorf("GET content = %q", string(body))
	}

	del := httptest.NewRequest(http.MethodDelete, "/file/Catatan.txt", nil)
	recorder = httptest.NewRecorder()
	handler.ServeHTTP(recorder, del)
	if recorder.Code != http.StatusNoContent {
		t.Fatalf("DELETE status = %d, want 204", recorder.Code)
	}
	if _, err := os.Stat(path); !os.IsNotExist(err) {
		t.Error("file still exists after DELETE")
	}
}

func TestMkcolCreatesDirectory(t *testing.T) {
	root := t.TempDir()
	handler := testHandler(t, root, "", "", "")

	request := httptest.NewRequest("MKCOL", "/file/arsip", nil)
	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, request)
	if recorder.Code != http.StatusCreated {
		t.Fatalf("MKCOL status = %d, want 201", recorder.Code)
	}
	info, err := os.Stat(filepath.Join(root, "arsip"))
	if err != nil || !info.IsDir() {
		t.Errorf("directory not created: %v", err)
	}
}

func TestAuthRequired(t *testing.T) {
	root := t.TempDir()
	handler := testHandler(t, root, "h4ck", "rahasia", "")

	request := httptest.NewRequest("PROPFIND", "/file/", nil)
	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, request)
	if recorder.Code != http.StatusUnauthorized {
		t.Fatalf("status without credentials = %d, want 401", recorder.Code)
	}

	request = httptest.NewRequest("PROPFIND", "/file/", nil)
	request.SetBasicAuth("h4ck", "salah")
	recorder = httptest.NewRecorder()
	handler.ServeHTTP(recorder, request)
	if recorder.Code != http.StatusUnauthorized {
		t.Fatalf("status with wrong password = %d, want 401", recorder.Code)
	}

	request = httptest.NewRequest("PROPFIND", "/file/", nil)
	request.SetBasicAuth("h4ck", "rahasia")
	recorder = httptest.NewRecorder()
	handler.ServeHTTP(recorder, request)
	if recorder.Code != http.StatusMultiStatus {
		t.Fatalf("status with correct credentials = %d, want 207", recorder.Code)
	}
}

func TestIPAllowList(t *testing.T) {
	root := t.TempDir()
	handler := testHandler(t, root, "", "", "192.168.50.0/24")

	request := httptest.NewRequest("PROPFIND", "/file/", nil)
	request.RemoteAddr = "10.0.0.5:1234"
	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, request)
	if recorder.Code != http.StatusForbidden {
		t.Fatalf("status from blocked IP = %d, want 403", recorder.Code)
	}

	request = httptest.NewRequest("PROPFIND", "/file/", nil)
	request.RemoteAddr = "192.168.50.7:1234"
	recorder = httptest.NewRecorder()
	handler.ServeHTTP(recorder, request)
	if recorder.Code != http.StatusMultiStatus {
		t.Fatalf("status from allowed IP = %d, want 207", recorder.Code)
	}
}

func TestParseAllowList(t *testing.T) {
	list, err := parseAllowList("192.168.50.100, 10.0.0.0/8")
	if err != nil {
		t.Fatalf("parse failed: %v", err)
	}
	if len(list) != 2 {
		t.Fatalf("entries = %d, want 2", len(list))
	}
	if _, err := parseAllowList("bukan-ip"); err == nil {
		t.Error("invalid IP must return an error")
	}
}

func TestPathTraversalBlocked(t *testing.T) {
	root := t.TempDir()
	outside := filepath.Join(filepath.Dir(root), "rahasia.txt")
	if err := os.WriteFile(outside, []byte("rahasia"), 0o600); err != nil {
		t.Fatalf("cannot prepare file: %v", err)
	}
	defer os.Remove(outside)

	handler := testHandler(t, root, "", "", "")
	request := httptest.NewRequest(http.MethodGet, "/file/../rahasia.txt", nil)
	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, request)

	if recorder.Code == http.StatusOK && strings.Contains(recorder.Body.String(), "rahasia") {
		t.Error("path traversal leaked a file outside the root")
	}
}
