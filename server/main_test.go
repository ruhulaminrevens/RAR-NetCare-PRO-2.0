package main

import (
	"bytes"
	"io"
	"net/http/httptest"
	"regexp"
	"strings"
	"testing"
)

func TestEndpointContract(t *testing.T) {
	const token = "test-token-for-unit-tests-only-123"
	e := &endpoint{block: []byte("example"), token: token, transfers: make(chan struct{}, 1)}
	for _, tt := range []struct {
		name, method, target, token, encoding string
		body                                  io.Reader
		status                                int
		result                                string
	}{
		{name: "unauthorized", method: "GET", target: "/probe", status: 401},
		{name: "probe", method: "GET", target: "/probe", token: token, status: 204},
		{name: "download", method: "GET", target: "/download?bytes=10", token: token, status: 200, result: "exampleexa"},
		{name: "limit", method: "GET", target: "/download?bytes=67108865", token: token, status: 400},
		{name: "upload", method: "POST", target: "/upload", token: token, body: strings.NewReader("123"), status: 200},
		{name: "compressed upload", method: "POST", target: "/upload", token: token, body: bytes.NewBufferString("x"), encoding: "gzip", status: 415},
		{name: "bad method", method: "POST", target: "/probe", token: token, status: 405},
	} {
		t.Run(tt.name, func(t *testing.T) {
			r := httptest.NewRequest(tt.method, tt.target, tt.body)
			if tt.token != "" {
				r.Header.Set("Authorization", "Bearer "+tt.token)
			}
			if tt.encoding != "" {
				r.Header.Set("Content-Encoding", tt.encoding)
			}
			w := httptest.NewRecorder()
			e.ServeHTTP(w, r)
			if w.Code != tt.status {
				t.Fatalf("got status %d, want %d", w.Code, tt.status)
			}
			if tt.result != "" && w.Body.String() != tt.result {
				t.Fatalf("unexpected response body %q", w.Body)
			}
			if tt.name == "upload" && !regexp.MustCompile("^netcare-v1 3 [1-9][0-9]*\n$").Match(w.Body.Bytes()) {
				t.Fatalf("invalid upload acknowledgement %q", w.Body)
			}
			if w.Header().Get("Cache-Control") != "no-store" {
				t.Fatal("missing no-store header")
			}
		})
	}
	e.transfers <- struct{}{}
	r := httptest.NewRequest("GET", "/download?bytes=10", nil)
	r.Header.Set("Authorization", "Bearer "+token)
	w := httptest.NewRecorder()
	e.ServeHTTP(w, r)
	if w.Code != 503 || w.Header().Get("Retry-After") != "1" {
		t.Fatalf("invalid busy response: %d", w.Code)
	}
}
