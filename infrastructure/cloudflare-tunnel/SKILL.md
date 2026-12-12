---
name: cloudflare-tunnel
description: Exposes a service that runs in Docker (a dev server, a gateway, a whole compose stack) on a public https URL through a Cloudflare tunnel, so it can be opened from a browser, a phone or a colleague's machine, or so an identity provider can redirect back to it. Runs cloudflared as a container on the service's Docker network, also when Docker is reached through a mounted socket from a dev container. Quick tunnel (no account, random trycloudflare.com URL) by default, named tunnel with a token for a stable hostname. Use when the user asks to expose, share, publish or tunnel a local service, to get a public or https URL for it, or to test a login flow (OIDC, OAuth callbacks) from outside.
argument-hint: <service or URL to expose> [--named]
---

# Expose a Docker service through a Cloudflare tunnel

**Invoke:** `/cloudflare-tunnel` when a service running in Docker needs a public https URL.

The helper `scripts/tunnel.sh` (next to this file) does the Docker part. This file says how to
choose the target, what to change in the app so it works behind the URL, and what not to expose.

## How it works

`cloudflared` runs as its own container (`cf-tunnel-<name>`) and opens an outbound connection to
Cloudflare. Nothing is opened inbound, so it works behind NAT and firewalls. It joins the target's
Docker network and reaches the service by its container or compose service name, so it does not
matter whether Docker runs locally, on a VM, or on the host behind a mounted
`/var/run/docker.sock` (the dev container case): the containers all sit on the host's Docker.

| Mode | When | URL |
|---|---|---|
| Quick tunnel (default) | Trying something, a demo, a login test | `https://<random-words>.trycloudflare.com`, new on every start |
| Named tunnel | The URL must stay the same, or the service is used for longer | Your own hostname on a Cloudflare zone, set up in the dashboard |

Quick tunnels need no account and are for testing only: no uptime promise, a limit of about 200
requests in flight, and no Server-Sent Events (streaming responses that use SSE stall; WebSockets
work). Use a named tunnel for anything beyond a test.

## Working from inside a dev container

Tested on 2026-12-12 with the dev container, a Keycloak container and an nginx gateway, exposed
through a tunnel. The dev container has the host's Docker through a mounted socket, so every
`docker run` starts a **sibling** container on the host, not a child. That changes four things:

1. **Names do not resolve on the default bridge.** The dev container, and anything started with
   plain `docker run`, sits on the default `bridge` network. It has no container name DNS (only
   user-defined and compose networks do). Use the container **IP** as the target:
   `docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' <container>`, or
   `hostname -I` inside the dev container. IPs change when a container restarts, so look them up
   again when something goes 502. A nginx config that proxies to several containers needs the IPs
   too (or put all of them on a user-defined network with `docker network create` and `connect`).
2. **A process inside the dev container is reachable at the dev container's IP.** Expose a Vite
   or `python3 -m http.server` the same way: it must listen on `0.0.0.0` (not `127.0.0.1`), and
   the tunnel target is `http://<dev-container-ip>:<port>` on network `bridge`:
   `tunnel.sh up demo http://$(hostname -I | awk '{print $1}'):8099 bridge`.
   For a one-off page: copy it to an empty directory as `index.html`, serve that directory, tunnel
   the port, and stop both afterwards.
3. **`docker run -v <path>` uses paths on the Docker host, not in the dev container.** A path such
   as `/workspaces/...` does not exist there, so the mount is empty (or Docker creates an empty
   directory). Put files in with `docker cp` after `docker create`, bake them into an image, or
   serve them from a process in the dev container instead (point 2).
4. **Published ports are on the host, not in the dev container.** `localhost:<port>` inside the dev
   container does not reach a container started with `-p`. Use the container IP and its internal
   port.

Behind a gateway that serves several things under one URL (UI at `/`, Keycloak at `/_auth`):

- The tunnel ends https at Cloudflare and speaks plain http to the origin. nginx must pass the
  original scheme on: `map $http_x_forwarded_proto $fwd_proto { default $scheme; https https; }`
  then `proxy_set_header X-Forwarded-Proto $fwd_proto;`. Without it the app thinks it is on http,
  builds `http://` callbacks and drops `Secure` cookies.
- Session cookies that hold provider tokens are split into chunks and can reach 5 KB or more.
  Raise `large_client_header_buffers 8 32k;` and `proxy_buffer_size 64k; proxy_buffers 8 64k;`, or
  the gateway answers 400 or 502 after login.
- Keycloak behind a path and a public host: `KC_HTTP_RELATIVE_PATH=/_auth`,
  `KC_HOSTNAME=https://<url>/_auth`, `KC_PROXY_HEADERS=xforwarded`. With
  `KC_HOSTNAME_BACKCHANNEL_DYNAMIC=true` the app server can reach Keycloak on the internal address
  (discovery and token calls) while the issuer in the tokens and the browser redirects stay on the
  public URL. Block `/_auth/admin`, `/_auth/realms/master`, `/_auth/metrics` and `/_auth/health`
  in the gateway so the admin console is not public.
- The realm client needs the tunnel callback and logout redirect URIs. For the eOS stack
  `EOS_CORE_UI_URL=<url>` at realm import time does it; an existing realm must be edited.
- Keep the **dev container's own env** in step: the UI process needs `BETTER_AUTH_URL=<url>` and the
  public `OIDC_ISSUER` (or the internal address with backchannel dynamic). Two copies of a server
  with different secrets accept each other's cookies as invalid; compare with
  `tr '\0' '\n' < /proc/<pid>/environ` before testing.
- A tunnel URL is new on every start. Start order: Keycloak with the new `KC_HOSTNAME` needs the URL
  first, so create the tunnel, read the URL, then (re)start Keycloak, the gateway and the UI.
  Tip: starting the tunnel before the other containers only needs the gateway's IP.

## Procedure

### 1. Find the target: service name, port, network

Expose the **single entry point** of the app (a gateway or reverse proxy) rather than each service,
so the UI, its API and the login provider share one origin and one URL.

```sh
docker compose ps                                   # service names and ports
docker inspect -f '{{range $k,$v := .NetworkSettings.Networks}}{{$k}} {{end}}' <container>
docker inspect -f '{{json .Config.ExposedPorts}}' <container>
```

The target URL uses the port **inside** the container (`http://gateway:80`), not the published
host port. A service that only listens on `127.0.0.1` inside its container cannot be reached; it
has to listen on `0.0.0.0`. For a process that runs on the Docker host itself (not in a
container) use network `host` on a Linux host, or `http://host.docker.internal:<port>` on Docker
Desktop.

### 2. Start the tunnel

```sh
<skill-dir>/scripts/tunnel.sh up <name> http://<service>:<port> <network>
# prints https://<words>.trycloudflare.com
```

`<name>` is lowercase letters, digits and dashes (`eos`, `ui-demo`). The script waits for the URL
(`TUNNEL_WAIT`, default 40 s) and prints cloudflared's log if none appears.

Other commands: `tunnel.sh url <name>` (print the URL again), `logs <name>`, `list`, `down <name>`.

### 3. Make the app work behind the URL

Opening the URL is often not enough. An app that knows its own address must be told the new one,
and services restarted (recreated, for compose) so they read it:

- **App base URL**: whatever the app uses to build absolute links, cookies and callbacks
  (`BETTER_AUTH_URL`, `NEXTAUTH_URL`, `PUBLIC_URL`, `APP_URL`, `ORIGIN`, a Vite `server.allowedHosts`
  or `preview.allowedHosts` entry for the hostname, trusted origins / CSRF lists).
- **Login provider (OIDC / OAuth)**: add `https://<url>/<callback path>` to the client's redirect
  URIs and the post-logout redirect URIs, and the origin to web origins (CORS). If the provider is
  served through the same gateway, its issuer becomes `https://<url>/<path>`: set its public
  hostname (Keycloak: `KC_HOSTNAME`, or the stack's own variable for it) and point the app's issuer
  and discovery URL at it, because tokens are checked against the issuer string exactly.
- **Proxy headers**: the app sees `X-Forwarded-Proto: https` and `X-Forwarded-Host`. Frameworks
  that build URLs from the request must trust the proxy (Keycloak `KC_PROXY_HEADERS=xforwarded`,
  Express `trust proxy`, Uvicorn `--proxy-headers --forwarded-allow-ips='*'`).
- **Secure cookies**: the tunnel URL is https, so `Secure` cookies now work; cookies set for a
  different hostname (`localhost`) are not sent.

A quick tunnel gets a **new URL on every start**, so every one of these values has to change again.
When the same app is exposed often, prefer a named tunnel, or keep the URL in one variable that all
the others are built from.

### 4. Check it from outside

```sh
curl -sS -o /dev/null -w '%{http_code}\n' https://<url>/        # expect 200 or the app's redirect
```

DNS for a fresh quick tunnel can take a few seconds; retry before concluding it failed. Then open
it in a browser and walk through the flow that was the reason for the tunnel (for a login: sign in,
land back on the app, sign out).

### 5. Take it down

```sh
<skill-dir>/scripts/tunnel.sh down <name>
```

Revert the base URL and redirect URI changes, or keep them only in a local `.env` that is not
committed. Run `tunnel.sh list` at the end of the session: nothing should be left running.

## Named tunnel

1. In the Cloudflare dashboard (Zero Trust, Networks, Tunnels) create a tunnel and copy its token.
2. Add a public hostname to it (`app.example.com`) with the service URL as Docker sees it
   (`http://gateway:80`).
3. Start it on the same network, with the token in the environment (never on the command line,
   never committed):

```sh
CLOUDFLARE_TUNNEL_TOKEN=<token> <skill-dir>/scripts/tunnel.sh up <name> http://gateway:80 <network>
```

The target URL argument is ignored for a named tunnel; the dashboard decides. Put Cloudflare
Access in front of it when the service is not meant for everyone.

## Safety

A tunnel URL is public: anyone who has it can open the service, and quick-tunnel hostnames are
logged by Cloudflare and can leak through browser history and chat.

- Expose the app's entry point only. **Never** expose a database, Redis, the Docker socket, an
  admin console (Keycloak `/admin`, Directus admin, Traefik dashboard) or a debugger.
- Assume demo accounts and default passwords are tried by strangers: change them, or keep the
  tunnel up only for the minutes of the test.
- Check with the user before exposing anything that holds real data or real credentials.
- Do not commit tunnel URLs or tokens. Do not change a production service to point at a tunnel.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `no URL after 40s` | Outbound 443 / 7844 to Cloudflare blocked, or no DNS in the container. Read `tunnel.sh logs <name>`. |
| Cloudflare error 502 / 1033 | cloudflared cannot reach the target: wrong service name, wrong port, not on the same network, or the service listens on `127.0.0.1` only. Test with `docker run --rm --network <net> curlimages/curl -sI http://<service>:<port>`. |
| Vite page says "Blocked request. This host is not allowed" | Add the tunnel hostname (or `.trycloudflare.com`) to `server.allowedHosts`. |
| Login redirects to `localhost` or `http://` | The app or the provider still uses its old base URL, or does not trust the proxy headers. See step 3. |
| `invalid redirect_uri` from the provider | The tunnel callback URL is not in the client's redirect URIs. |
| Token rejected after login, issuer mismatch | Issuer in the token differs from the configured one (`http` vs `https`, old host). Set the provider's public hostname to the tunnel URL. |
| Streaming responses hang | Quick tunnels do not carry SSE. Use a named tunnel. |
| cloudflared log: `Incoming request ended abruptly: context canceled` on `/__tsd/console-pipe/sse` | TanStack dev tools use SSE, which quick tunnels cut. Harmless for the app; ignore it or disable the devtools plugin for the demo. |
| `failed to sufficiently increase receive buffer size` in the log | UDP buffer warning of the QUIC transport. Harmless. |
| 502 from the tunnel right after a container restart | The target's IP changed on the default bridge. Look up the IP again and recreate the tunnel (or the gateway config). |
| Target works by name in compose but not from the tunnel on `bridge` | The default bridge has no name DNS. Use IPs, or put the containers on one user-defined network. |
| Container started from the dev container has an empty mounted directory | `-v` paths are host paths. Use `docker cp`, an image, or serve from the dev container. |
| Login works but the next request is 400 / 502 | Cookie chunks exceed nginx header buffers. See the gateway settings above. |
| App builds `http://` links behind the tunnel | `X-Forwarded-Proto` is lost in the gateway. Use the `map` shown above. |
| Session works on one server but not on a second copy | The copies have different `BETTER_AUTH_SECRET` (or issuer). Cookies are sealed with the secret. |
