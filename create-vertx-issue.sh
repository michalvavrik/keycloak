#!/usr/bin/env bash
# Creates the eclipse-vertx/vert.x bug report about HTTP/1.0 keep-alive responses without Content-Length.
set -euo pipefail

gh issue create \
  --repo eclipse-vertx/vert.x \
  --title "HTTP/1.0 client that asks for keep-alive hangs on a response without Content-Length" \
  --body-file - <<'EOF'
### Version

4.5.36 and 5.2.3

### Context

An HTTP/1.0 client sends `Connection: keep-alive`. The handler does not know the size of the response up front, so it calls `setChunked(true)`, writes the body with `write()` and finishes with `end()`. HTTP/1.0 has no chunked encoding, so Vert.x sends the body without `Content-Length`. It still answers with `Connection: keep-alive` and keeps the connection open after the last byte.

An HTTP/1.0 client finds the end of a body in one of two ways. It counts the bytes announced in `Content-Length`, or it waits until the server closes the connection. Here it gets neither, so it receives the whole body and then waits for more until it times out. I expected the client to get the body and know that the response is complete.

HTTP/1.0 with keep-alive still happens in production. F5 BIG-IP for example adds `Connection: Keep-Alive` to the HTTP/1.0 requests it forwards when it pools backend connections with OneConnect ([K7208](https://my.f5.com/manage/s/article/K7208)). Keycloak users hit this behind load balancers that send such requests. Keycloak streams large JSON responses this way, and those requests hang until the load balancer gives up.

Reproduced on Linux with Java 21.

### Steps to reproduce

1. Start a server with this handler

```java
vertx.createHttpServer()
  .requestHandler(req -> {
    HttpServerResponse response = req.response();
    response.setChunked(true);
    response.write("hello ");
    response.end("world\n");
  })
  .listen(8080);
```

2. Send an HTTP/1.0 request that asks for keep-alive

```
curl --http1.0 -H "Connection: keep-alive" --max-time 5 -sS -D - http://localhost:8080/
```

3. curl prints the whole body and then times out because the connection stays open

```
HTTP/1.0 200 OK
connection: keep-alive

hello world
curl: (28) Operation timed out after 5002 milliseconds with 12 bytes received
```

Without `Connection: keep-alive`, or with HTTP/1.1, the same request returns at once.
EOF
