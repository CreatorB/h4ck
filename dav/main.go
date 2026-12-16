package main

import (
	"crypto/subtle"
	"flag"
	"fmt"
	"log"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	"golang.org/x/net/webdav"
)

type options struct {
	addr    string
	root    string
	prefix  string
	user    string
	pass    string
	allowIP string
}

func parseAllowList(raw string) ([]net.IPNet, error) {
	list := []net.IPNet{}
	for _, item := range strings.Split(raw, ",") {
		item = strings.TrimSpace(item)
		if item == "" {
			continue
		}
		if !strings.Contains(item, "/") {
			ip := net.ParseIP(item)
			if ip == nil {
				return nil, fmt.Errorf("IP tidak valid: %s", item)
			}
			bits := 32
			if ip.To4() == nil {
				bits = 128
			}
			list = append(list, net.IPNet{IP: ip, Mask: net.CIDRMask(bits, bits)})
			continue
		}
		_, network, err := net.ParseCIDR(item)
		if err != nil {
			return nil, fmt.Errorf("CIDR tidak valid: %s", item)
		}
		list = append(list, *network)
	}
	return list, nil
}

func ipAllowed(remote string, allow []net.IPNet) bool {
	if len(allow) == 0 {
		return true
	}
	host, _, err := net.SplitHostPort(remote)
	if err != nil {
		host = remote
	}
	ip := net.ParseIP(host)
	if ip == nil {
		return false
	}
	for _, network := range allow {
		if network.Contains(ip) {
			return true
		}
	}
	return false
}

func withAuth(next http.Handler, user, pass string) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if user == "" {
			next.ServeHTTP(w, r)
			return
		}
		givenUser, givenPass, ok := r.BasicAuth()
		if !ok {
			w.Header().Set("WWW-Authenticate", `Basic realm="h4ck-webdav"`)
			http.Error(w, "perlu login", http.StatusUnauthorized)
			return
		}
		userOk := subtle.ConstantTimeCompare([]byte(givenUser), []byte(user)) == 1
		passOk := subtle.ConstantTimeCompare([]byte(givenPass), []byte(pass)) == 1
		if !userOk || !passOk {
			w.Header().Set("WWW-Authenticate", `Basic realm="h4ck-webdav"`)
			http.Error(w, "user atau sandi salah", http.StatusUnauthorized)
			return
		}
		next.ServeHTTP(w, r)
	})
}

func withIPAllow(next http.Handler, allow []net.IPNet) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if !ipAllowed(r.RemoteAddr, allow) {
			http.Error(w, "alamat ini tidak diizinkan", http.StatusForbidden)
			return
		}
		next.ServeHTTP(w, r)
	})
}

func buildHandler(opt options) (http.Handler, error) {
	allow, err := parseAllowList(opt.allowIP)
	if err != nil {
		return nil, err
	}
	prefix := "/" + strings.Trim(opt.prefix, "/")

	handler := &webdav.Handler{
		Prefix:     prefix,
		FileSystem: webdav.Dir(opt.root),
		LockSystem: webdav.NewMemLS(),
		Logger: func(r *http.Request, err error) {
			if err != nil {
				log.Printf("%s %s: %v", r.Method, r.URL.Path, err)
			}
		},
	}

	ui, err := newUIHandler(prefix, opt.root, handler)
	if err != nil {
		return nil, err
	}

	mux := http.NewServeMux()
	mux.Handle(prefix+"/", ui)
	mux.Handle(prefix, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, prefix+"/", http.StatusMovedPermanently)
	}))

	return withIPAllow(withAuth(mux, opt.user, opt.pass), allow), nil
}

func main() {
	var opt options

	flag.StringVar(&opt.addr, "addr", "127.0.0.1:8891", "alamat listen")
	flag.StringVar(&opt.root, "root", ".", "folder yang dibagikan")
	flag.StringVar(&opt.prefix, "prefix", "file", "awalan URL tanpa garis miring depan")
	flag.StringVar(&opt.user, "user", "", "user Basic Auth (kosong = tanpa login)")
	flag.StringVar(&opt.pass, "pass", "", "sandi Basic Auth")
	flag.StringVar(&opt.allowIP, "allow-ip", "", "daftar IP/CIDR yang boleh mengakses, dipisah koma")
	flag.Parse()

	absolute, err := filepath.Abs(opt.root)
	if err != nil {
		log.Fatalf("root tidak bisa dibaca: %v", err)
	}
	info, err := os.Stat(absolute)
	if err != nil || !info.IsDir() {
		log.Fatalf("root bukan folder yang bisa dibaca: %s", absolute)
	}
	opt.root = absolute

	handler, err := buildHandler(opt)
	if err != nil {
		log.Fatalf("konfigurasi salah: %v", err)
	}

	server := &http.Server{
		Addr:              opt.addr,
		Handler:           handler,
		ReadHeaderTimeout: 15 * time.Second,
		ReadTimeout:       120 * time.Second,
		WriteTimeout:      120 * time.Second,
		IdleTimeout:       120 * time.Second,
	}

	log.Printf("h4ck webdav listen pada %s", opt.addr)
	log.Printf("folder   : %s", opt.root)
	log.Printf("url      : http://%s%s/", opt.addr, "/"+strings.Trim(opt.prefix, "/"))
	if opt.user != "" {
		log.Printf("login    : user %s", opt.user)
	} else {
		log.Printf("login    : tanpa autentikasi")
	}

	if err := server.ListenAndServe(); err != nil {
		log.Fatal(err)
	}
}
