# Portable stream contract

3F.2: loopback only. `platform/transport` has no FFI. Its default `Unsupported` layer fails
before resolution. Only `tools/transport` may depend on `platform/transport_macos`.
Neither browser executable links the provider. The approved `blocks.m` file bridges Darwin
blocks and retained OS objects. HTTP, URL and site decisions stay outside the bridge.

## Reproduce on macOS

Run `blood --frozen run transport_tests.main` with OpenSSL 4 on PATH. The Blood test driver
creates a mode-0700 temporary directory under `out`, generates a synthetic issuer and leaf,
starts `openssl s_server` on 127.0.0.1, reaps it and removes the directory. OpenSSL serves
only as a test peer. `Mac` rejects the issuer with `Failure.Certificate`. The server's stdout
contains zero decrypted application bytes. The test-only `Fixture` layer supplies the issuer
to one pending `SecTrust` evaluation at a time, keeping the array and leaf references alive
through evaluation. No Keychain writes. The same server setup then sees `client data\n` (12
bytes), and the client sees `server data\n`, TLS 1.3, `local.test`, `http/1.1` and clean end.
The driver also checks a reserved non-loopback literal leaves the native start count unchanged.

The first lifecycle run found two retained mailboxes. After removing strong mailbox captures,
one run measured 14,928 / 15,024 / 15,072 / 15,104 / 15,120 / 15,136 / 15,152 / 15,152 KiB
RSS (`ps -o rss=` at 25-cycle intervals). Each of 200 cycles drained to zero live mailboxes.
100 stopped at a pending certificate verification and 100 closed with I/O submitted.
The driver allows 2 MiB of RSS drift from cycle 25 for allocator and OS cache variation.
This bounded run cannot exclude small leaks. A separate late poll timed out and drained.

## Live HTTPS matrix

`tools/transport/issuance.blood` creates independent issuers for intermediate tests.
`matrix.blood` sends a GET through `network.Exchange` for every positive control and tries
the same operation for each refusal. The server's decrypted stdout is counted even on error.
Each repaired control must receive the full request and return 200 with the exact body `ok`.
The fixture resolver maps `.test` names to 127.0.0.1 without DNS.

| Changed input | Observed here | Repaired control |
| --- | --- | --- |
| Expired, future | Certificate, 0 B | Valid today |
| Wrong SAN, CN only | Certificate, 0 B | DNS SAN `local.test` |
| IP as DNS | Certificate, 0 B | IP SAN 127.0.0.1 |
| Wildcard at apex, two labels deep, partial label | Certificate, 0 B | One whole label |
| Missing EKU, client only | Certificate, 0 B | serverAuth |
| Unknown root, self-signed, damaged signature | Certificate, 0 B | Test root signature |
| Missing issuer, CA false, excluded name | Certificate, 0 B | Same leaf, repaired chain |
| RSA 1024, SHA-1 | Certificate, 0 B | RSA 2048, SHA-256 |
| TLS 1.0, 1.1 | Handshake, 0 B | TLS 1.2 |
| TLS 1.2 AES128-SHA | Handshake, 0 B | ECDHE-RSA-AES128-GCM-SHA256 |
| ALPN h2 only | Handshake, 0 B | http/1.1 |
| Kill before GET without close_notify | End, 0 B; OS gap | Graceful End |

Apple's defaults accepted AES128-SHA (93 bytes); `configure` explicitly offers only TLS 1.3
and ECDHE AEAD suites for TLS 1.2. No additional public-root behavior is inferred from the
private-root cases. Both the killed peer with stdin EOF ignored and the graceful control
delivered a final context with no error. The bridge cannot certify a close alert from that
event. Following HTTPWG 4e84bd7a RFC 9112 §§8, 9.8, the client therefore treats **any**
HTTPS EOF before explicit message completion as `Truncated`, even for a gracefully closed
close-delimited body. Plain HTTP retains close delimiting.

## Response and lifetime checks

The test peer serves `/index.html` from a directory containing only a framed HTML response.
`network.fetch` owns one linear exchange. It polls on every iteration, sleeps 1 ms only on
WouldBlock, and cancels on failure or exhaustion (two seconds or 65,536 iterations).
The silent peer checks that a complete request arrived and the synchronous call timed out
without external polling. The incremental interface requires the owner to advance or cancel.
There is no preemption inside a synchronous OS call.

The live driver checks fixed and chunked truncation, missing final chunk, a repaired chunked
message, 128-field and 8,192-byte line limits, and fixed and cumulative chunk declarations
over 2 MiB. It also kills a peer after close-delimited body data reaches the decoder.
Cancellation covers open, pending verification, submitted write, queued receive, partial
status, fields, fixed body, chunk, trailers and completion before consumption.
After the original 200 transport cycles, 200 HTTP exchanges alternate 100 successful GETs,
50 hostname refusals and 50 verification cancellations. Each drains before the next starts.
Build with `blood --frozen build transport_tests.main -o out/transport-tests`, then run
`leaks -q --atExit -- ./out/transport-tests`.

## HTTP adapter

Use `needs { transport.Backend }` and install one provider at the service root. Call
`transport.open(host, port, secure, alpn)` with the canonical ASCII identity, nonzero `u16`
port and a comma-separated ALPN offer (empty for none). Bind `defer transport.close(move stream)` on
success. `poll(mut stream)` yields `Plain` or `Secure(Peer)` with TLS version, negotiated
ALPN (possibly absent) and certificate summary. The HTTP layer checks protocol suitability.
`write(mut stream, bytes)` accepts the whole chunk or none; `read(mut stream, maximum)`
returns owned `Bytes` or transport `End`. Both call the ready gate. `half_close(mut stream)`
finishes writes. `cancel(mut stream)` is idempotent and leaves close to the sole owner.

Retry `Busy` after a wakeup; it grants no additional credit. Requests outside 1–65,536 bytes
fail with `Limit`. Backend failures other than `Busy` latch and abort. `Truncated` differs
from clean EOF; a secure stream requires authenticated closure (RFC 8446 §6.1). Never replay
a failed secure request as plaintext. No raw OS error is exposed; keep any diagnostic opaque
and local to its provider.

Resolution may use only a bounded local map or numeric parsing while offline. No external DNS.
The interface checks the complete result before start: 1–16 answers, all IPv4 127/8 or IPv6
::1 (RFC 1122 §3.2.1.3, RFC 4291 §2.5.3). It pins the first numeric address. Reject overflow
at the resolver, never truncate. Never re-resolve the verification name. Refuse start if
proxy routing or ancillary traffic cannot be constrained to loopback.

## Native ownership and cancellation

The Blood service thread owns the linear stream, including its token and ready state.
The serial dispatch queue owns 32 slots. The bridge always constructs a numeric 127.0.0.1
endpoint and requires `nw_interface_type_loopback`. Only local names and numeric address
parsing reach the resolver. `bt_start` checks capacity before allocation; failure uses the
same stop routine. Creation currently has no fallible step after `nw_connection_create`
succeeds. The counter drops in the ARC object's deallocator.

Callbacks carry a non-reused token. A dead or mismatched generation drops late data, and
a late verification receives `false`. Pending verification completions are detached before
invocation; normal evaluation and cancellation serialize on the same queue. `bt_pending`
returns a retained reference. `bt_poll` consumes that reference via `CFBridgingRelease` before
any token check, including stale calls. The test layer separately releases its extra reference
with `defer`. Synchronous evaluation runs on the worker outside the queue. The configurable
handshake deadline is checked **only on poll** while pending. A late result cancels the
connection; a stalled evaluator cannot be preempted. An owner that stops polling must close.

Each receive admits one bounded chunk; each send copies its input before returning. No Blood
borrow survives a call. Close stops input and detaches trust, then marks the slot released.
The queue frees it only after release and the final cancelled event, in either order.
`Network.framework/Headers/connection.h:272–305` orders outstanding I/O callbacks before
that event. Clean read end uses graceful cancellation; other stops force cancellation.

Blood 0.0.25 (427981f4), `docs/guide/ffi.md:3–18`, supports `extern service` and Darwin
heap blocks via `@objc_block`. `pkg/objc/README.md` shows a repeatable worker-thread block;
its manifest links Foundation and lists block runtime symbols. No borrow, mutable capture or
linear capture may cross. `pkg/ui/mac/shell_mac.m:170–173,262–274,437–481` uses a synchronized
inbox and a thread-local live poll scope. UI's exported relayout callback grant does not
authorize another package. `allow_callbacks` applies to fetched dependencies.

The `objc.ObjcBlock` probe allocated and released a block, but `blood test` refused seven
other definitions in that external package for `std.Unsafe` service wiring. The dependency
was removed. The workspace pins exact symbols, frameworks and source path, with no callbacks
into Blood. The checker tests reject another source even in the same directory.

SDK references below are relative to `System/Library/Frameworks` in the local macOS SDK.
Only the local cases above were exercised.

* Network.framework/Headers: `parameters.h:83–110`, `tls_options.h:58–73` configure secure
  TCP. `parameters.h:1050–1064` allows proxy fallback even with `prefer_no_proxy`.
  Require independent confinement. `connection.h:62–63,130,354–409,446,587–601` covers
  readiness, receive bounds, completion and final writes. Verify how missing close_notify
  propagates before treating transport EOF as clean.
* Security.framework/Headers: `SecProtocolOptions.h:186–199,308–338,444–511,562–575`:
  require TLS 1.2 minimum, original verification name, ALPN, mandatory authentication,
  no tickets, resumption, PSKs or false start. Supply no early application data.
  `SecProtocolMetadata.h:67–79,113–125` exposes ALPN and version.
* `SecProtocolOptions.h:683–710,751–767` allows multiple verification calls per connection.
  Complete each exactly once, rejecting stale generations. `SecProtocolTypes.h:194–206`
  copies the trust reference. Preserve system anchors and SSL hostname verification
  (`SecPolicy.h:187–196`, `SecTrust.h:292–316,738–749`). Evaluate on a bounded worker queue;
  failure or inability to evaluate rejects (`SecTrust.h:405–428`). Disable issuer fetches
  and revocation network access (`SecTrust.h:260–274`, `SecPolicy.h:200–246`). Revocation
  is best effort unless positive evidence is explicitly required.
* The supplied 2026-12-30 supply review, “What an ordinary SSL-server policy provides”,
  cites Apple `policy/data:1400–1435,1855–1914` and
  `apple/data:1755–1818,2028–2112,2255–2303`:
  public SSL checks include RSA ≥2048, EC ≥256, hash restrictions including SHA-1 and
  server EKU. Direct user trust and anchor exceptions matter. CT depends on qualifying
  public roots, issuance date, log assets and exceptions. The public SDK headers inspected
  do not guarantee these thresholds. These are source-review expectations only. A private
  CA cannot establish public-root behavior. Test signed helper identity and managed trust.

## What we learned and what remains

* WebKit b543a040, `NetworkProcess/cocoa/NetworkSessionCocoa.mm`,
  `processServerTrustEvaluation` and `URLSession:task:didReceiveChallenge:completionHandler:`
  use URLSession task identity, credentials and platform trust handling. `NetworkDataTaskCocoa`
  delegates `cancel` to the task. At the lower Network.framework layer we own completion
  lifetime and identity, explicitly set the name and cannot assume URLSession ATS defaults.
* Chromium 68e9406e, `net/cert/cert_verify_proc.cc`, `CertVerifyProc::Verify`, and tests
  `RejectWeakKeys`, `NameConstraintsFailure`, `VerifyCertValidityTooLong` distinguish
  platform validation from additional browser policy. Independent SAN, chain algorithm,
  interception-key, public lifetime, non-unique-name, CT and pin checks are missing here.
  `net/socket/ssl_client_socket_impl.cc` invalidates weak pointers in `Disconnect`.
  We invalidate tokens and retain capacity through final cancellation.
* Ladybird 3009d5e4, `Services/RequestServer/Rust/src/tls.rs`, `configure_ssl_context` and
  `configure_certificate_verification` distinguish host checks and exceptions. Its
  `RequestServerControlClient.ipc` reports `rejected_certificate` with fingerprint and reasons.
  We expose a typed failure without user exceptions. Ladybird and Chromium tolerate certain
  missing close alerts for compatibility. We map explicit `errSSLClosedNoNotify` to
  `Truncated`; ambiguous transport EOF needs separate evidence. No public-site approval.

## Unified loopback client (3F.4)

Keep a `network.Pool` under one backend and immutable trust policy. `enqueue` admits
256 waiting jobs. `step` drives up to 24 connections, six HTTP/1.1 per hostname. Documents,
styles and scripts precede images; every fourth admission selects the oldest eligible job.
`withdraw` removes one job. `shutdown` consumes the pool. The owner waits for backend
events between scans and must keep stepping for deadlines and idle expiry.

RFC 9112 §§9.2–9.3.1: keep up to 12 idle HTTP/1.1 streams for five seconds, within
the connection limits. Match canonical authority and security mode, probe before reuse,
and retire after close, framing or content errors. Retry one stale reused GET on a fresh
stream only before the first response octet. Requests with bodies never replay automatically,
even on REFUSED_STREAM or GOAWAY above the last accepted stream. The producer owns its bytes.
Chromium 68e9406e `net/http/http_network_transaction.cc` `ShouldResendRequest` uses the
same reuse and input checks. Ladybird 3009d5e4 `Services/RequestServer` tests in
`shared_connections.rs` distinguish cancellation while queued from cancellation in flight.

`network.client(Limits, Timeouts)` offers `h2,http/1.1` on the first HTTPS dial.
HTTP/1.1 inherits the authenticated socket. HTTP/2 shares one session per origin for
up to 128 concurrent requests, subject to peer SETTINGS. GOAWAY stops admissions.
Chromium `net/spdy/spdy_session.cc` separates stream window updates and GOAWAY handling.
Here the 1 MiB connection receive window advances independently of paused 256 KiB streams.
`schedule` accepts GET, HEAD, POST, PUT, DELETE, PATCH and OPTIONS, checked fields and
a declared body length. `upload` accepts a prefix under socket or DATA credit. Retain
the suffix and call `step` on zero. GET and HEAD reject bodies. No Expect negotiation.

Connect, first-byte and idle intervals default to five seconds each. `fetch` keeps a
two-second first-byte interval. Drive the pool even while consumers pause. No elapsed
transfer deadline applies to the pool. `fetch_with` collects under `buffer_bytes`;
`stream_bytes` limits wire and expanded bytes independently, or `.None` for streaming
without a total cap. Defaults are 2 MiB each. Set `connections` within 1–24 and
`header_bytes` within 1–65,536. HTTP/1 charges wire metadata, HTTP/2 charges decoded
field sizes including 32 bytes per field. Ordered final `headers` keep duplicate
Set-Cookie fields separate. `information` and `trailers` have their own lists.
Values map octets to U+0000–U+00FF after field validation (RFC 9110 §5.5).

Treat each `Event` as provisional through `last`; discard earlier pieces on error. Grant
one more 16 KiB piece with `resume` (pool) or `grant` (session). Wire and expanded body
limits default to 2 MiB. Gzip uses `push_bounded`; zlib reuses that inflater with a synthetic
envelope and independent Adler check. Only 32 KiB zlib windows without dictionaries are
accepted. `engine/brotli` implements RFC 7932 using a lazy history ring (16 MiB maximum),
64 KiB input staging and 16 KiB output credit. Google Brotli v1.1.0 `c/dec/decode.c`
separates partial commands, insertions and copies. Chromium 68e9406e
`net/filter/brotli_source_stream.cc` tracks consumed input separately from output credit.
`engine/brotli/license.blood` credits both the dictionary and adapted Blood lookup tables.
The dictionary test hashes Google's `c/common/dictionary.bin` after decoding its Base64 rows.

Chromium 68e9406e `net/filter/{brotli,gzip}_source_stream.cc` consumes trailing bytes
after Brotli success or `STATE_IGNORING_EXTRA_BYTES` (crbug.com/659311). After the first
verified stream we discard the suffix, including further gzip members. HTTP framing and
wire limits still cover the entire body.

RFC 9113 §§4–6, 10.5 and RFC 7541 §§4–6: per session, cap frames at 16 KiB, field
blocks at 16 fragments and 32 KiB encoded, expanded fields at 64 KiB and 128 entries,
and the dynamic table at 4096 bytes. Lifetime limits are 16 SETTINGS changes, 32 PINGs,
and 32 resets. Allow 65,536 frames between nonempty DATA payloads. Reopen after exhaustion.
Framing and compression errors can end a session. Malformed HTTP messages reset their
stream after HPACK processing (RFC 9113 §8.1.1). No push or cross-origin sharing.

`blood --frozen run transport_tests.main` also needs Node (tested v26.8.1, nghttp2
1.70.0) and `/usr/bin/curl` (8.7.1). The page workload delays replies by 20 ms.
The same client checks the parent and every byte of 100 × 32 KiB assets cycling
identity, gzip, zlib deflate and Brotli. Mixed changes origin every four assets.
Example uninstrumented run; memory is cumulative client process peak KiB.

| Origin | Connections | Page ms | Page peak KiB | 100 MB before → after MB/s | curl MB/s | 10,000 × 32 B before → after ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| HTTP/1.1 | 6 | 468 | 42096 | 114.2 → 202.8 | 88.5 | 1131 → 1260 |
| HTTP/2 | 1 | 96 | 43120 | 84.6 → 235.8 | 105.4 | 205 → 307 |
| Mixed | 7 | 249 | 43264 | — | — | — |

`tools/transport/speed.blood` uses no server delay. The baseline raised the old body
and time limits for measurement. The final client checks 100,000,000 bytes in pieces
of at most 16 KiB under a 96 MiB RSS ceiling (peaks 40208 and 42272 KiB); curl discards
the same server response. Both slow readers verify 10,000,000 POST bytes modulo 251.
Small responses took longer in this run. Host scheduling dominates whole-process samples;
these single runs cannot isolate the cost of retaining response fields. `blood --frozen
bench services/network` isolated 16 KiB body and frame assembly (37650 → 378 ns and
13025 → 737 ns with spans) and HPACK (727 → 336 ns with static names and eight-bit
Huffman lookahead). The wire timings include TLS, server work and client verification.

The live driver replays all 86 short prefixes of a recorded server response, the full
control and 32 incomplete random payloads over separate TLS connections. Run
`blood --frozen test services/network --seeds 128` for partition and random frame tests.

## Adding a platform

Implement `transport.Backend` in a separate package. Give a serial owner a fixed slot pool,
generation-checked tokens and deadlines. Keep at most one owned chunk in each direction per
slot. Copy before returning from send or callbacks. Reserve cancellation and terminal status
independently. Release invalidates the token immediately; retain callback state and charge
capacity until all callbacks drain. Never block the UI. An isolated network process also
needs authenticated, framed IPC, per-navigation authorization and credits, sandboxed egress,
crash cleanup and revocation on navigation changes.

Run the scripted and live tests against the same interface. Supply equivalent test-only
trust, cancellation and live-count instrumentation. Further public-site gates include
certificate controls, truncation, slow readers, confinement and process integration.
