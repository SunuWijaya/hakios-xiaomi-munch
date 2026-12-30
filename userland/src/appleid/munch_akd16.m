/* munch: from buhuo666/xiaomi-pad5-nabu-ipad-os userland/common-mainline/nabu_akd16.m (MIT, (c) 2026 buhuo666 and project contributors; see src/appleid/LICENSE.nabu). */
/* iPadOS 16.5 (20F66) akd Anisette + APS fast-nil compatibility.
 * Method encodings verified against 20F66 akd & AuthKit metadata in reference/anisette-methods.json
 * and reference/network-methods.json. Uses raw loopback TCP socket to 127.0.0.1:6969 to avoid
 * NSURLSession/CFNetwork re-entrancy inside akd. No credentials or headers are logged.
 */
#import <Foundation/Foundation.h>
#include <objc/runtime.h>
#include <objc/message.h>
#include <mach-o/dyld.h>
#include <dlfcn.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <unistd.h>
#include <errno.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <os/log.h>

static NSError *local_error(NSInteger code) {
    return [NSError errorWithDomain:@"org.nabu.Anisette16" code:code userInfo:nil];
}

static NSDictionary *local_headers_mode(BOOL force_reprov, NSError **error) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) { if (error) *error = local_error(errno); return nil; }
    int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof yes);
    struct timeval tv = {12, 0};
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv);
    struct sockaddr_in addr = {
        .sin_len = sizeof addr,
        .sin_family = AF_INET,
        .sin_port = htons(6969),
        .sin_addr = {.s_addr = htonl(INADDR_LOOPBACK)}
    };
    if (connect(fd, (struct sockaddr *)&addr, sizeof addr) != 0) {
        int e = errno;
        close(fd);
        if (error) *error = local_error(e);
        return nil;
    }
    const char *req = force_reprov
        ? "GET /v1/headers?reprovision=1 HTTP/1.1\r\nHost: 127.0.0.1:6969\r\nConnection: close\r\n\r\n"
        : "GET /v1/headers HTTP/1.1\r\nHost: 127.0.0.1:6969\r\nConnection: close\r\n\r\n";
    size_t req_len = strlen(req);
    size_t sent = 0;
    while (sent < req_len) {
        ssize_t n = send(fd, req + sent, req_len - sent, 0);
        if (n <= 0) { int e = errno; close(fd); if (error) *error = local_error(e); return nil; }
        sent += (size_t)n;
    }
    char resp[32768];
    size_t used = 0;
    ssize_t n;
    while (used < sizeof(resp) - 1 && (n = recv(fd, resp + used, sizeof(resp) - 1 - used, 0)) > 0) {
        used += (size_t)n;
    }
    close(fd);
    resp[used] = '\0';
    int status = 0;
    sscanf(resp, "HTTP/%*s %d", &status);
    char *body = strstr(resp, "\r\n\r\n");
    if (status != 200 || !body) {
        if (error) *error = local_error(status ? status : -1);
        return nil;
    }
    body += 4;
    NSData *json = [NSData dataWithBytes:body length:used - (size_t)(body - resp)];
    id obj = [NSJSONSerialization JSONObjectWithData:json options:0 error:error];
    if (![obj isKindOfClass:NSDictionary.class] ||
        ![obj[@"X-Apple-I-MD-M"] isKindOfClass:NSString.class] || ![obj[@"X-Apple-I-MD-M"] length] ||
        ![obj[@"X-Apple-I-MD"] isKindOfClass:NSString.class] || ![obj[@"X-Apple-I-MD"] length]) {
        if (error && !*error) *error = local_error(-2);
        return nil;
    }
    return (NSDictionary *)obj;
}

static NSDictionary *local_headers(NSError **error) {
    return local_headers_mode(NO, error);
}

static id build_anisette_data(NSDictionary *h) {
    Class cls = objc_getClass("AKAnisetteData");
    if (!cls || !h) return nil;
    id data = [[cls alloc] init];
    if (!data) return nil;
    ((void(*)(id, SEL, id))objc_msgSend)(data, sel_registerName("setMachineID:"), h[@"X-Apple-I-MD-M"]);
    ((void(*)(id, SEL, id))objc_msgSend)(data, sel_registerName("setOneTimePassword:"), h[@"X-Apple-I-MD"]);
    NSString *rinfo = [h[@"X-Apple-I-MD-RINFO"] isKindOfClass:NSString.class] ? h[@"X-Apple-I-MD-RINFO"] : @"17106176";
    ((void(*)(id, SEL, uint64_t))objc_msgSend)(data, sel_registerName("setRoutingInfo:"), strtoull(rinfo.UTF8String, NULL, 10));
    return data;
}

static id build_attestation_data(NSDictionary *h) {
    Class cls = objc_getClass("AKAttestationData");
    if (!cls || !h) return nil;
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (NSString *k in @[@"X-Apple-I-MD", @"X-Apple-I-MD-M", @"X-Apple-I-MD-RINFO", @"X-Apple-I-MD-LU"]) {
        if ([h[k] isKindOfClass:NSString.class] && [h[k] length] > 0) d[k] = h[k];
    }
    return ((id(*)(id, SEL, id))objc_msgSend)([cls alloc], sel_registerName("initWithDictionary:"), d);
}

static id sync_anisette(NSError **error) {
    NSError *e = nil;
    NSDictionary *h = local_headers(&e);
    id data = h ? build_anisette_data(h) : nil;
    if (h && !data) e = local_error(-3);
    if (error) *error = e;
    os_log(OS_LOG_DEFAULT, "NABU AKD16 anisette success=%{public}d error=%{public}ld", data != nil, (long)e.code);
    return data;
}

static void async_anisette(void(^completion)(id, NSError *)) {
    if (!completion) return;
    void (^cb)(id, NSError *) = [completion copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSError *e = nil;
            id data = sync_anisette(&e);
            cb(data, e);
        }
    });
}

static void async_bool_ok(void(^completion)(BOOL, NSError *)) {
    if (!completion) return;
    void (^cb)(BOOL, NSError *) = [completion copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSError *e = nil;
            BOOL ok = local_headers(&e) != nil;
            os_log(OS_LOG_DEFAULT, "NABU AKD16 provision success=%{public}d error=%{public}ld", ok, (long)e.code);
            cb(ok, e);
        }
    });
}

static void async_attestation(void(^completion)(id, NSError *)) {
    if (!completion) return;
    void (^cb)(id, NSError *) = [completion copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSError *e = nil;
            NSDictionary *h = local_headers(&e);
            id att = h ? build_attestation_data(h) : nil;
            os_log(OS_LOG_DEFAULT, "NABU AKD16 attestation success=%{public}d error=%{public}ld", att != nil, (long)e.code);
            cb(att, e);
        }
    });
}

/* Bounded erase/sync reprovisioning guard ported from tiann/iauth dc9228b5.
 * First reset in a 60s window triggers GET /v1/headers?reprovision=1; retries 2..6
 * back off 1..16s keeping the current identity; after 6 consecutive resets return -8004. */
#include <pthread.h>
#include <time.h>

static int64_t monotonic_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
}

static pthread_mutex_t g_reset_mu = PTHREAD_MUTEX_INITIALIZER;
static int64_t g_last_reset_ms = 0;
static uint32_t g_reset_run = 0;

static void answer_anisette_reset(const char *reason, void(^completion)(BOOL, NSError *)) {
    if (!completion) return;
    void (^cb)(BOOL, NSError *) = [completion copy];
    int64_t now = monotonic_ms();
    pthread_mutex_lock(&g_reset_mu);
    if (g_last_reset_ms == 0 || now - g_last_reset_ms > 60000LL) g_reset_run = 0;
    g_last_reset_ms = now;
    uint32_t run = ++g_reset_run;
    BOOL give_up = (run > 6u);
    if (give_up) g_reset_run = 0;
    pthread_mutex_unlock(&g_reset_mu);

    dispatch_queue_t q = dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0);
    if (give_up) {
        os_log(OS_LOG_DEFAULT, "NABU AKD16 reset=%{public}s run=%{public}u giving-up", reason, run);
        dispatch_async(q, ^{
            cb(NO, [NSError errorWithDomain:@"AKAnisetteError" code:-8004 userInfo:nil]);
        });
        return;
    }
    if (run == 1u) {
        dispatch_async(q, ^{
            @autoreleasepool {
                NSError *e = nil;
                BOOL ok = local_headers_mode(YES, &e) != nil;
                os_log(OS_LOG_DEFAULT, "NABU AKD16 reset=%{public}s run=1 reprov=%{public}d err=%{public}ld", reason, ok, (long)e.code);
                cb(ok, ok ? nil : e);
            }
        });
        return;
    }
    int64_t wait_s = 1LL << (run - 2u);
    os_log(OS_LOG_DEFAULT, "NABU AKD16 reset=%{public}s run=%{public}u backoff=%{public}llds", reason, run, (long long)wait_s);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, wait_s * (int64_t)NSEC_PER_SEC), q, ^{
        @autoreleasepool {
            NSError *e = nil;
            BOOL ok = local_headers_mode(NO, &e) != nil;
            cb(ok, ok ? nil : e);
        }
    });
}

/* AKNativeAnisetteService */
static void hook_nat_fetch(id self, SEL cmd, BOOL prov, void(^comp)(id, NSError *)) { (void)self; (void)cmd; (void)prov; async_anisette(comp); }
static void hook_nat_prov(id self, SEL cmd, void(^comp)(BOOL, NSError *)) { (void)self; (void)cmd; async_bool_ok(comp); }
static void hook_nat_sync(id self, SEL cmd, id sim, void(^comp)(BOOL, NSError *)) { (void)self; (void)cmd; (void)sim; answer_anisette_reset("nat_sync", comp); }
static void hook_nat_erase(id self, SEL cmd, void(^comp)(BOOL, NSError *)) { (void)self; (void)cmd; answer_anisette_reset("nat_erase", comp); }
static void hook_nat_legacy(id self, SEL cmd, id dsid, void(^comp)(id, NSError *)) { (void)self; (void)cmd; (void)dsid; async_anisette(comp); }
static void hook_nat_att(id self, SEL cmd, id req, void(^comp)(id, NSError *)) { (void)self; (void)cmd; (void)req; async_attestation(comp); }
static id hook_nat_unsafe_dsid(id self, SEL cmd, uint64_t dsid, NSError **err) { (void)self; (void)cmd; (void)dsid; return sync_anisette(err); }

/* AKAnisetteProvisioningService */
static void hook_svc_fetch_dev(id self, SEL cmd, BOOL prov, id dev, void(^comp)(id, NSError *)) { (void)self; (void)cmd; (void)prov; (void)dev; async_anisette(comp); }
static void hook_svc_prov_dev(id self, SEL cmd, id dev, void(^comp)(BOOL, NSError *)) { (void)self; (void)cmd; (void)dev; async_bool_ok(comp); }
static void hook_svc_sync_dev(id self, SEL cmd, id sim, id dev, void(^comp)(BOOL, NSError *)) { (void)self; (void)cmd; (void)sim; (void)dev; answer_anisette_reset("svc_sync_dev", comp); }
static void hook_svc_erase_dev(id self, SEL cmd, id dev, void(^comp)(BOOL, NSError *)) { (void)self; (void)cmd; (void)dev; answer_anisette_reset("svc_erase_dev", comp); }
static void hook_svc_legacy_dev(id self, SEL cmd, id dsid, id dev, void(^comp)(id, NSError *)) { (void)self; (void)cmd; (void)dsid; (void)dev; async_anisette(comp); }
static void hook_svc_att_dev(id self, SEL cmd, id dev, id req, void(^comp)(id, NSError *)) { (void)self; (void)cmd; (void)dev; (void)req; async_attestation(comp); }
static id hook_svc_sync_data_dev(id self, SEL cmd, id dev, BOOL prov) { (void)self; (void)cmd; (void)dev; (void)prov; return sync_anisette(NULL); }

/* AKAnisetteProvisioningController */
static id hook_apc_data_err(id self, SEL cmd, NSError **err) { (void)self; (void)cmd; return sync_anisette(err); }
static id hook_apc_fetch_err(id self, SEL cmd, BOOL prov, NSError **err) { (void)self; (void)cmd; (void)prov; return sync_anisette(err); }
static id hook_apc_req_err(id self, SEL cmd, id req, NSError **err) { (void)self; (void)cmd; (void)req; return sync_anisette(err); }
static void hook_apc_data_comp(id self, SEL cmd, void(^comp)(id, NSError *)) { (void)self; (void)cmd; async_anisette(comp); }
static void hook_apc_fetch_comp(id self, SEL cmd, BOOL prov, void(^comp)(id, NSError *)) { (void)self; (void)cmd; (void)prov; async_anisette(comp); }
static void hook_apc_req_comp(id self, SEL cmd, id req, void(^comp)(id, NSError *)) { (void)self; (void)cmd; (void)req; async_anisette(comp); }
static void hook_apc_prov_comp(id self, SEL cmd, void(^comp)(BOOL, NSError *)) { (void)self; (void)cmd; async_bool_ok(comp); }
static void hook_apc_sync_comp(id self, SEL cmd, id sim, void(^comp)(BOOL, NSError *)) { (void)self; (void)cmd; (void)sim; answer_anisette_reset("apc_sync", comp); }
static void hook_apc_erase_comp(id self, SEL cmd, void(^comp)(BOOL, NSError *)) { (void)self; (void)cmd; answer_anisette_reset("apc_erase", comp); }

/* NSMutableURLRequest ak_addAnisetteHeaders and GSA identity-header alignment.
 * Ensures X-MMe-Client-Info, X-Mme-Device-Id, X-Apple-I-SRL-NO, and X-Apple-I-MD-LU
 * match the identity provisioned by munch_anisetted instead of iPhone10,3 / iOS 16.5,
 * preventing GSA HTTP 433 / -29004 environment mismatch and -22410 failures. */
static BOOL ak_want_mac_client_info(void) {
    FILE *f = fopen("/private/var/nabu_auth/gsa_mac_ci", "r");
    if (!f) return YES;
    int ch = fgetc(f);
    fclose(f);
    return ch != '0';
}

static BOOL ak_want_aias_hook(void) {
    FILE *f = fopen("/private/var/nabu_auth/gsa_aias_hook", "r");
    if (!f) return YES;
    int ch = fgetc(f);
    fclose(f);
    return ch != '0';
}

static BOOL ak_url_wants_aligned_identity(NSURL *url) {
    NSString *host = url.host.lowercaseString;
    if (!host.length) return YES; /* allow pre-URL NSMutableURLRequest header setup */
    return [host isEqual:@"gsa.apple.com"] || [host isEqual:@"gsas.apple.com"] ||
           [host isEqual:@"gsa.apple.com.cn"] || [host isEqual:@"gsas.apple.com.cn"] ||
           [host isEqual:@"idmsa.apple.com"] || [host isEqual:@"appleid.apple.com"] ||
           [host hasSuffix:@".appleid.apple.com"] ||
           [host hasSuffix:@".icloud.com"] || [host hasSuffix:@".icloud.com.cn"];
}

static void apply_gsa_identity_headers(NSMutableURLRequest *req, NSDictionary *h) {
    if (!req || !h) return;
    if (!ak_url_wants_aligned_identity(req.URL)) return;
    for (NSString *k in @[@"X-Mme-Device-Id", @"X-Apple-I-SRL-NO", @"X-Apple-I-MD-LU"]) {
        NSString *v = h[k];
        if ([v isKindOfClass:NSString.class] && v.length > 0) {
            [req setValue:v forHTTPHeaderField:k];
        }
    }
    NSString *did = h[@"X-Mme-Device-Id"];
    if ([did isKindOfClass:NSString.class] && did.length > 0) {
        [req setValue:did forHTTPHeaderField:@"X-Apple-I-Provisioning-Device-Id"];
    }
    if (ak_want_mac_client_info()) {
        NSString *ci = h[@"X-Munch-GSA-Client-Info"] ?: h[@"X-MMe-Client-Info"];
        if ([ci isKindOfClass:NSString.class] && ci.length > 0) {
            [req setValue:ci forHTTPHeaderField:@"X-MMe-Client-Info"];
        }
    }
}

static void hook_req_add_anisette(NSMutableURLRequest *self, SEL cmd) {
    (void)cmd;
    NSError *e = nil;
    NSDictionary *h = local_headers(&e);
    for (NSString *k in h) {
        if ([k hasPrefix:@"X-Munch-"]) continue;
        if ([h[k] isKindOfClass:NSString.class] && [h[k] length] > 0) {
            [self setValue:h[k] forHTTPHeaderField:k];
        }
    }
    apply_gsa_identity_headers(self, h);
}

static void (*orig_req_add_client_info)(id, SEL);
static void hook_req_add_client_info(NSMutableURLRequest *self, SEL cmd) {
    if (orig_req_add_client_info) orig_req_add_client_info(self, cmd);
    NSError *e = nil;
    apply_gsa_identity_headers(self, local_headers(&e));
}

static void (*orig_req_add_serial)(id, SEL);
static void hook_req_add_serial(NSMutableURLRequest *self, SEL cmd) {
    if (orig_req_add_serial) orig_req_add_serial(self, cmd);
    NSError *e = nil;
    apply_gsa_identity_headers(self, local_headers(&e));
}

static void (*orig_req_add_udid)(id, SEL);
static void hook_req_add_udid(NSMutableURLRequest *self, SEL cmd) {
    if (orig_req_add_udid) orig_req_add_udid(self, cmd);
    NSError *e = nil;
    apply_gsa_identity_headers(self, local_headers(&e));
}

static void (*orig_req_add_prov_udid)(id, SEL);
static void hook_req_add_prov_udid(NSMutableURLRequest *self, SEL cmd) {
    if (orig_req_add_prov_udid) orig_req_add_prov_udid(self, cmd);
    NSError *e = nil;
    apply_gsa_identity_headers(self, local_headers(&e));
}

static void (*orig_req_add_lu)(id, SEL);
static void hook_req_add_lu(NSMutableURLRequest *self, SEL cmd) {
    if (orig_req_add_lu) orig_req_add_lu(self, cmd);
    NSError *e = nil;
    apply_gsa_identity_headers(self, local_headers(&e));
}

static void ak_align_srl_request(NSMutableURLRequest *req) {
    if (![req isKindOfClass:NSMutableURLRequest.class]) return;
    NSError *e = nil;
    NSDictionary *h = local_headers(&e);
    for (NSString *k in @[@"X-Apple-I-MD", @"X-Apple-I-MD-M", @"X-Apple-I-MD-RINFO", @"X-Apple-I-MD-LU"]) {
        if ([h[k] isKindOfClass:NSString.class] && [h[k] length] > 0) {
            [req setValue:h[k] forHTTPHeaderField:k];
        }
    }
    apply_gsa_identity_headers(req, h);
}

static void (*orig_ak_srl_sign)(id, SEL, NSMutableURLRequest *);
static void hook_ak_srl_sign(id self, SEL cmd, NSMutableURLRequest *req) {
    if (orig_ak_srl_sign) orig_ak_srl_sign(self, cmd, req);
    ak_align_srl_request(req);
}

static void (*orig_ak_srl_common)(id, SEL, NSMutableURLRequest *);
static void hook_ak_srl_common(id self, SEL cmd, NSMutableURLRequest *req) {
    if (orig_ak_srl_common) orig_ak_srl_common(self, cmd, req);
    ak_align_srl_request(req);
}

static void (*orig_ak_srl_sign_comp)(id, SEL, NSMutableURLRequest *, void (^)(BOOL, NSError *));
static void hook_ak_srl_sign_comp(id self, SEL cmd, NSMutableURLRequest *req, void (^completion)(BOOL, NSError *)) {
    if (!orig_ak_srl_sign_comp) { if (completion) completion(YES, nil); return; }
    void (^cb)(BOOL, NSError *) = completion ? [completion copy] : nil;
    orig_ak_srl_sign_comp(self, cmd, req, ^(BOOL ok, NSError *err) {
        if (ok) ak_align_srl_request(req);
        if (cb) cb(ok, err);
    });
}

/* RUIHTTPRequest (RemoteUI): align GSA/iCloud/AppleID headers on RemoteUI web requests. */
static void (*orig_rui_load_req)(id, SEL, NSMutableURLRequest *);
static void hook_rui_load_req(id self, SEL cmd, NSMutableURLRequest *req) {
    ak_align_srl_request(req);
    if (orig_rui_load_req) orig_rui_load_req(self, cmd, req);
}

static void (*orig_rui_load_req_main)(id, SEL, NSMutableURLRequest *);
static void hook_rui_load_req_main(id self, SEL cmd, NSMutableURLRequest *req) {
    ak_align_srl_request(req);
    if (orig_rui_load_req_main) orig_rui_load_req_main(self, cmd, req);
}

/* AKAbsintheSigner: route Absinthe signatures through local munch_nacd (127.0.0.1:19836)
 * with fast 5s dead-backoff, avoiding -42184 poison headers when NAC is unavailable. */
static _Atomic int64_t g_ak_nac_dead_until_ms = 0;

static NSData *ak_fetch_nac_sig(NSData *body) {
    int64_t now = monotonic_ms();
    if (now < atomic_load(&g_ak_nac_dead_until_ms)) return nil;
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return nil;
    int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof yes);
    struct timeval tv = {5, 0};
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv);
    struct sockaddr_in addr = {
        .sin_len = sizeof addr,
        .sin_family = AF_INET,
        .sin_port = htons(19836),
        .sin_addr = {.s_addr = htonl(INADDR_LOOPBACK)}
    };
    if (connect(fd, (struct sockaddr *)&addr, sizeof addr) != 0) {
        close(fd);
        atomic_store(&g_ak_nac_dead_until_ms, now + 5000LL);
        return nil;
    }
    NSData *payload = ([body isKindOfClass:NSData.class] && body.length > 0) ? body : [NSData data];
    NSMutableData *req = [NSMutableData data];
    NSString *hdr = [NSString stringWithFormat:
        @"POST /absinthe-sign HTTP/1.1\r\nHost: 127.0.0.1:19836\r\nContent-Type: application/octet-stream\r\nContent-Length: %lu\r\nConnection: close\r\n\r\n",
        (unsigned long)payload.length];
    [req appendData:[hdr dataUsingEncoding:NSUTF8StringEncoding]];
    if (payload.length > 0) [req appendData:payload];
    const uint8_t *p = req.bytes;
    size_t rem = req.length;
    while (rem > 0) {
        ssize_t n = send(fd, p, rem, 0);
        if (n <= 0) { close(fd); atomic_store(&g_ak_nac_dead_until_ms, now + 5000LL); return nil; }
        p += n;
        rem -= (size_t)n;
    }
    NSMutableData *resp = [NSMutableData data];
    uint8_t buf[4096];
    ssize_t n;
    while (resp.length < 32768 && (n = recv(fd, buf, sizeof buf, 0)) > 0) {
        [resp appendBytes:buf length:(size_t)n];
    }
    close(fd);
    if (resp.length < 12) return nil;
    const char *rb = (const char *)resp.bytes;
    const char *end = memmem(rb, resp.length, "\r\n\r\n", 4);
    int st = 0;
    sscanf(rb, "HTTP/%*s %d", &st);
    if (st != 200 || !end) return nil;
    size_t off = (size_t)((end + 4) - rb);
    if (off >= resp.length) return nil;
    return [NSData dataWithBytes:rb + off length:resp.length - off];
}

static NSString *hook_ak_absinthe_sig_req(id self, SEL cmd, NSURLRequest *req) {
    (void)self; (void)cmd;
    NSData *sig = ak_fetch_nac_sig([req isKindOfClass:NSURLRequest.class] ? req.HTTPBody : nil);
    return sig.length > 0 ? [sig base64EncodedStringWithOptions:0] : nil;
}

static void hook_ak_absinthe_sig_req_comp(id self, SEL cmd, NSURLRequest *req, void (^completion)(NSString *, NSError *)) {
    (void)cmd;
    if (!completion) return;
    id keptSelf = self;
    void (^cb)(NSString *, NSError *) = [completion copy];
    NSData *bodyCopy = ([req isKindOfClass:NSURLRequest.class] && req.HTTPBody) ? [req.HTTPBody copy] : [NSData data];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSData *sig = ak_fetch_nac_sig(bodyCopy);
            cb(sig.length > 0 ? [sig base64EncodedStringWithOptions:0] : nil, nil);
            (void)keptSelf;
        }
    });
}

static void (*orig_req_add_attest)(id, SEL);
static void hook_req_add_attest(NSMutableURLRequest *self, SEL cmd) {
    if (orig_req_add_attest) orig_req_add_attest(self, cmd);
    NSError *e = nil;
    NSDictionary *h = local_headers(&e);
    for (NSString *k in @[@"X-Apple-I-MD", @"X-Apple-I-MD-M", @"X-Apple-I-MD-RINFO", @"X-Apple-I-MD-LU"]) {
        if ([h[k] isKindOfClass:NSString.class] && [h[k] length] > 0) {
            [self setValue:h[k] forHTTPHeaderField:k];
        }
    }
    apply_gsa_identity_headers(self, h);
}

/* AIASSession (AppleIDAuthSupport.framework): align GSA GsService2 headers + nested
 * Request.cpd dictionary to munch_anisetted's provisioned identity (ported from
 * tiann/iauth auth_compat.mm). Prevents GSA -29004 / -22410 mismatch on AKSRPRequest. */
static id ak_dict_get_ci(NSDictionary *d, NSString *name) {
    if (![d isKindOfClass:NSDictionary.class] || !name.length) return nil;
    for (NSString *k in d) {
        if ([k isKindOfClass:NSString.class] && [k caseInsensitiveCompare:name] == NSOrderedSame) {
            return d[k];
        }
    }
    return nil;
}

static void ak_dict_set_ci(NSMutableDictionary *d, NSString *name, id val) {
    if (!d || !name.length || !val) return;
    for (NSString *k in [d.allKeys copy]) {
        if ([k isKindOfClass:NSString.class] && [k caseInsensitiveCompare:name] == NSOrderedSame) {
            [d removeObjectForKey:k];
        }
    }
    d[name] = val;
}

static BOOL ak_is_gsa_url(NSURL *url) {
    NSString *host = url.host.lowercaseString;
    if (!host.length) return NO;
    return [host isEqual:@"gsa.apple.com"] || [host isEqual:@"gsas.apple.com"] ||
           [host isEqual:@"gsa.apple.com.cn"] || [host isEqual:@"gsas.apple.com.cn"] ||
           [host isEqual:@"idmsa.apple.com"] || [host isEqual:@"appleid.apple.com"] ||
           [host hasSuffix:@".appleid.apple.com"];
}

static id (*orig_aias_req_with_url)(id, SEL, id, id, id, id, id, id, id, id);
static _Thread_local int t_in_aias_hook = 0;

static id hook_aias_request_with_url(id self, SEL cmd, id url, id data, id clientInfo,
                                     id proxiedClientInfo, id companionClientInfo,
                                     id teamId, id clientId, id additionalHeaders) {
    id effData = data;
    id effClientInfo = clientInfo;
    id effAddHdrs = additionalHeaders;

    if (ak_want_aias_hook() && t_in_aias_hook == 0 && [url isKindOfClass:NSURL.class] && ak_is_gsa_url((NSURL *)url)) {
        t_in_aias_hook++;
        NSError *e = nil;
        NSDictionary *h = local_headers(&e);
        NSString *gsaCi = h[@"X-Munch-GSA-Client-Info"] ?: h[@"X-MMe-Client-Info"];
        NSString *gsaDevId = h[@"X-Mme-Device-Id"];
        BOOL useMacCi = ak_want_mac_client_info() && [gsaCi isKindOfClass:NSString.class] && gsaCi.length > 0;
        if ([gsaDevId isKindOfClass:NSString.class] && gsaDevId.length > 0) {
            if (useMacCi) effClientInfo = gsaCi;
            NSMutableDictionary *mHdrs = [additionalHeaders isKindOfClass:NSDictionary.class]
                ? [(NSDictionary *)additionalHeaders mutableCopy]
                : [NSMutableDictionary dictionaryWithCapacity:8];
            if (useMacCi) ak_dict_set_ci(mHdrs, @"X-MMe-Client-Info", gsaCi);
            ak_dict_set_ci(mHdrs, @"X-Mme-Device-Id", gsaDevId);
            if (ak_dict_get_ci(mHdrs, @"X-Apple-I-Provisioning-Device-Id") != nil) {
                ak_dict_set_ci(mHdrs, @"X-Apple-I-Provisioning-Device-Id", gsaDevId);
            }
            for (NSString *k in @[@"X-Apple-I-MD", @"X-Apple-I-MD-M", @"X-Apple-I-MD-RINFO", @"X-Apple-I-MD-LU", @"X-Apple-I-SRL-NO"]) {
                id v = h[k];
                if ([v isKindOfClass:NSString.class] && [(NSString *)v length] > 0) {
                    ak_dict_set_ci(mHdrs, k, v);
                }
            }
            effAddHdrs = [mHdrs copy];

            int hasCpd = 0;
            if ([data isKindOfClass:NSDictionary.class]) {
                NSDictionary *dd = (NSDictionary *)data;
                id cpdObj = dd[@"cpd"];
                if ([cpdObj isKindOfClass:NSDictionary.class]) {
                    hasCpd = 1;
                    NSMutableDictionary *mData = [dd mutableCopy];
                    NSMutableDictionary *mCpd = [(NSDictionary *)cpdObj mutableCopy];
                    ak_dict_set_ci(mCpd, @"X-Mme-Device-Id", gsaDevId);
                    if (useMacCi && ak_dict_get_ci(mCpd, @"X-MMe-Client-Info") != nil) {
                        ak_dict_set_ci(mCpd, @"X-MMe-Client-Info", gsaCi);
                    }
                    if (ak_dict_get_ci(mCpd, @"X-Apple-I-Provisioning-Device-Id") != nil) {
                        ak_dict_set_ci(mCpd, @"X-Apple-I-Provisioning-Device-Id", gsaDevId);
                    }
                    id srlVal = h[@"X-Apple-I-SRL-NO"];
                    if ([srlVal isKindOfClass:NSString.class] && [(NSString *)srlVal length] > 0 &&
                        ak_dict_get_ci(mCpd, @"X-Apple-I-SRL-NO") != nil) {
                        ak_dict_set_ci(mCpd, @"X-Apple-I-SRL-NO", srlVal);
                    }
                    for (NSString *k in @[@"X-Apple-I-MD", @"X-Apple-I-MD-M", @"X-Apple-I-MD-RINFO", @"X-Apple-I-MD-LU"]) {
                        id v = h[k];
                        if (![v isKindOfClass:NSString.class] || [(NSString *)v length] == 0) continue;
                        if ([k isEqual:@"X-Apple-I-MD-RINFO"] && [ak_dict_get_ci(mCpd, k) isKindOfClass:NSNumber.class]) {
                            ak_dict_set_ci(mCpd, k, @(strtoull([(NSString *)v UTF8String], NULL, 10)));
                        } else {
                            ak_dict_set_ci(mCpd, k, v);
                        }
                    }
                    mData[@"cpd"] = [mCpd copy];
                    effData = [mData copy];
                }
            }
            os_log(OS_LOG_DEFAULT, "NABU AKD16 aias-aligned has_cpd=%{public}d did_len=%{public}lu mac_ci=%{public}d", hasCpd, (unsigned long)gsaDevId.length, useMacCi ? 1 : 0);
        }
        t_in_aias_hook--;
    }

    return orig_aias_req_with_url
        ? orig_aias_req_with_url(self, cmd, url, effData, effClientInfo,
                                 proxiedClientInfo, companionClientInfo,
                                 teamId, clientId, effAddHdrs)
        : nil;
}

/* AKAppleIDPushHelperService _publicAPSToken fast-nil guard (avoids 30s APSTokenPopulate wait) */
static NSData *(*orig_public_aps_token)(id, SEL);
static _Thread_local int in_aps_probe = 0;
static NSData *hook_public_aps_token(id self, SEL cmd) {
    if (in_aps_probe || !self) return orig_public_aps_token ? orig_public_aps_token(self, cmd) : nil;
    Class cls = object_getClass(self);
    Ivar q_ivar = class_getInstanceVariable(cls, "_pushServiceQueue");
    Ivar c_ivar = class_getInstanceVariable(cls, "_apsConnection");
    if (!q_ivar || !c_ivar) return orig_public_aps_token ? orig_public_aps_token(self, cmd) : nil;
    dispatch_queue_t q = (dispatch_queue_t)object_getIvar(self, q_ivar);
    if (!q) return orig_public_aps_token ? orig_public_aps_token(self, cmd) : nil;
    __block BOOL has_tok = NO;
    SEL pub_sel = sel_registerName("publicToken");
    in_aps_probe++;
    const char *cur_lbl = dispatch_queue_get_label(DISPATCH_CURRENT_QUEUE_LABEL);
    const char *q_lbl = dispatch_queue_get_label(q);
    void (^check)(void) = ^{
        id conn = object_getIvar(self, c_ivar);
        if (conn && [conn respondsToSelector:pub_sel]) {
            NSData *tok = ((NSData *(*)(id, SEL))objc_msgSend)(conn, pub_sel);
            has_tok = (tok != nil);
        }
    };
    if (cur_lbl && q_lbl && q_lbl[0] && strcmp(cur_lbl, q_lbl) == 0) check();
    else dispatch_sync(q, check);
    in_aps_probe--;
    if (has_tok && orig_public_aps_token) return orig_public_aps_token(self, cmd);
    os_log(OS_LOG_DEFAULT, "NABU AKD16 aps-token fast-nil=1");
    return nil;
}

#define MUNCH_SELF_2FA_DISABLE_PATH "/private/var/hakios_sapd/disable_self_2fa"

static BOOL self_2fa_enabled(void) {
    return access(MUNCH_SELF_2FA_DISABLE_PATH, F_OK) != 0;
}

/* Clean-room self-2FA login code fetch from loopback munch_anisetted (/login_code).
 * Adapted from GIT-LINCC/nx789j-hakios-ios26 f153b34b using raw loopback TCP to avoid
 * NSURLSession re-entrancy inside akd. Never logs the live 6-digit code value.
 */
static BOOL local_login_code(uint32_t *out_code) {
    if (out_code) *out_code = 0u;
    if (!out_code) return NO;
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return NO;
    int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof yes);
    struct timeval tv = {8, 0};
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv);
    struct sockaddr_in addr = {
        .sin_len = sizeof addr,
        .sin_family = AF_INET,
        .sin_port = htons(6969),
        .sin_addr = {.s_addr = htonl(INADDR_LOOPBACK)}
    };
    if (connect(fd, (struct sockaddr *)&addr, sizeof addr) != 0) {
        close(fd);
        return NO;
    }
    const char *req = "GET /login_code HTTP/1.1\r\nHost: 127.0.0.1:6969\r\nConnection: close\r\n\r\n";
    size_t req_len = strlen(req), sent = 0;
    while (sent < req_len) {
        ssize_t n = send(fd, req + sent, req_len - sent, 0);
        if (n <= 0) { close(fd); return NO; }
        sent += (size_t)n;
    }
    char resp[4096];
    size_t used = 0;
    ssize_t n;
    while (used < sizeof(resp) - 1 && (n = recv(fd, resp + used, sizeof(resp) - 1 - used, 0)) > 0) {
        used += (size_t)n;
    }
    close(fd);
    resp[used] = '\0';
    int status = 0;
    sscanf(resp, "HTTP/%*s %d", &status);
    char *body = strstr(resp, "\r\n\r\n");
    if (status != 200 || !body) return NO;
    body += 4;
    NSData *json = [NSData dataWithBytes:body length:used - (size_t)(body - resp)];
    id obj = [NSJSONSerialization JSONObjectWithData:json options:0 error:nil];
    if (![obj isKindOfClass:NSDictionary.class]) return NO;
    id val = ((NSDictionary *)obj)[@"code"];
    if (![val isKindOfClass:NSNumber.class]) return NO;
    long long raw = [(NSNumber *)val longLongValue];
    if (raw < 0LL || raw > 999999LL) return NO;
    *out_code = (uint32_t)raw;
    return YES;
}

static id (*orig_ak_generate_login_code)(id, SEL, NSError **);
static id hook_ak_generate_login_code(id self, SEL cmd, NSError **errorOut) {
    if (self_2fa_enabled()) {
        uint32_t code = 0u;
        if (local_login_code(&code)) {
            if (errorOut) *errorOut = nil;
            os_log(OS_LOG_DEFAULT, "NABU AKD16 login-code local-adi=1");
            return [NSNumber numberWithUnsignedInt:code];
        }
        os_log(OS_LOG_DEFAULT, "NABU AKD16 login-code local-adi=0 fallback=orig");
    }
    return orig_ak_generate_login_code ? orig_ak_generate_login_code(self, cmd, errorOut) : nil;
}

static BOOL (*orig_ak_should_process_push)(id, SEL, id, id);
static BOOL hook_ak_should_process_push(id self, SEL cmd, id message, id account) {
    if (message && [message respondsToSelector:sel_registerName("command")]) {
        NSUInteger pcmd = ((NSUInteger(*)(id, SEL))objc_msgSend)(message, sel_registerName("command"));
        if (pcmd == 100) {
            if (!self_2fa_enabled()) {
                os_log(OS_LOG_DEFAULT, "NABU AKD16 suppress-2fa-push cmd=100 self_2fa=0");
                return NO;
            }
            os_log(OS_LOG_DEFAULT, "NABU AKD16 allow-2fa-push cmd=100 self_2fa=1");
        }
    }
    return orig_ak_should_process_push ? orig_ak_should_process_push(self, cmd, message, account) : NO;
}

static unsigned replace_class_method(const char *cls_name, const char *sel_name, IMP imp, IMP *orig_out) {
    Class cls = objc_getClass(cls_name);
    if (!cls) return 0;
    Method m = class_getClassMethod(cls, sel_registerName(sel_name));
    if (!m) return 0;
    IMP prev = method_setImplementation(m, imp);
    if (orig_out) *orig_out = prev;
    return 1;
}

static unsigned replace_method(const char *cls_name, const char *sel_name, IMP imp, IMP *orig_out) {
    Class cls = objc_getClass(cls_name);
    if (!cls) return 0;
    Method m = class_getInstanceMethod(cls, sel_registerName(sel_name));
    if (!m) return 0;
    IMP prev = method_setImplementation(m, imp);
    if (orig_out) *orig_out = prev;
    return 1;
}

static atomic_bool g_installed = false;
static void hook_ak_fetch_ids_cert(id self, SEL cmd, void (^completion)(id, id, NSError *)) {
    (void)self; (void)cmd;
    static _Atomic uint32_t s_ids_cnt = 0;
    uint32_t c = atomic_fetch_add(&s_ids_cnt, 1u) + 1u;
    if (c <= 5u || (c % 25u) == 0u) {
        os_log(OS_LOG_DEFAULT, "NABU AKD16 ids-cert fast-fail=1 #%u", c);
    }
    if (!completion) return;
    /* Verified 20F66 akd 0x10007af54: 3-arg completion (cert, certInfo, error). */
    void (^cb)(id, id, NSError *) = [completion copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        cb(nil, nil, [NSError errorWithDomain:@"AKAuthenticationError" code:-7027 userInfo:nil]);
    });
}

static dispatch_queue_t ak_in_use_queue(void) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        q = dispatch_queue_create("com.munch.akd.service-in-use", DISPATCH_QUEUE_SERIAL);
    });
    return q;
}

static void (*orig_ak_set_in_use)(id, SEL, id, BOOL, NSInteger, void (^)(BOOL, NSError *));
static void hook_ak_set_in_use(id self, SEL cmd, id account, BOOL inUse, NSInteger service, void (^completion)(BOOL, NSError *)) {
    if (!orig_ak_set_in_use) {
        if (completion) completion(NO, [NSError errorWithDomain:@"AKAuthenticationError" code:-7000 userInfo:nil]);
        return;
    }
    id keptSelf = self;
    id keptAcct = account;
    void (^cb)(BOOL, NSError *) = completion ? [completion copy] : nil;
    os_log(OS_LOG_DEFAULT, "NABU AKD16 offload-in-use svc=%{public}ld in_use=%{public}d", (long)service, inUse ? 1 : 0);
    dispatch_async(ak_in_use_queue(), ^{
        @autoreleasepool {
            orig_ak_set_in_use(keptSelf, cmd, keptAcct, inUse, service, cb);
        }
    });
}

static void install_akd_hooks(void) {
    if (!objc_getClass("AKNativeAnisetteService")) return;
    if (atomic_exchange(&g_installed, true)) return;
    unsigned n = 0;
    /* AKNativeAnisetteService (7) */
    n += replace_method("AKNativeAnisetteService", "fetchAnisetteDataAndProvisionIfNecessary:withCompletion:", (IMP)hook_nat_fetch, NULL);
    n += replace_method("AKNativeAnisetteService", "provisionAnisetteWithCompletion:", (IMP)hook_nat_prov, NULL);
    n += replace_method("AKNativeAnisetteService", "syncAnisetteWithSIMData:completion:", (IMP)hook_nat_sync, NULL);
    n += replace_method("AKNativeAnisetteService", "eraseAnisetteWithCompletion:", (IMP)hook_nat_erase, NULL);
    n += replace_method("AKNativeAnisetteService", "legacyAnisetteDataForDSID:withCompletion:", (IMP)hook_nat_legacy, NULL);
    n += replace_method("AKNativeAnisetteService", "fetchPeerAttestationDataForRequest:completion:", (IMP)hook_nat_att, NULL);
    n += replace_method("AKNativeAnisetteService", "_unsafe_anisetteDataWithRoutingInfoForDSID:withError:", (IMP)hook_nat_unsafe_dsid, NULL);
    n += replace_method("AKNativeAnisetteService", "_unsafe_anisetteDataForDSID:withError:", (IMP)hook_nat_unsafe_dsid, NULL);
    /* AKAnisetteProvisioningService (7) */
    n += replace_method("AKAnisetteProvisioningService", "fetchAnisetteDataAndProvisionIfNecessary:device:completion:", (IMP)hook_svc_fetch_dev, NULL);
    n += replace_method("AKAnisetteProvisioningService", "_fetchAnisetteDataAndProvisionIfNecessary:device:completion:", (IMP)hook_svc_fetch_dev, NULL);
    n += replace_method("AKAnisetteProvisioningService", "provisionAnisetteForDevice:completion:", (IMP)hook_svc_prov_dev, NULL);
    n += replace_method("AKAnisetteProvisioningService", "syncAnisetteWithSIMData:device:completion:", (IMP)hook_svc_sync_dev, NULL);
    n += replace_method("AKAnisetteProvisioningService", "eraseAnisetteForDevice:completion:", (IMP)hook_svc_erase_dev, NULL);
    n += replace_method("AKAnisetteProvisioningService", "legacyAnisetteDataForDSID:device:completion:", (IMP)hook_svc_legacy_dev, NULL);
    n += replace_method("AKAnisetteProvisioningService", "attestationDataForDevice:withRequest:completion:", (IMP)hook_svc_att_dev, NULL);
    n += replace_method("AKAnisetteProvisioningService", "anisetteDataForDevice:provisionIfNecessary:", (IMP)hook_svc_sync_data_dev, NULL);
    /* AKAnisetteProvisioningController (9) */
    n += replace_method("AKAnisetteProvisioningController", "anisetteDataWithError:", (IMP)hook_apc_data_err, NULL);
    n += replace_method("AKAnisetteProvisioningController", "anisetteDataWithCompletion:", (IMP)hook_apc_data_comp, NULL);
    n += replace_method("AKAnisetteProvisioningController", "anisetteDataForURLRequest:error:", (IMP)hook_apc_req_err, NULL);
    n += replace_method("AKAnisetteProvisioningController", "anisetteDataForURLRequest:completion:", (IMP)hook_apc_req_comp, NULL);
    n += replace_method("AKAnisetteProvisioningController", "fetchAnisetteDataAndProvisionIfNecessary:error:", (IMP)hook_apc_fetch_err, NULL);
    n += replace_method("AKAnisetteProvisioningController", "fetchAnisetteDataAndProvisionIfNecessary:withCompletion:", (IMP)hook_apc_fetch_comp, NULL);
    n += replace_method("AKAnisetteProvisioningController", "legacyAnisetteDataForDSID:withCompletion:", (IMP)hook_apc_req_comp, NULL);
    n += replace_method("AKAnisetteProvisioningController", "syncWithSIMData:completion:", (IMP)hook_apc_sync_comp, NULL);
    n += replace_method("AKAnisetteProvisioningController", "provisionWithCompletion:", (IMP)hook_apc_prov_comp, NULL);
    n += replace_method("AKAnisetteProvisioningController", "eraseWithCompletion:", (IMP)hook_apc_erase_comp, NULL);
    /* NSMutableURLRequest (7) - selectors verified against 20F66 AuthKit/akd */
    n += replace_method("NSMutableURLRequest", "ak_addAnisetteHeaders", (IMP)hook_req_add_anisette, NULL);
    n += replace_method("NSMutableURLRequest", "ak_addAttestationDataHeaders", (IMP)hook_req_add_attest, (IMP *)&orig_req_add_attest);
    n += replace_method("NSMutableURLRequest", "ak_addClientInfoHeader", (IMP)hook_req_add_client_info, (IMP *)&orig_req_add_client_info);
    n += replace_method("NSMutableURLRequest", "ak_addDeviceSerialNumberHeader", (IMP)hook_req_add_serial, (IMP *)&orig_req_add_serial);
    n += replace_method("NSMutableURLRequest", "ak_addDeviceUDIDHeader", (IMP)hook_req_add_udid, (IMP *)&orig_req_add_udid);
    n += replace_method("NSMutableURLRequest", "ak_addProvisioningUDIDHeader", (IMP)hook_req_add_prov_udid, (IMP *)&orig_req_add_prov_udid);
    n += replace_method("NSMutableURLRequest", "ak_addLocalUserUUIDHashHeader", (IMP)hook_req_add_lu, (IMP *)&orig_req_add_lu);
    /* AKAppleIDServerResourceLoadDelegate (3) - used by AKGrandSlamRequestProvider / AKAuthModeRequestProvider */
    n += replace_method("AKAppleIDServerResourceLoadDelegate", "signRequest:", (IMP)hook_ak_srl_sign, (IMP *)&orig_ak_srl_sign);
    n += replace_method("AKAppleIDServerResourceLoadDelegate", "signRequestWithCommonHeaders:", (IMP)hook_ak_srl_common, (IMP *)&orig_ak_srl_common);
    n += replace_method("AKAppleIDServerResourceLoadDelegate", "signRequest:withCompletionHandler:", (IMP)hook_ak_srl_sign_comp, (IMP *)&orig_ak_srl_sign_comp);
    /* AKAbsintheSigner (2) & RUIHTTPRequest (2) */
    n += replace_method("AKAbsintheSigner", "signatureForURLRequest:", (IMP)hook_ak_absinthe_sig_req, NULL);
    n += replace_method("AKAbsintheSigner", "signatureForURLRequest:completionHandler:", (IMP)hook_ak_absinthe_sig_req_comp, NULL);
    n += replace_method("RUIHTTPRequest", "loadRequest:", (IMP)hook_rui_load_req, (IMP *)&orig_rui_load_req);
    n += replace_method("RUIHTTPRequest", "_loadRequestMain:", (IMP)hook_rui_load_req_main, (IMP *)&orig_rui_load_req_main);
    /* AIASSession (AppleIDAuthSupport.framework) */
    dlopen("/System/Library/PrivateFrameworks/AppleIDAuthSupport.framework/AppleIDAuthSupport", RTLD_NOW | RTLD_LOCAL);
    n += replace_method("AIASSession",
        "requestWithURL:data:clientInfo:proxiedClientInfo:companionClientInfo:appleITeamId:appleIClientId:additionalHeaders:",
        (IMP)hook_aias_request_with_url, (IMP *)&orig_aias_req_with_url);
    /* AKAppleIDCodeGenerator + AKAppleIDPushHelperService (3) */
    n += replace_class_method("AKAppleIDCodeGenerator", "generateLoginCode:", (IMP)hook_ak_generate_login_code, (IMP *)&orig_ak_generate_login_code);
    n += replace_method("AKAppleIDPushHelperService", "_publicAPSToken", (IMP)hook_public_aps_token, (IMP *)&orig_public_aps_token);
    n += replace_method("AKAppleIDPushHelperService", "_shouldProcessPushMessage:withAccount:", (IMP)hook_ak_should_process_push, (IMP *)&orig_ak_should_process_push);
    /* Avoid 20s FetchIDSPhoneCertificate timeout & break AKAuthVerificationQueue <-> accountsd deadlock */
    n += replace_method("AKDServerUIController", "_fetchIDSCertificateWithCompletionHandler:", (IMP)hook_ak_fetch_ids_cert, NULL);
    n += replace_method("AKAppleIDAuthenticationService", "_setAuthKitAccount:inUse:forService:completion:", (IMP)hook_ak_set_in_use, (IMP *)&orig_ak_set_in_use);
    os_log(OS_LOG_DEFAULT, "NABU AKD16 installed=%{public}u revision=11 aias=%{public}d aias_on=%{public}d mac_ci=%{public}d self_2fa=%{public}d", n, orig_aias_req_with_url != NULL, ak_want_aias_hook() ? 1 : 0, ak_want_mac_client_info() ? 1 : 0, self_2fa_enabled() ? 1 : 0);
}

static void install_aias_late(void) {
    if (orig_aias_req_with_url == NULL &&
        replace_method("AIASSession",
            "requestWithURL:data:clientInfo:proxiedClientInfo:companionClientInfo:appleITeamId:appleIClientId:additionalHeaders:",
            (IMP)hook_aias_request_with_url, (IMP *)&orig_aias_req_with_url)) {
        os_log(OS_LOG_DEFAULT, "NABU AKD16 late-hook aias=1");
    }
    static int h_rui1, h_rui2;
    if (!h_rui1 && replace_method("RUIHTTPRequest", "loadRequest:", (IMP)hook_rui_load_req, (IMP *)&orig_rui_load_req)) h_rui1 = 1;
    if (!h_rui2 && replace_method("RUIHTTPRequest", "_loadRequestMain:", (IMP)hook_rui_load_req_main, (IMP *)&orig_rui_load_req_main)) h_rui2 = 1;
}

static void on_image_added(const struct mach_header *hdr, intptr_t slide) {
    (void)hdr; (void)slide;
    install_akd_hooks();
    install_aias_late();
}

__attribute__((constructor)) static void initialize(void) {
    if (strcmp(getprogname(), "akd") != 0) return;
    _dyld_register_func_for_add_image(on_image_added);
    install_akd_hooks();
}
