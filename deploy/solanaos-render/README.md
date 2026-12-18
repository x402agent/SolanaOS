# SolanaOS Render preview

This Blueprint launches a small static status page and the repository's
Lean 4.36 control API behind an exact-path health proxy. It is not the
full operator console. The native service binds only to container loopback.
The only public backend route is GET /health. No API secrets, wallets,
trading, daemon, persistence, or custom DNS are included.

In Render, use this repository and branch with Blueprint path
deploy/solanaos-render/render.yaml. Review the plan before applying:
one free Docker web service and one static site, no attached resources.
Auto-deploy is off. Render can sleep or restart the free service; state is
not durable. Render's current plan and dashboard billing summary govern.

After the services go live:

1. Confirm the API URL returns a success JSON object on GET /health.
2. Expect HTTP 404 at /api/control/status and HTTP 405 from HEAD /health.
   The health probe should use GET.
3. Open the static site and paste the backend's HTTPS onrender.com root URL
   into the health checker. No credentials are needed.
4. The full frontend remains a separate rollout: protect operator access,
   audit the required HTTP/WebSocket routes, and validate staging without
   signing or a live trading backend before exposing anything else.
