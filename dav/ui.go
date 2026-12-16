package main

import (
	"crypto/rand"
	"embed"
	"encoding/hex"
	"fmt"
	"html/template"
	"net/http"
	"os"
	"path"
	"path/filepath"
	"sort"
	"strings"
)

//go:embed ui.html
var uiFS embed.FS

type uiCrumb struct {
	Name string
	Link string
	Last bool
}

type uiEntry struct {
	Name      string
	Link      string
	QueryName string
	Size      string
	Modified  string
	Dir       bool
}

type uiData struct {
	Title     string
	Crumbs    []uiCrumb
	Entries   []uiEntry
	Parent    string
	ActionURL string
	Token     string
}

type uiHandler struct {
	prefix string
	root   string
	token  string
	dav    http.Handler
	tmpl   *template.Template
}

func newUIHandler(prefix string, root string, dav http.Handler) (*uiHandler, error) {
	tmpl, err := template.ParseFS(uiFS, "ui.html")
	if err != nil {
		return nil, err
	}
	raw := make([]byte, 16)
	if _, err := rand.Read(raw); err != nil {
		return nil, err
	}
	return &uiHandler{
		prefix: prefix,
		root:   root,
		token:  hex.EncodeToString(raw),
		dav:    dav,
		tmpl:   tmpl,
	}, nil
}

func (h *uiHandler) resolve(urlPath string) (string, string) {
	rel := strings.TrimPrefix(urlPath, h.prefix)
	rel = strings.TrimPrefix(rel, "/")
	clean := path.Clean("/" + rel)
	clean = strings.TrimPrefix(clean, "/")
	return clean, filepath.Join(h.root, filepath.FromSlash(clean))
}

func humanSize(size int64) string {
	switch {
	case size < 1024:
		return fmt.Sprintf("%d B", size)
	case size < 1024*1024:
		return fmt.Sprintf("%.1f KB", float64(size)/1024)
	case size < 1024*1024*1024:
		return fmt.Sprintf("%.1f MB", float64(size)/(1024*1024))
	default:
		return fmt.Sprintf("%.1f GB", float64(size)/(1024*1024*1024))
	}
}

func (h *uiHandler) crumbs(rel string) []uiCrumb {
	crumbs := []uiCrumb{{Name: "h4ck", Link: h.prefix + "/"}}
	if rel == "" {
		crumbs[0].Last = true
		return crumbs
	}
	parts := strings.Split(rel, "/")
	accumulated := h.prefix
	for i, part := range parts {
		accumulated = accumulated + "/" + part
		crumb := uiCrumb{Name: part, Link: accumulated}
		if i == len(parts)-1 {
			crumb.Last = true
		}
		crumbs = append(crumbs, crumb)
	}
	return crumbs
}

func (h *uiHandler) renderDir(w http.ResponseWriter, r *http.Request, rel string, full string) {
	dir, err := os.Open(full)
	if err != nil {
		http.Error(w, "folder tidak bisa dibuka", http.StatusNotFound)
		return
	}
	defer dir.Close()

	items, err := dir.ReadDir(-1)
	if err != nil {
		http.Error(w, "folder tidak bisa dibaca", http.StatusInternalServerError)
		return
	}

	entries := []uiEntry{}
	for _, item := range items {
		if strings.HasPrefix(item.Name(), ".") {
			continue
		}
		info, err := item.Info()
		if err != nil {
			continue
		}
		link := h.prefix + "/" + path.Join(rel, item.Name())
		if item.IsDir() {
			link += "/"
		}
		size := humanSize(info.Size())
		if item.IsDir() {
			size = "-"
		}
		entries = append(entries, uiEntry{
			Name:      item.Name(),
			Link:      link,
			QueryName: item.Name(),
			Size:      size,
			Modified:  info.ModTime().Format("02-01-2006 15:04"),
			Dir:       item.IsDir(),
		})
	}
	sort.Slice(entries, func(i, j int) bool {
		if entries[i].Dir != entries[j].Dir {
			return entries[i].Dir
		}
		return strings.ToLower(entries[i].Name) < strings.ToLower(entries[j].Name)
	})

	data := uiData{
		Title:     "h4ck WebDAV - " + filepath.Base(h.root),
		Crumbs:    h.crumbs(rel),
		Entries:   entries,
		ActionURL: h.prefix + "/" + path.Join(rel, ""),
		Token:     h.token,
	}
	if rel != "" {
		parent := path.Dir(rel)
		if parent == "." {
			parent = ""
		}
		data.Parent = h.prefix + "/" + parent
		if !strings.HasSuffix(data.Parent, "/") {
			data.Parent += "/"
		}
	}

	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	if err := h.tmpl.ExecuteTemplate(w, "listing", data); err != nil {
		http.Error(w, "halaman gagal dirender", http.StatusInternalServerError)
	}
}

func (h *uiHandler) handlePost(w http.ResponseWriter, r *http.Request) {
	if r.FormValue("token") != h.token {
		http.Error(w, "token tidak valid, muat ulang halaman", http.StatusForbidden)
		return
	}
	rel, full := h.resolve(r.URL.Path)
	action := r.FormValue("action")

	switch action {
	case "upload":
		file, header, err := r.FormFile("file")
		if err != nil {
			http.Error(w, "berkas tidak terbaca", http.StatusBadRequest)
			return
		}
		defer file.Close()
		name := filepath.Base(header.Filename)
		if name == "" || name == "." || name == ".." {
			http.Error(w, "nama berkas tidak valid", http.StatusBadRequest)
			return
		}
		target := filepath.Join(full, name)
		out, err := os.Create(target)
		if err != nil {
			http.Error(w, "berkas tidak bisa dibuat: "+err.Error(), http.StatusInternalServerError)
			return
		}
		defer out.Close()
		if _, err := out.ReadFrom(file); err != nil {
			http.Error(w, "berkas gagal ditulis", http.StatusInternalServerError)
			return
		}
	case "mkdir":
		name := filepath.Base(r.FormValue("name"))
		if name == "" || name == "." || name == ".." {
			http.Error(w, "nama folder tidak valid", http.StatusBadRequest)
			return
		}
		if err := os.Mkdir(filepath.Join(full, name), 0o755); err != nil {
			http.Error(w, "folder gagal dibuat: "+err.Error(), http.StatusInternalServerError)
			return
		}
	default:
		http.Error(w, "aksi tidak dikenal", http.StatusBadRequest)
		return
	}

	target := h.prefix + "/" + path.Join(rel, "")
	http.Redirect(w, r, target, http.StatusSeeOther)
}

func (h *uiHandler) handleDelete(w http.ResponseWriter, r *http.Request) {
	if r.URL.Query().Get("token") != h.token {
		http.Error(w, "token tidak valid, muat ulang halaman", http.StatusForbidden)
		return
	}
	rel, _ := h.resolve(r.URL.Path)
	name := filepath.Base(r.URL.Query().Get("name"))
	if name == "" || name == "." || name == ".." {
		http.Error(w, "nama tidak valid", http.StatusBadRequest)
		return
	}
	target := filepath.Join(h.root, filepath.FromSlash(rel), name)
	if err := os.RemoveAll(target); err != nil {
		http.Error(w, "gagal menghapus: "+err.Error(), http.StatusInternalServerError)
		return
	}
	redirect := h.prefix + "/" + path.Join(rel, "")
	http.Redirect(w, r, redirect, http.StatusSeeOther)
}

func (h *uiHandler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	switch r.Method {
	case http.MethodGet, http.MethodHead:
		rel, full := h.resolve(r.URL.Path)
		info, err := os.Stat(full)
		if err == nil && info.IsDir() {
			h.renderDir(w, r, rel, full)
			return
		}
		if err == nil {
			if r.URL.Query().Get("download") == "1" {
				w.Header().Set("Content-Disposition", "attachment; filename=\""+filepath.Base(full)+"\"")
			}
			http.ServeFile(w, r, full)
			return
		}
		http.NotFound(w, r)
	case http.MethodPost:
		h.handlePost(w, r)
	default:
		if r.Method == http.MethodDelete && r.URL.Query().Get("action") == "delete" {
			h.handleDelete(w, r)
			return
		}
		h.dav.ServeHTTP(w, r)
	}
}
