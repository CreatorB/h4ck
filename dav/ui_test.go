package main

import (
	"bytes"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"golang.org/x/net/webdav"
)

func newUIHandlerForTest(t *testing.T, root string) *uiHandler {
	t.Helper()
	davHandler := &webdav.Handler{
		Prefix:     "/file",
		FileSystem: webdav.Dir(root),
		LockSystem: webdav.NewMemLS(),
	}
	handler, err := newUIHandler("/file", root, davHandler)
	if err != nil {
		t.Fatalf("cannot create ui handler: %v", err)
	}
	return handler
}

func TestUIDirListingShowsEntries(t *testing.T) {
	root := t.TempDir()
	if err := os.WriteFile(filepath.Join(root, "catatan.txt"), []byte("halo"), 0o600); err != nil {
		t.Fatalf("cannot create file: %v", err)
	}
	if err := os.Mkdir(filepath.Join(root, "Dokumen"), 0o755); err != nil {
		t.Fatalf("cannot create folder: %v", err)
	}
	handler := newUIHandlerForTest(t, root)

	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, httptest.NewRequest(http.MethodGet, "/file/", nil))

	if recorder.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", recorder.Code)
	}
	body := recorder.Body.String()
	if !strings.Contains(body, "catatan.txt") {
		t.Error("file name missing in listing")
	}
	if !strings.Contains(body, "Dokumen") {
		t.Error("folder name missing in listing")
	}
	if !strings.Contains(body, "Unggah berkas") {
		t.Error("upload form missing")
	}
}

func TestUIUploadCreatesFile(t *testing.T) {
	root := t.TempDir()
	handler := newUIHandlerForTest(t, root)

	body := &bytes.Buffer{}
	writer := multipart.NewWriter(body)
	writer.WriteField("action", "upload")
	writer.WriteField("token", handler.token)
	part, err := writer.CreateFormFile("file", "unggahan.txt")
	if err != nil {
		t.Fatalf("form file error: %v", err)
	}
	part.Write([]byte("isi unggah"))
	writer.Close()

	request := httptest.NewRequest(http.MethodPost, "/file/", body)
	request.Header.Set("Content-Type", writer.FormDataContentType())
	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, request)

	if recorder.Code != http.StatusSeeOther {
		t.Fatalf("status = %d, want 303", recorder.Code)
	}
	content, err := os.ReadFile(filepath.Join(root, "unggahan.txt"))
	if err != nil {
		t.Fatalf("uploaded file missing: %v", err)
	}
	if string(content) != "isi unggah" {
		t.Errorf("content = %q", string(content))
	}
}

func TestUIMkdirCreatesFolder(t *testing.T) {
	root := t.TempDir()
	handler := newUIHandlerForTest(t, root)

	form := strings.NewReader("action=mkdir&name=Baru&token=" + handler.token)
	request := httptest.NewRequest(http.MethodPost, "/file/", form)
	request.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, request)

	if recorder.Code != http.StatusSeeOther {
		t.Fatalf("status = %d, want 303", recorder.Code)
	}
	info, err := os.Stat(filepath.Join(root, "Baru"))
	if err != nil || !info.IsDir() {
		t.Errorf("folder not created: %v", err)
	}
}

func TestUIRejectsWrongToken(t *testing.T) {
	root := t.TempDir()
	handler := newUIHandlerForTest(t, root)

	form := strings.NewReader("action=mkdir&name=Baru&token=salah")
	request := httptest.NewRequest(http.MethodPost, "/file/", form)
	request.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, request)

	if recorder.Code != http.StatusForbidden {
		t.Fatalf("status = %d, want 403", recorder.Code)
	}
	if _, err := os.Stat(filepath.Join(root, "Baru")); !os.IsNotExist(err) {
		t.Error("folder created despite wrong token")
	}
}

func TestUIGetFileServesContent(t *testing.T) {
	root := t.TempDir()
	os.WriteFile(filepath.Join(root, "isi.txt"), []byte("berisi"), 0o600)
	handler := newUIHandlerForTest(t, root)

	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, httptest.NewRequest(http.MethodGet, "/file/isi.txt", nil))

	if recorder.Code != http.StatusOK {
		t.Fatalf("status = %d, want 200", recorder.Code)
	}
	if !strings.Contains(recorder.Body.String(), "berisi") {
		t.Error("file content missing")
	}
}

func TestUIDeleteRemovesFile(t *testing.T) {
	root := t.TempDir()
	os.WriteFile(filepath.Join(root, "hapus.txt"), []byte("x"), 0o600)
	handler := newUIHandlerForTest(t, root)

	request := httptest.NewRequest(http.MethodDelete, "/file/?action=delete&name=hapus.txt&token="+handler.token, nil)
	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, request)

	if recorder.Code != http.StatusSeeOther {
		t.Fatalf("status = %d, want 303", recorder.Code)
	}
	if _, err := os.Stat(filepath.Join(root, "hapus.txt")); !os.IsNotExist(err) {
		t.Error("file still exists after delete")
	}
}

func TestUIPropfindStillDelegatesToWebDAV(t *testing.T) {
	root := t.TempDir()
	handler := newUIHandlerForTest(t, root)

	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, httptest.NewRequest("PROPFIND", "/file/", nil))

	if recorder.Code != http.StatusMultiStatus {
		t.Fatalf("PROPFIND status = %d, want 207", recorder.Code)
	}
}

func TestUIPathTraversalBlocked(t *testing.T) {
	root := t.TempDir()
	handler := newUIHandlerForTest(t, root)

	recorder := httptest.NewRecorder()
	handler.ServeHTTP(recorder, httptest.NewRequest(http.MethodGet, "/file/../../etc/passwd", nil))

	if recorder.Code == http.StatusOK {
		t.Error("path traversal returned 200")
	}
	body := recorder.Body.String()
	if strings.Contains(body, "root:") {
		t.Error("path traversal leaked file content")
	}
}
