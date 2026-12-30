// Network.framework retains blocks. Keep their captures in ARC, never in a Blood stack frame.
#import <Foundation/Foundation.h>
#import <Network/Network.h>
#import <Security/Security.h>
#include <netinet/in.h>
#include <stdatomic.h>

enum { busy=-1, refused=-2, timeout=-3, reset=-4, cert=-5, handshake=-6, truncated=-7,
       cancelled=-8, closed=-9, io=-10, slots=32, chunk=65536 };
static atomic_uint_fast64_t live;

@interface BTMailbox : NSObject {
@public
    uint64_t token;
    nw_connection_t conn;
    BOOL tls, reading, writing, eof, stopped, released, drained;
    int status, endError;
    NSData *input;
    NSString *name;
    char info[1281];
    sec_protocol_verify_complete_t verdict;
    id trust;
    dispatch_time_t deadline;
}
@end
@implementation BTMailbox
- (void)dealloc { atomic_fetch_sub(&live, 1); }
@end

static BTMailbox *table[slots];
static uint64_t serial;
static uint64_t starts;
static dispatch_semaphore_t events;
static atomic_bool signalled;

// Coalesce notifications until the sole owner wakes and scans all slots again.
static void notifyOwner(void) {
    if (!atomic_exchange(&signalled, true)) dispatch_semaphore_signal(events);
}

static dispatch_queue_t queue(void) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        events = dispatch_semaphore_create(0);
        q = dispatch_queue_create("transport.events", NULL);
    });
    return q;
}

static BTMailbox *lookup(uint64_t token) {
    BTMailbox *m = table[token % slots];
    return m && m->token == token && !m->stopped ? m : nil;
}

// dispatch_sync can execute on the calling Blood thread, which has no outer ARC pool.
static void syncMailbox(dispatch_block_t work) {
    @autoreleasepool { dispatch_sync(queue(), work); }
}

static int failure(nw_error_t error) {
    int code = nw_error_get_error_code(error);
    if (nw_error_get_error_domain(error) == nw_error_domain_tls)
        return code == errSSLClosedNoNotify ? truncated : handshake;
    if (nw_error_get_error_domain(error) != nw_error_domain_posix) return io;
    if (code == ECONNREFUSED) return refused;
    if (code == ETIMEDOUT) return timeout;
    if (code == ECONNRESET || code == EPIPE) return reset;
    return io;
}

// Called on the service worker. Only the trust evaluator can supply an affirmative answer.
static bool evaluate(SecTrustRef trust, NSString *host, char *summary) {
    id ssl = CFBridgingRelease(SecPolicyCreateSSL(true, (__bridge CFStringRef)host));
    id rev = CFBridgingRelease(SecPolicyCreateRevocation(kSecRevocationUseAnyAvailableMethod |
                                                        kSecRevocationNetworkAccessDisabled));
    if (!ssl || !rev || SecTrustSetNetworkFetchAllowed(trust, false) ||
        SecTrustSetPolicies(trust, (__bridge CFArrayRef)@[ssl, rev]) ||
        !SecTrustEvaluateWithError(trust, NULL)) return false;
    NSArray *chain = CFBridgingRelease(SecTrustCopyCertificateChain(trust));
    if (!chain.count) return false;
    SecCertificateRef leaf = (__bridge SecCertificateRef)chain.firstObject;
    NSString *text = CFBridgingRelease(SecCertificateCopySubjectSummary(leaf));
    return text.length && [text getCString:summary maxLength:1025 encoding:NSUTF8StringEncoding];
}

static void configure(BTMailbox *m, nw_protocol_options_t options, NSString *alpn) {
    sec_protocol_options_t o = nw_tls_copy_sec_protocol_options(options);
    if (!o) { m->status = handshake; return; }
    sec_protocol_options_set_min_tls_protocol_version(o, tls_protocol_version_TLSv12);
    // Network.framework defaults also admit static RSA with CBC on TLS 1.2.
    const tls_ciphersuite_t suites[] = {
        tls_ciphersuite_AES_128_GCM_SHA256, tls_ciphersuite_AES_256_GCM_SHA384,
        tls_ciphersuite_CHACHA20_POLY1305_SHA256,
        tls_ciphersuite_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
        tls_ciphersuite_ECDHE_RSA_WITH_AES_256_GCM_SHA384,
        tls_ciphersuite_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
        tls_ciphersuite_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256,
        tls_ciphersuite_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384,
        tls_ciphersuite_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256,
    };
    for (size_t i = 0; i < sizeof(suites) / sizeof(*suites); i++)
        sec_protocol_options_append_tls_ciphersuite(o, suites[i]);
    sec_protocol_options_set_peer_authentication_required(o, true);
    sec_protocol_options_set_tls_server_name(o, m->name.UTF8String);
    sec_protocol_options_set_tls_tickets_enabled(o, false);
    sec_protocol_options_set_tls_resumption_enabled(o, false);
    sec_protocol_options_set_tls_false_start_enabled(o, false);
    // The service supplies the ordered protocol list; the bridge has no protocol preference.
    if (alpn.length) for (NSString *item in [alpn componentsSeparatedByString:@","]) {
        if (!item.length) { m->status = handshake; return; }
        sec_protocol_options_add_tls_application_protocol(o, item.UTF8String);
    }
    uint64_t token = m->token;
    sec_protocol_options_set_verify_block(o, ^(sec_protocol_metadata_t meta, sec_trust_t trust,
                                              sec_protocol_verify_complete_t done) {
        BTMailbox *m = lookup(token);
        if (!m || m->verdict || m->status < busy) { done(false); return; }
        m->trust = CFBridgingRelease(sec_trust_copy_ref(trust));
        if (!m->trust) { m->status = cert; done(false); return; }
        m->verdict = done;
        notifyOwner();
    }, queue());
}

static int metadata(BTMailbox *m) {
    if (!m->tls) return 0;
    if (!m->info[256]) return cert;
    nw_protocol_metadata_t p = nw_connection_copy_protocol_metadata(m->conn,
        nw_protocol_copy_tls_definition());
    if (!p) return handshake;
    sec_protocol_metadata_t meta = nw_tls_copy_sec_protocol_metadata(p);
    if (!meta) return handshake;
    if (@available(macOS 15.5, *)) {
        const char *alpn = sec_protocol_metadata_copy_negotiated_protocol(meta);
        size_t length = alpn ? strlcpy(m->info, alpn, 256) : 0;
        free((void *)alpn);
        if (length >= 256) return handshake;
    } else {
        const char *alpn = sec_protocol_metadata_get_negotiated_protocol(meta);
        if (alpn && strlcpy(m->info, alpn, 256) >= 256) return handshake;
    }
    switch (sec_protocol_metadata_get_negotiated_tls_protocol_version(meta)) {
        case tls_protocol_version_TLSv12: return 12;
        case tls_protocol_version_TLSv13: return 13;
        default: return handshake;
    }
}

static bool connectLocal(BTMailbox *m, uint16_t port, NSString *alpn) {
    struct sockaddr_in addr = { .sin_len = sizeof(addr), .sin_family = AF_INET,
        .sin_port = htons(port), .sin_addr.s_addr = htonl(INADDR_LOOPBACK) };
    nw_endpoint_t ep = nw_endpoint_create_address((struct sockaddr *)&addr);
    nw_parameters_configure_protocol_block_t tls = NW_PARAMETERS_DISABLE_PROTOCOL;
    __weak BTMailbox *owner = m;
    if (m->tls) tls = ^(nw_protocol_options_t o) { configure(owner, o, alpn); };
    nw_parameters_t params = nw_parameters_create_secure_tcp(tls,
        NW_PARAMETERS_DEFAULT_CONFIGURATION);
    if (!params || !ep || m->status != busy) return false;
    nw_parameters_set_required_interface_type(params, nw_interface_type_loopback);
    nw_parameters_set_prefer_no_proxy(params, true);
    m->conn = nw_connection_create(ep, params);
    if (!m->conn) return false;
    nw_connection_set_queue(m->conn, queue());
    uint64_t token = m->token;
    nw_connection_set_state_changed_handler(m->conn, ^(nw_connection_state_t s, nw_error_t e) {
        BTMailbox *m = table[token % slots];
        if (!m || m->token != token) return;
        notifyOwner();
        // Network/connection.h: outstanding sends and receives precede this final event.
        if (s == nw_connection_state_cancelled) {
            m->drained = YES;
            m->conn = nil;
            if (m->released) table[token % slots] = nil;
            return;
        }
        if (m->stopped || m->status < busy) return;
        if (s == nw_connection_state_ready) m->status = metadata(m);
        else if (e) m->status = failure(e);
        else if (s == nw_connection_state_failed) m->status = io;
    });
    nw_connection_start(m->conn);
    starts++;
    return true;
}

// Only the serial queue changes mailbox state. Detach the verdict before invoking it.
static void stop(BTMailbox *m) {
    if (!m || m->stopped) return;
    m->stopped = YES;
    sec_protocol_verify_complete_t done = m->verdict;
    m->verdict = nil;
    m->trust = nil;
    if (done) done(false);
    if (m->conn && m->eof) nw_connection_cancel(m->conn);
    else if (m->conn) nw_connection_force_cancel(m->conn);
    m->input = nil;
}

uint64_t bt_start(const void *h, size_t n, uint16_t port, bool secure, const void *a,
                  size_t len, uint64_t ns) {
    if (!n || n > 253 || len > 255 || !port) return 0;
    __block uint64_t result = 0;
    syncMailbox(^{
        if (atomic_load(&live) >= slots || serial > UINT64_MAX - slots) return;
        for (int i = 0; i < slots; i++) {
            uint64_t token = ++serial;
            if (table[token % slots]) continue;
            BTMailbox *m = [BTMailbox new];
            if (!m) return;
            atomic_fetch_add(&live, 1);
            m->token = token;
            m->status = busy;
            m->tls = secure;
            m->deadline = dispatch_time(DISPATCH_TIME_NOW, (int64_t)MIN(ns, INT64_MAX));
            m->name = [[NSString alloc] initWithBytes:h length:n encoding:NSASCIIStringEncoding];
            NSString *alpn = [[NSString alloc] initWithBytes:a length:len
                                                   encoding:NSASCIIStringEncoding];
            if (!m->name || !alpn || !connectLocal(m, port, alpn)) {
                stop(m);
                return;
            }
            table[token % slots] = m;
            result = token;
            return;
        }
    });
    return result;
}

// Returns +1. bt_poll consumes it unconditionally, even for a stale generation. The fixture
// separately owns and releases its reference when attaching a test-only anchor.
uint64_t bt_pending(uint64_t token) {
    __block id trust;
    syncMailbox(^{
        BTMailbox *m = lookup(token);
        if (m && m->verdict) trust = m->trust;
    });
    return (uint64_t)CFBridgingRetain(trust);
}

// Token zero waits for any mailbox. Never wait while on the serial dispatch queue.
int bt_poll(uint64_t token, uint64_t pending, char *out, size_t size, uint64_t wait_ns) {
    if (!token && !pending && !size) {
        (void)queue();
        dispatch_time_t end = dispatch_time(DISPATCH_TIME_NOW, MIN(wait_ns, 100000000ull));
        if (!dispatch_semaphore_wait(events, end)) atomic_store(&signalled, false);
        return busy;
    }
    __block int result = closed;
    @autoreleasepool {
        id trust = CFBridgingRelease((CFTypeRef)pending);
        __block NSString *name;
        if (trust) syncMailbox(^{
            BTMailbox *m = lookup(token);
            if (m && m->trust == trust) name = m->name;
        });
        char summary[1025] = {};
        bool ok = name && evaluate((__bridge SecTrustRef)trust, name, summary);
        const char *text = summary;
        syncMailbox(^{
            BTMailbox *m = lookup(token);
            if (!m || size != sizeof(m->info)) return;
            if (m->status == busy && dispatch_time(DISPATCH_TIME_NOW, 0) >= m->deadline) {
                result = timeout;
                stop(m);
                return;
            }
            if (trust && m->trust == trust && m->verdict) {
                bool accept = ok && m->status == busy;
                if (accept) memcpy(m->info + 256, text, 1025);
                else if (m->status == busy) m->status = cert;
                sec_protocol_verify_complete_t done = m->verdict;
                m->verdict = nil;
                m->trust = nil;
                done(accept);
            }
            result = m->status;
            if (result > 0) memcpy(out, m->info, size);
        });
    }
    return result;
}

int bt_receive(uint64_t token, void *out, size_t size) {
    if (!size || size > chunk) return io;
    __block int result = busy;
    syncMailbox(^{
        BTMailbox *m = lookup(token);
        if (!m) { result = closed; return; }
        if (m->input) {
            size_t n = MIN(size, m->input.length);
            memcpy(out, m->input.bytes, n);
            result = (int)n;
            m->input = n == m->input.length ? nil :
                [m->input subdataWithRange:NSMakeRange(n, m->input.length - n)];
        } else if (m->endError) result = m->endError;
        else if (m->eof) result = 0;
        else if (m->status < 0) result = m->status;
        else if (!m->reading) {
            m->reading = YES;
            nw_connection_receive(m->conn, 1, (uint32_t)size, ^(dispatch_data_t d,
                nw_content_context_t ctx, bool complete, nw_error_t e) {
                BTMailbox *m = lookup(token);
                if (!m) return;
                m->reading = NO;
                notifyOwner();
                if (d && dispatch_data_get_size(d)) m->input = (NSData *)d;
                if (e) m->endError = failure(e);
                else if (complete && ctx && nw_content_context_get_is_final(ctx)) m->eof = YES;
            });
        }
    });
    return result;
}

int bt_send(uint64_t token, const void *data, size_t size, bool final) {
    if (size > chunk || (final != (size == 0))) return io;
    __block int result = busy;
    syncMailbox(^{
        BTMailbox *m = lookup(token);
        if (!m) { result = closed; return; }
        if (m->status < 0) { result = m->status; return; }
        if (m->writing) return;
        dispatch_data_t d = final ? nil : dispatch_data_create(data, size, queue(),
            DISPATCH_DATA_DESTRUCTOR_DEFAULT);
        if (!final && !d) { result = io; return; }
        m->writing = YES;
        nw_connection_send(m->conn, d, final ? NW_CONNECTION_FINAL_MESSAGE_CONTEXT :
            NW_CONNECTION_DEFAULT_MESSAGE_CONTEXT, true, ^(nw_error_t e) {
                BTMailbox *m = lookup(token);
                if (!m) return;
                m->writing = NO;
                notifyOwner();
                if (e) m->status = failure(e);
            });
        result = 0;
    });
    return result;
}

void bt_cancel(uint64_t token) {
    syncMailbox(^{ stop(lookup(token)); });
}

void bt_close(uint64_t token) {
    bt_cancel(token);
    syncMailbox(^{
        BTMailbox *m = table[token % slots];
        if (!m || m->token != token) return;
        m->released = YES;
        if (m->drained) table[token % slots] = nil;
    });
}

// Observations for the sole test host. No pointer or authority leaves the queue.
uint64_t bt_count(int kind) {
    if (!kind) return atomic_load(&live);
    __block uint64_t count = 0;
    syncMailbox(^{
        if (kind == 1) count = starts;
        else for (int i = 0; i < slots; i++)
            if (table[i] && table[i]->verdict) count++;
    });
    return count;
}
