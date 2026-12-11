package main

import (
	"context"
	"fmt"
	"net/http"
	"net/http/httptest"
	"testing"
)

func good() record {
	var r record
	stopped := false
	r.BillingStop = &stopped
	r.Run.Status = "COMPLETE"
	r.Run.HasVerdict = true
	r.Properties = []property{{Name: "conservation", Status: "PROVED"}}
	return r
}
func TestEligibility(t *testing.T) {
	if !eligible(good(), []string{"conservation"}) {
		t.Fatal("expected recheck eligibility")
	}
	for _, names := range [][]string{nil, {"wrong"}, {"conservation", "conservation"}} {
		if eligible(good(), names) {
			t.Fatal("invalid manifest accepted")
		}
	}
	r := good()
	r.Run.Status = "OUT_OF_BUDGET"
	if eligible(r, []string{"conservation"}) {
		t.Fatal("partial accepted")
	}
	r = good()
	r.BillingStop = nil
	if eligible(r, []string{"conservation"}) {
		t.Fatal("missing billing state accepted")
	}
	r = good()
	r.Properties[0].Status = "REFUTED"
	if eligible(r, []string{"conservation"}) {
		t.Fatal("refuted accepted")
	}
}
func TestReadOnlyFetch(t *testing.T) {
	id := "1234567890abcdef1234567890abcdef"
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != "GET" || r.URL.Path != "/api/runs/records/"+id || r.Header.Get("Authorization") != "Bearer test-secret" {
			t.Error("wrong request")
			w.WriteHeader(400)
			return
		}
		fmt.Fprintf(w, `{"record_id":%q,"run":{"status":"COMPLETE","has_verdict":true},"billing_stop":false,"properties":[{"name":"conservation","status":"PROVED"}]}`, id)
	}))
	defer srv.Close()
	r, err := fetch(context.Background(), srv.URL, id, "test-secret")
	if err != nil || !eligible(r, []string{"conservation"}) {
		t.Fatalf("fetch failed: %v", err)
	}
}
