# frozen_string_literal: true

# Rack reads the RFC 7239 `Forwarded` header before `X-Forwarded-*` when it
# resolves the client IP, scheme, host and port behind a trusted proxy. The
# documented reverse proxy setups only set X-Forwarded-* and pass a `Forwarded`
# header from the client through untouched, so a client could pick the IP that
# request.ip (and every Rack::Attack throttle) sees. ActionDispatch::RemoteIp
# also raises IpSpoofAttackError when the two headers disagree, which fails the
# request in Rails::Rack::Logger. Only trust the X-Forwarded-* headers.
Rack::Request.forwarded_priority = [ :x_forwarded ]
