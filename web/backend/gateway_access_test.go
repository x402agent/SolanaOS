package main

import (
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestGatewayHealthDoesNotExposeProtectedRoutes(t *testing.T) {
	runtime := gatewayRuntimeConfig{AuthMode: "token", Token: "test-secret"}
	handler := gatewayAccessMiddleware(runtime, http.HandlerFunc(func(writer http.ResponseWriter, request *http.Request) {
		writer.WriteHeader(http.StatusAccepted)
	}))
	for _, scenario := range []struct {
		path   string
		method string
		token  string
		status int
	}{
		{"/health", http.MethodGet, "", http.StatusOK},
		{"/health", http.MethodHead, "", http.StatusOK},
		{"/health", http.MethodPost, "", http.StatusUnauthorized},
		{"/api/status", http.MethodGet, "", http.StatusUnauthorized},
		{"/api/health", http.MethodGet, "", http.StatusUnauthorized},
		{"/api/status", http.MethodGet, "wrong", http.StatusUnauthorized},
		{"/api/status", http.MethodGet, "test-secret", http.StatusAccepted},
	} {
		t.Run(scenario.method+scenario.path+scenario.token, func(t *testing.T) {
			request := httptest.NewRequest(scenario.method, scenario.path, nil)
			if scenario.token != "" {
				request.Header.Set("Authorization", "Bearer "+scenario.token)
			}
			recorder := httptest.NewRecorder()
			handler.ServeHTTP(recorder, request)
			if recorder.Code != scenario.status {
				t.Fatalf("got %d, want %d", recorder.Code, scenario.status)
			}
		})
	}
}
