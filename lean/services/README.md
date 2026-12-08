# Native Lean control API

This is a native Lean 4.36 executable for the HTTP API currently implemented by
`cmd/solanaos-control-api` and `pkg/controlapi`. It does not invoke or embed the Go
service. The existing Go binary remains available as the compatibility reference.
The main daemon, gateway API and agent-wallet service are still Go programs.

## Build and run

Prerequisites: elan on PATH, a native C linker supported by Lean, and `curl` for
outbound HTTPS. The pinned toolchain is installed by elan on first build.
Python 3.10+ and Go 1.25.7 are also needed for compatibility tests.

From the repository root:

```sh
make build-control-api-lean
./build/solanaos-control-api-lean --help
./build/solanaos-control-api-lean -addr 127.0.0.1:18789
```

The server is long-running; Ctrl-C stops it. Use another terminal for requests:

```sh
curl --fail http://127.0.0.1:18789/health
curl --fail http://127.0.0.1:18789/api/control/status
```

The output is `build/solanaos-control-api-lean`. Its original Lake output is
`lean/services/.lake/build/bin/solanaos-control-api`. `-addr`, `--addr`, and their
`=value` forms are accepted. The default `:18789` matches the Go binary. Explicit
IPv4, bracketed IPv6, and `localhost` listen addresses are supported.

Alternatively, build directly in this directory:

```sh
lake build
lake exe solanaos-control-api --help
```

This project uses Lean 4.36's standard asynchronous HTTP server and mutexes. It
is a separate Lake project from the Lean 4.15 QEDGen/model package one level up;
there are no cross-version imports or Go FFI shims. The stripped Linux executable
in the validation environment was approximately 81 MiB. Size optimization is
still pending.

## API coverage

All 21 Go method/path registrations have corresponding Lean handlers:

| Methods | Paths |
|---|---|
| GET | `/health`, `/api/control/status`, `/api/control/intents` |
| GET, POST | `/api/control/threads` |
| GET | `/api/control/chat/users`, `/api/control/chat/users/{userId}/rooms` |
| POST | `/api/control/chat/direct`, `/api/control/chat/group`, `/api/control/chat/messages` |
| GET | `/api/control/chat/rooms/{chatId}/messages` |
| PUT, DELETE | `/api/control/chat/messages/{messageId}` |
| POST | `/api/control/trade/quote`, `/api/control/trade/stage` |
| POST | `/api/control/pumpfun/launch`, `/api/control/pumpfun/buy`, `/api/control/pumpfun/sell` |
| POST | `/api/control/tokenmill/market`, `/api/control/openrouter/vision` |
| GET | `/api/control/openrouter/config` |

Like the Go service, rooms, messages, threads and intents live in memory and are
lost on restart. State transitions run under one mutex; validation errors do
not commit a partial state update. Staging records an intent only. This service
has no signing or transaction-broadcast implementation.

Configuration uses the existing `OPENROUTER_API_KEY`, `OPENROUTER_MODEL` and
`OPENROUTER_GROK_MODEL` variables, including the original model defaults.
Outbound HTTPS uses a `curl` subprocess with a configuration passed through
stdin, keeping the API key out of process arguments. `OPENROUTER_ENDPOINT` and
`JUPITER_QUOTE_ENDPOINT` are additional endpoint overrides used by local tests.
No API credentials are needed for the test suite.

## Compatibility checks

From the repository root:

```sh
make test-control-api-lean
python3 lean/smoke.py --services
```

The Make target builds both binaries, compares actual HTTP responses, and runs
local provider fixtures. The smoke command also checks the existing Lean
modules, CLI, Go/Rust differential cases, proof audits and migration inventory.
It expects the Go reference binary built by the preceding Make target.

To run just the service tests from this directory:

```sh
python3 tests/control_api.py
python3 tests/upstream.py
```

Current evidence: 58 Go/Lean HTTP comparisons pass. Generated identifiers and
valid timestamps are normalized; status codes, response structure, data,
errors, alias-free route behavior and state transitions are compared. Coverage
includes all registered handlers, margin-independent trade staging, float
rounding/precision, thread and chat mutations, authorization failures, message
history filtering, HEAD, 404 and 405 behavior. Local HTTP fixtures check provider
success/failure, image validation and query escaping. A 60-request concurrent
write check verifies unique staged IDs. Tests make no paid provider calls.

These results support the tested behavior. They are not a formal proof of the
HTTP implementation or complete equivalence to Go. The separate foundational
Lean modules retain their existing kernel-checked properties.

Known compatibility limits:

- Requests are capped at 10 MiB; Go's original JSON handler has no equivalent cap.
- JSON syntax/type diagnostics and acceptance of trailing JSON differ. Unknown
  request fields are rejected by both implementations. Number spelling may
  differ while preserving the values exercised by the binary64 client tests.
- Quote amounts outside the positive signed-64-bit atomic range are rejected
  explicitly rather than using Go's out-of-range float-to-integer conversion.
- DNS names in listen addresses, other than `localhost`, are not resolved.
- Unix randomness currently comes from `/dev/urandom`; this port targets Linux
  and other Unix hosts rather than Windows.
- HTTP parser corner cases and live provider interoperability are not exhaustively
  tested. The existing deployment configuration has not been switched to Lean.
