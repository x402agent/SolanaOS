// research-evidence reads Aristotle records without submitting jobs or authorizing execution.
package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"regexp"
	"strings"
	"time"
)

type property struct {
	Name   string `json:"name"`
	Status string `json:"status"`
}
type record struct {
	RecordID string `json:"record_id"`
	Run      struct {
		Status     string `json:"status"`
		HasVerdict bool   `json:"has_verdict"`
	} `json:"run"`
	BillingStop *bool      `json:"billing_stop"`
	Properties  []property `json:"properties"`
}

func eligible(r record, required []string) bool {
	if r.Run.Status != "COMPLETE" || !r.Run.HasVerdict || r.BillingStop == nil || *r.BillingStop || len(required) == 0 || len(r.Properties) != len(required) {
		return false
	}
	expected := map[string]bool{}
	for _, n := range required {
		if strings.TrimSpace(n) == "" || expected[n] {
			return false
		}
		expected[n] = true
	}
	for _, p := range r.Properties {
		if p.Status != "PROVED" || !expected[p.Name] {
			return false
		}
		delete(expected, p.Name)
	}
	return len(expected) == 0
}

var recordID = regexp.MustCompile(`^[a-f0-9]{32}$`)

func fetch(ctx context.Context, base, id, secret string) (record, error) {
	var r record
	if !recordID.MatchString(id) {
		return r, errors.New("invalid record ID")
	}
	u, err := url.Parse(base)
	if err != nil || u.Host == "" || u.User != nil || u.RawQuery != "" || u.Fragment != "" || (u.Path != "" && u.Path != "/") {
		return r, errors.New("invalid Aristotle origin")
	}
	if u.Scheme != "https" && !(u.Scheme == "http" && (u.Hostname() == "127.0.0.1" || u.Hostname() == "::1" || u.Hostname() == "localhost")) {
		return r, errors.New("HTTPS required except for loopback")
	}
	if secret == "" {
		return r, errors.New("ARISTOTLE_SERVICE_SECRET required")
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, strings.TrimRight(base, "/")+"/api/runs/records/"+id, nil)
	if err != nil {
		return r, err
	}
	req.Header.Set("Authorization", "Bearer "+secret)
	client := &http.Client{Timeout: 15 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	res, err := client.Do(req)
	if err != nil {
		return r, errors.New("Aristotle request failed")
	}
	defer res.Body.Close()
	if res.StatusCode != 200 {
		return r, fmt.Errorf("Aristotle returned HTTP %d", res.StatusCode)
	}
	const limit = 2 << 20
	body, err := io.ReadAll(io.LimitReader(res.Body, limit+1))
	if err != nil || len(body) > limit {
		return r, errors.New("invalid response size")
	}
	if err = json.Unmarshal(body, &r); err != nil || r.RecordID != id {
		return r, errors.New("invalid or mismatched record")
	}
	return r, nil
}

func main() {
	base := flag.String("url", os.Getenv("ARISTOTLE_URL"), "trusted Aristotle API origin")
	id := flag.String("record", "", "Aristotle record ID")
	names := flag.String("required", "", "comma-separated reviewed property names")
	flag.Parse()
	r, err := fetch(context.Background(), *base, *id, os.Getenv("ARISTOTLE_SERVICE_SECRET"))
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	ok := eligible(r, strings.Split(*names, ","))
	result := map[string]any{"record_id": r.RecordID, "run_status": r.Run.Status, "eligible_for_independent_recheck": ok, "promotion_authorized": false}
	if err := json.NewEncoder(os.Stdout).Encode(result); err != nil {
		os.Exit(1)
	}
	if !ok {
		os.Exit(2)
	}
}
