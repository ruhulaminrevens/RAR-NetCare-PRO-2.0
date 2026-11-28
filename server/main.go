package main

import (
	"context"
	"crypto/rand"
	"crypto/subtle"
	"crypto/tls"
	"errors"
	"flag"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"os"
	"os/signal"
	"strconv"
	"strings"
	"syscall"
	"time"
)

const (
	maxPayload = 64 << 20
	blockSize  = 64 << 10
)

type endpoint struct {
	block     []byte
	token     string
	transfers chan struct{}
	demo      bool
}

func (e *endpoint) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	if !e.demo && subtle.ConstantTimeCompare(
		[]byte(r.Header.Get("Authorization")), []byte("Bearer "+e.token),
	) != 1 {
		w.Header().Set("WWW-Authenticate", "Bearer")
		http.Error(w, "Unauthorized", http.StatusUnauthorized)
		return
	}
	switch r.URL.Path {
	case "/probe":
		if r.Method != http.MethodGet {
			methodError(w, http.MethodGet)
			return
		}
		w.WriteHeader(http.StatusNoContent)
	case "/download", "/upload":
		select {
		case e.transfers <- struct{}{}:
			defer func() { <-e.transfers }()
		default:
			w.Header().Set("Retry-After", "1")
			http.Error(w, "Endpoint busy", http.StatusServiceUnavailable)
			return
		}
		if r.URL.Path == "/download" {
			e.download(w, r)
		} else {
			e.upload(w, r)
		}
	default:
		http.NotFound(w, r)
	}
}

func methodError(w http.ResponseWriter, method string) {
	w.Header().Set("Allow", method)
	http.Error(w, "Method not allowed", http.StatusMethodNotAllowed)
}

func (e *endpoint) download(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		methodError(w, http.MethodGet)
		return
	}
	values := r.URL.Query()["bytes"]
	if len(values) != 1 {
		http.Error(w, "One byte count is required", http.StatusBadRequest)
		return
	}
	size, err := strconv.ParseUint(values[0], 10, 32)
	if err != nil || size == 0 || size > maxPayload {
		http.Error(w, "Invalid byte count", http.StatusBadRequest)
		return
	}
	w.Header().Set("Content-Length", strconv.FormatUint(size, 10))
	w.Header().Set("Content-Type", "application/octet-stream")
	for remaining := int(size); remaining > 0; {
		n := min(remaining, len(e.block))
		if _, err := w.Write(e.block[:n]); err != nil {
			return
		}
		remaining -= n
		if e.demo && !pace(r.Context(), n) {
			return
		}
	}
}

func (e *endpoint) upload(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		methodError(w, http.MethodPost)
		return
	}
	if r.ContentLength < 1 || r.ContentLength > maxPayload || len(r.TransferEncoding) != 0 {
		http.Error(w, "Invalid content length", http.StatusBadRequest)
		return
	}
	if encoding := r.Header.Get("Content-Encoding"); encoding != "" && encoding != "identity" {
		http.Error(w, "Unsupported content encoding", http.StatusUnsupportedMediaType)
		return
	}
	body := http.MaxBytesReader(w, r.Body, maxPayload)
	defer body.Close()
	buffer := make([]byte, blockSize)
	start := time.Now()
	var received int64
	for received < r.ContentLength {
		n, err := io.ReadFull(body, buffer[:min(int(r.ContentLength-received), blockSize)])
		if err != nil {
			http.Error(w, "Incomplete payload", http.StatusBadRequest)
			return
		}
		received += int64(n)
		if e.demo && !pace(r.Context(), n) {
			return
		}
	}
	elapsed := max(int64(1), time.Since(start).Microseconds())
	w.Header().Set("Content-Type", "text/plain; charset=utf-8")
	fmt.Fprintf(w, "netcare-v1 %d %d\n", received, elapsed)
}

func pace(ctx context.Context, bytes int) bool {
	timer := time.NewTimer(time.Duration(bytes) * time.Second / (2 << 20))
	defer timer.Stop()
	select {
	case <-ctx.Done():
		return false
	case <-timer.C:
		return true
	}
}

func validToken(token string) bool {
	const alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~+/="
	if len(token) < 32 || len(token) > 256 {
		return false
	}
	for _, character := range token {
		if !strings.ContainsRune(alphabet, character) {
			return false
		}
	}
	return true
}

func main() {
	demo := flag.Bool("demo", false, "serve a paced HTTP demo on loopback")
	addr := flag.String("listen", "127.0.0.1:8787", "listen address")
	cert := flag.String("cert", "", "TLS certificate chain file")
	key := flag.String("key", "", "TLS private key file")
	flag.Parse()
	token := os.Getenv("NETCARE_ENDPOINT_TOKEN")
	if *demo {
		host, _, err := net.SplitHostPort(*addr)
		ip := net.ParseIP(host)
		if err != nil || ip == nil || !ip.IsLoopback() {
			log.Fatal("Demo mode requires an explicit loopback IP address")
		}
	} else if *cert == "" || *key == "" || !validToken(token) {
		log.Fatal("HTTPS mode requires a certificate, private key and a 32–256 character NETCARE_ENDPOINT_TOKEN")
	}

	block := make([]byte, blockSize)
	if _, err := rand.Read(block); err != nil {
		log.Fatal(err)
	}
	handler := &endpoint{block: block, token: token, demo: *demo, transfers: make(chan struct{}, 4)}
	server := &http.Server{
		Addr:              *addr,
		Handler:           handler,
		ReadHeaderTimeout: 3 * time.Second,
		ReadTimeout:       30 * time.Second,
		WriteTimeout:      32 * time.Second,
		IdleTimeout:       10 * time.Second,
		MaxHeaderBytes:    8 << 10,
		TLSConfig:         &tls.Config{MinVersion: tls.VersionTLS12},
	}
	ctx, cancel := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer cancel()
	shutdownDone := make(chan struct{})
	go func() {
		defer close(shutdownDone)
		<-ctx.Done()
		shutdownCtx, finish := context.WithTimeout(context.Background(), 3*time.Second)
		defer finish()
		if server.Shutdown(shutdownCtx) != nil {
			server.Close()
		}
	}()

	listener, err := net.Listen("tcp", *addr)
	if err != nil {
		log.Fatal(err)
	}
	if *demo {
		log.Printf("Paced demo at http://%s", listener.Addr())
		err = server.Serve(listener)
	} else {
		log.Printf("HTTPS measurement endpoint listening on %s", listener.Addr())
		err = server.ServeTLS(listener, *cert, *key)
	}
	if errors.Is(err, http.ErrServerClosed) {
		<-shutdownDone
	} else if err != nil {
		log.Fatal(err)
	}
}
