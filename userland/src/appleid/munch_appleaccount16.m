/* munch: from buhuo666/xiaomi-pad5-nabu-ipad-os userland/common-mainline/nabu_appleaccount16.m (MIT, (c) 2026 buhuo666 and project contributors; see src/appleid/LICENSE.nabu). */
/* 20F66 Settings client compatibility from NX789J local Anisette/AppleAccount.
 * No account values, headers, request bodies or URLs are logged.
 */
#import <Foundation/Foundation.h>
#include <objc/runtime.h>
#include <objc/message.h>
#include <dlfcn.h>
#include <sys/socket.h>
#include <sys/select.h>
#include <sys/time.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>
#include <strings.h>
#include <time.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <stdarg.h>
#include <os/log.h>
#include <mach-o/dyld.h>
#include "nabu_console_log.h"

static void nabu_nac_diag(const char *fmt, ...) {
    int fd = open("/dev/console", O_WRONLY | O_NOCTTY | O_CLOEXEC);
    if (fd < 0) return;
    char buf[384];
    int n = snprintf(buf, sizeof(buf), "NABU AA16 [diag] ");
    va_list ap;
    va_start(ap, fmt);
    if (n > 0 && (size_t)n < sizeof(buf)) vsnprintf(buf + n, sizeof(buf) - (size_t)n, fmt, ap);
    va_end(ap);
    size_t len = strlen(buf);
    if (len > 0) (void)write(fd, buf, len);
    close(fd);
}

#define NABU_AA_OS_LOG(fmt, ...) do { os_log(OS_LOG_DEFAULT, fmt, ##__VA_ARGS__); nabu_console_log("NABU AA16 ", fmt, ##__VA_ARGS__); } while (0)
static NSError *failure(NSInteger code){return [NSError errorWithDomain:@"org.nabu.AppleAccount16" code:code userInfo:nil];}
/* Resolve Objective-C classes/messages at runtime where needed so the local NAC
 * client uses only POSIX loopback sockets and adds no URL session call. */
static Class nabu_runtime_class(const char *prefix,const char *suffix){
    char name[128];snprintf(name,sizeof(name),"%s%s",prefix,suffix);return objc_getClass(name);
}
static id nabu_msg0(id object,const char *selector){
    return ((id(*)(id,SEL))objc_msgSend)(object,sel_registerName(selector));
}
static NSDictionary *local_headers(NSError **error){
    int fd=socket(AF_INET,SOCK_STREAM,0);if(fd<0){*error=failure(errno);return nil;}
    int yes=1;setsockopt(fd,SOL_SOCKET,SO_NOSIGPIPE,&yes,sizeof yes);
    struct timeval timeout={8,0};setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&timeout,sizeof timeout);setsockopt(fd,SOL_SOCKET,SO_SNDTIMEO,&timeout,sizeof timeout);
    struct sockaddr_in address={.sin_len=sizeof address,.sin_family=AF_INET,.sin_port=htons(6969),.sin_addr={.s_addr=htonl(INADDR_LOOPBACK)}};
    if(connect(fd,(void *)&address,sizeof address)){*error=failure(errno);close(fd);return nil;}
    const char request[]="GET /v1/headers HTTP/1.1\r\nHost: 127.0.0.1:6969\r\nConnection: close\r\n\r\n";
    size_t sent=0;while(sent<sizeof request-1){ssize_t n=send(fd,request+sent,sizeof request-1-sent,0);if(n<=0){*error=failure(errno);close(fd);return nil;}sent+=(size_t)n;}
    char response[32768];size_t used=0;ssize_t n;
    while(used<sizeof response-1 && (n=recv(fd,response+used,sizeof response-1-used,0))>0)used+=(size_t)n;
    close(fd);response[used]=0;int status=0;sscanf(response,"HTTP/%*s %d",&status);
    char *body=strstr(response,"\r\n\r\n");
    if(status!=200 || !body){*error=failure(status?status:-1);return nil;}
    body+=4;NSData *json=[NSData dataWithBytes:body length:used-(size_t)(body-response)];
    id value=[NSJSONSerialization JSONObjectWithData:json options:0 error:error];
    if(![value isKindOfClass:NSDictionary.class] || ![value[@"X-Apple-I-MD-M"] length] || ![value[@"X-Apple-I-MD"] length]){*error=failure(-2);return nil;}
    return value;
}
static id get_data(NSError **error){
    NSDictionary *headers=local_headers(error);if(!headers)return nil;
    id value=[[objc_getClass("AKAnisetteData") alloc] init];
    ((void(*)(id,SEL,id))objc_msgSend)(value,sel_registerName("setMachineID:"),headers[@"X-Apple-I-MD-M"]);
    ((void(*)(id,SEL,id))objc_msgSend)(value,sel_registerName("setOneTimePassword:"),headers[@"X-Apple-I-MD"]);
    ((void(*)(id,SEL,uint64_t))objc_msgSend)(value,sel_registerName("setRoutingInfo:"),strtoull([headers[@"X-Apple-I-MD-RINFO"] UTF8String],NULL,10));
    return value;
}
static id data_error(id self,SEL cmd,NSError **error){
    (void)self;(void)cmd;NSError *e=nil;id result=get_data(&e);if(error)*error=e;
    NABU_AA_OS_LOG("NABU AA16 anisette success=%{public}d error=%{public}ld",result!=nil,(long)e.code);return result;
}
static id fetch_error(id self,SEL cmd,BOOL provision,NSError **error){(void)provision;return data_error(self,cmd,error);}
static id request_error(id self,SEL cmd,id request,NSError **error){(void)request;return data_error(self,cmd,error);}
static void data_completion(id self,SEL cmd,void(^completion)(id,NSError *)){
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{@autoreleasepool{NSError *e=nil;id value=data_error(self,cmd,&e);completion(value,e);}});
}
static void request_completion(id self,SEL cmd,id request,void(^completion)(id,NSError *)){(void)request;data_completion(self,cmd,completion);}
static void fetch_completion(id self,SEL cmd,BOOL provision,void(^completion)(id,NSError *)){(void)provision;data_completion(self,cmd,completion);}
static void provision_completion(id self,SEL cmd,void(^completion)(BOOL,NSError *)){
    (void)self;(void)cmd;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{@autoreleasepool{
        NSError *error=nil;BOOL ok=local_headers(&error)!=nil;completion(ok,error);
    }});
}
static void sync_completion(id self,SEL cmd,id sim,void(^completion)(BOOL,NSError *)){(void)sim;provision_completion(self,cmd,completion);}
static void add_headers(NSMutableURLRequest *self,SEL cmd){
    (void)cmd;NSError *error=nil;NSDictionary *value=local_headers(&error);
    for(NSString *key in value)if([value[key] isKindOfClass:NSString.class])[self setValue:value[key] forHTTPHeaderField:key];
    NSString *host=self.URL.host;
    BOOL apple=[host hasSuffix:@".apple.com"]||[host hasSuffix:@".apple.com.cn"]||[host hasSuffix:@".icloud.com"]||[host hasSuffix:@".icloud.com.cn"];
    NABU_AA_OS_LOG("NABU AA16 request-headers host=%{public}s success=%{public}d error=%{public}ld",apple?host.UTF8String:"other",value!=nil,(long)error.code);
}
static id device_info(id self,SEL cmd){
    (void)cmd;Ivar dsid=class_getInstanceVariable(object_getClass(self),"_dsid");
    if(dsid && !object_getIvar(self,dsid))return nil;
    NSError *e=nil;NSDictionary *value=local_headers(&e);
    NABU_AA_OS_LOG("NABU AA16 device-info success=%{public}d error=%{public}ld",value!=nil,(long)e.code);
    return value?@{@"mid_data":value[@"X-Apple-I-MD-M"],@"otp_data":value[@"X-Apple-I-MD"]}:nil;
}
typedef struct {
    int enabled;
    char host[64];
    uint16_t port;
    char nonce[136];
} nabu_nac_conf_t;

static int nabu_read_nac_conf(nabu_nac_conf_t *out) {
    memset(out, 0, sizeof(*out));
    int fd = open("/private/var/nabu_auth/nac_signer.conf", O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) fd = open("/private/var/tmp/nabu_nac_signer.conf", O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return 0;
    struct stat st;
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) || st.st_size <= 0 || st.st_size > 1024) {
        close(fd);
        return 0;
    }
    char buf[1025];
    ssize_t n = read(fd, buf, (size_t)st.st_size);
    close(fd);
    if (n <= 0) return 0;
    buf[n] = '\0';
    char *save = NULL;
    for (char *line = strtok_r(buf, "\r\n", &save); line; line = strtok_r(NULL, "\r\n", &save)) {
        while (*line == ' ' || *line == '\t') ++line;
        if (!*line || *line == '#') continue;
        if (strncmp(line, "endpoint=", 9) == 0) {
            const char *ep = line + 9;
            const char *colon = strrchr(ep, ':');
            if (colon && colon > ep && (size_t)(colon - ep) < sizeof(out->host)) {
                memcpy(out->host, ep, (size_t)(colon - ep));
                out->host[colon - ep] = '\0';
                long p = strtol(colon + 1, NULL, 10);
                if (p > 0 && p <= 65535) out->port = (uint16_t)p;
            }
        } else if (strncmp(line, "nonce=", 6) == 0) {
            const char *nv = line + 6;
            size_t len = strlen(nv);
            if (len >= 8 && len < sizeof(out->nonce)) {
                memcpy(out->nonce, nv, len + 1);
            }
        }
    }
    struct in_addr test_addr;
    if (out->host[0] && out->port > 0 && out->nonce[0] && inet_pton(AF_INET, out->host, &test_addr) == 1) {
        out->enabled = 1;
        return 1;
    }
    return 0;
}

static int nabu_nac_write_all(int fd, const void *buf, size_t len) {
    const uint8_t *p = (const uint8_t *)buf;
    size_t off = 0;
    while (off < len) {
        ssize_t nw = send(fd, p + off, len - off, 0);
        if (nw < 0 && errno == EINTR) continue;
        if (nw <= 0) return 0;
        off += (size_t)nw;
    }
    return 1;
}

static int nabu_nac_read_all(int fd, void *buf, size_t len) {
    uint8_t *p = (uint8_t *)buf;
    size_t off = 0;
    while (off < len) {
        ssize_t nr = recv(fd, p + off, len - off, 0);
        if (nr < 0 && errno == EINTR) continue;
        if (nr <= 0) return 0;
        off += (size_t)nr;
    }
    return 1;
}

static uint64_t g_nac_seq = 0;

static NSData *nabu_nac_bridge_sign(const nabu_nac_conf_t *conf, NSData *body) {
    if (!conf || !conf->enabled || !body || body.length == 0 || body.length > 1048576) return nil;
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return nil;
    int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes));
    struct timeval tv = {10, 0};
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_len = sizeof(addr);
    addr.sin_family = AF_INET;
    addr.sin_port = htons(conf->port);
    if (inet_pton(AF_INET, conf->host, &addr.sin_addr) != 1 ||
        connect(fd, (const struct sockaddr *)&addr, sizeof(addr)) != 0) {
        close(fd);
        return nil;
    }
    uint64_t req_id = __atomic_add_fetch(&g_nac_seq, 1, __ATOMIC_RELAXED);
    NSString *nonceStr = [NSString stringWithUTF8String:conf->nonce];
    NSString *bodyB64 = [body base64EncodedStringWithOptions:0];
    if (!nonceStr || !bodyB64) { close(fd); return nil; }
    NSDictionary *reqObj = @{@"op": @"nac-sign", @"nonce": nonceStr, @"request": @(req_id), @"body": bodyB64};
    NSData *reqJson = [NSJSONSerialization dataWithJSONObject:reqObj options:0 error:nil];
    if (!reqJson || reqJson.length == 0 || reqJson.length > 1500000) { close(fd); return nil; }
    uint32_t reqLenNet = htonl((uint32_t)reqJson.length);
    if (!nabu_nac_write_all(fd, &reqLenNet, 4) || !nabu_nac_write_all(fd, reqJson.bytes, reqJson.length)) {
        close(fd);
        return nil;
    }
    uint32_t repLenNet = 0;
    if (!nabu_nac_read_all(fd, &repLenNet, 4)) { close(fd); return nil; }
    uint32_t repLen = ntohl(repLenNet);
    if (repLen == 0 || repLen > 65536) { close(fd); return nil; }
    NSMutableData *repJson = [NSMutableData dataWithLength:repLen];
    if (!repJson || !nabu_nac_read_all(fd, repJson.mutableBytes, repLen)) { close(fd); return nil; }
    close(fd);
    id parsed = [NSJSONSerialization JSONObjectWithData:repJson options:0 error:nil];
    if (![parsed isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *rep = (NSDictionary *)parsed;
    if (![rep[@"nonce"] isKindOfClass:NSString.class] || ![rep[@"nonce"] isEqualToString:nonceStr]) return nil;
    if (![rep[@"request"] isKindOfClass:NSNumber.class] || [rep[@"request"] unsignedLongLongValue] != req_id) return nil;
    if (![rep[@"signature"] isKindOfClass:NSString.class]) return nil;
    NSData *sig = [[NSData alloc] initWithBase64EncodedString:rep[@"signature"] options:0];
    return (sig && sig.length > 0 && sig.length <= 16384) ? sig : nil;
}

/* Local on-device NAC signer (munch_nacd on 127.0.0.1:19836): plain POSIX
 * loopback socket, raw request bytes, never logs bodies or signatures. */
static uint64_t g_nacd_dead_until_ms = 0;

static uint64_t nabu_nac_monotonic_ms(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return (uint64_t)time(NULL) * 1000ull;
    return (uint64_t)ts.tv_sec * 1000ull + (uint64_t)ts.tv_nsec / 1000000ull;
}

static NSData *nabu_nacd_post(NSData *body) {
    const uint8_t *ptr = (body && body.length > 0) ? (const uint8_t *)body.bytes : NULL;
    size_t len = (body && body.length > 0) ? (size_t)body.length : 0;
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return nil;
    int yes = 1;
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes));
    int flags = fcntl(fd, F_GETFL, 0);
    if (flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) != 0) { close(fd); return nil; }
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_len = sizeof(addr);
    addr.sin_family = AF_INET;
    addr.sin_port = htons(19836);
    if (inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr) != 1) { close(fd); return nil; }
    if (connect(fd, (const struct sockaddr *)&addr, sizeof(addr)) != 0) {
        if (errno != EINPROGRESS) { close(fd); return nil; }
        fd_set wfds;
        FD_ZERO(&wfds);
        FD_SET(fd, &wfds);
        struct timeval ctv = {5, 0};
        if (select(fd + 1, NULL, &wfds, NULL, &ctv) <= 0) { close(fd); return nil; }
        int so_error = 0;
        socklen_t so_len = sizeof(so_error);
        if (getsockopt(fd, SOL_SOCKET, SO_ERROR, &so_error, &so_len) != 0 || so_error != 0) {
            close(fd);
            return nil;
        }
    }
    if (fcntl(fd, F_SETFL, flags) != 0) { close(fd); return nil; }
    struct timeval stv = {5, 0}, rtv = {120, 0};
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &stv, sizeof(stv));
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &rtv, sizeof(rtv));

    char hdr[512];
    int hl = snprintf(hdr, sizeof(hdr),
                      "POST /absinthe-sign HTTP/1.1\r\n"
                      "Host: 127.0.0.1:19836\r\n"
                      "Content-Type: application/octet-stream\r\n"
                      "Content-Length: %zu\r\n"
                      "Connection: close\r\n\r\n", len);
    if (hl <= 0 || (size_t)hl >= sizeof(hdr)) { close(fd); return nil; }
    if (!nabu_nac_write_all(fd, hdr, (size_t)hl)) { close(fd); return nil; }
    if (len > 0 && !nabu_nac_write_all(fd, ptr, len)) { close(fd); return nil; }

    char resp[16384 + 4096 + 1];
    size_t used = 0;
    char *hdr_end = NULL;
    size_t content_len = 0;
    int have_cl = 0;
    int bad = 0;
    while (used < sizeof(resp) - 1) {
        ssize_t nr = recv(fd, resp + used, sizeof(resp) - 1 - used, 0);
        if (nr < 0 && errno == EINTR) continue;
        if (nr <= 0) break;
        used += (size_t)nr;
        resp[used] = '\0';
        if (!hdr_end) {
            char *sep = strstr(resp, "\r\n\r\n");
            if (sep) {
                hdr_end = sep + 4;
                for (char *line = resp; line < sep; ) {
                    char *eol = strstr(line, "\r\n");
                    if (!eol || eol > sep) eol = sep;
                    if ((size_t)(eol - line) >= 15 && strncasecmp(line, "Content-Length:", 15) == 0) {
                        char *endp = NULL;
                        unsigned long long v = strtoull(line + 15, &endp, 10);
                        if (endp != line + 15 && v <= 16385ull) {
                            content_len = (size_t)v;
                            have_cl = 1;
                            if (content_len == 0 || content_len > 16384) bad = 1;
                        } else {
                            bad = 1;
                        }
                    }
                    if (eol == sep) break;
                    line = eol + 2;
                }
                if (bad) break;
            }
        }
        if (hdr_end) {
            size_t body_used = used - (size_t)(hdr_end - resp);
            if (have_cl && body_used >= content_len) break;
        }
    }
    close(fd);
    if (bad || !hdr_end) return nil;
    int status = 0;
    if (sscanf(resp, "HTTP/%*s %d", &status) != 1 || status != 200) return nil;
    size_t body_len = used - (size_t)(hdr_end - resp);
    if (have_cl) {
        if (body_len < content_len) return nil;
        body_len = content_len;
    }
    if (body_len == 0 || body_len > 16384) return nil;
    return [NSData dataWithBytes:hdr_end length:body_len];
}

static NSData *nabu_nac_local_sign(NSData *body) {
    if (body.length > 1048576) { nabu_nac_diag("nacd-sign too-big len=%lu\n", (unsigned long)body.length); return nil; }
    uint64_t now = nabu_nac_monotonic_ms();
    uint64_t dead = __atomic_load_n(&g_nacd_dead_until_ms, __ATOMIC_ACQUIRE);
    if (now < dead) { nabu_nac_diag("nacd-sign skipped-backoff remain=%llums\n", (unsigned long long)(dead - now)); return nil; }
    nabu_nac_diag("nacd-sign request in=%lu\n", (unsigned long)body.length);
    NSData *sig = nabu_nacd_post(body);
    if (sig.length > 0 && sig.length <= 16384) {
        nabu_nac_diag("nacd-sign ok bytes=%lu\n", (unsigned long)sig.length);
        return sig;
    }
    nabu_nac_diag("nacd-sign failed reply_len=%lu\n", (unsigned long)sig.length);
    uint64_t fail_now = nabu_nac_monotonic_ms();
    __atomic_store_n(&g_nacd_dead_until_ms, fail_now + 5000, __ATOMIC_RELEASE);
    return nil;
}

static void (*original_absinthe_headers)(id, SEL, id, void (^)(id, NSError *));
static void (*original_absinthe_sign)(id, SEL, NSData *, void (^)(NSData *, NSError *));

static void hook_absinthe_sign(id self, SEL cmd, NSData *data, void (^completion)(NSData *, NSError *)) {
    nabu_nac_conf_t conf;
    nabu_nac_diag("sign-call data=%lu conf=%d orig=%d\n", (unsigned long)([data isKindOfClass:NSData.class] ? data.length : 0),
                  nabu_read_nac_conf(&conf) ? 1 : 0, original_absinthe_sign != nil);
    if (nabu_read_nac_conf(&conf)) {
        if (completion && [data isKindOfClass:NSData.class] && data.length > 0) {
            void (^cb)(NSData *, NSError *) = [completion copy];
            NSData *bodyCopy = [data copy];
            nabu_nac_conf_t confCopy = conf;
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
                NSData *sig = nabu_nac_bridge_sign(&confCopy, bodyCopy);
                NABU_AA_OS_LOG( "NABU AA16 nac-bridge ok=%{public}d in=%{public}lu out=%{public}lu",
                       sig != nil, (unsigned long)bodyCopy.length, (unsigned long)sig.length);
                cb(sig, nil);
            });
        } else if (original_absinthe_sign) {
            original_absinthe_sign(self, cmd, data, completion);
        } else if (completion) {
            completion(nil, nil);
        }
        return;
    }
    NSData *bodyCopy = [data isKindOfClass:NSData.class] ? [data copy] : [NSData data];
    void (^cb)(NSData *, NSError *) = completion ? [completion copy] : nil;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSData *sig = nabu_nac_local_sign(bodyCopy);
            if (sig.length > 0) {
                nabu_nac_diag("sign-nacd ok bytes=%lu\n", (unsigned long)sig.length);
                NABU_AA_OS_LOG( "NABU AA16 hardware-signing nacd=1 bytes=%lu",
                       (unsigned long)sig.length);
                if (cb) cb(sig, nil);
                return;
            }
            nabu_nac_diag("sign-nacd failed fallback_orig=%d\n", original_absinthe_sign != nil);
            NABU_AA_OS_LOG( "NABU AA16 hardware-signing nacd=0");
            if (original_absinthe_sign) {
                original_absinthe_sign(self, cmd, data, completion);
            } else if (cb) {
                cb(nil, nil);
            }
        }
    });
}

static void absinthe_headers(id self,SEL cmd,id data,void(^completion)(id,NSError *)){
    nabu_nac_conf_t conf;
    nabu_nac_diag("hdr-call data=%lu conf=%d orig=%d has_cb=%d\n",
                  (unsigned long)([data isKindOfClass:NSData.class] ? [data length] : 0),
                  nabu_read_nac_conf(&conf) ? 1 : 0, original_absinthe_headers != nil, completion != nil);
    if(nabu_read_nac_conf(&conf) && original_absinthe_headers){
        NABU_AA_OS_LOG("NABU AA16 hardware-signing bridge=1");
        original_absinthe_headers(self,cmd,data,completion);
        return;
    }
    if(!completion)return;
    void (^cb)(id,NSError *)=[completion copy];
    NSData *bodyCopy=[data isKindOfClass:NSData.class]?[data copy]:[NSData data];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{@autoreleasepool{
        NSData *sig=nabu_nac_local_sign(bodyCopy);
        if(sig.length>0){
            NSString *b64=[sig base64EncodedStringWithOptions:0];
            nabu_nac_diag("hdr-nacd ok bytes=%lu b64=%lu\n",(unsigned long)sig.length,(unsigned long)b64.length);
            NABU_AA_OS_LOG("NABU AA16 hardware-signing nacd=1 bytes=%lu",(unsigned long)sig.length);
            cb(b64?@{@"X-MMe-Nas-Qualify":b64}:nil,nil);
        }else{
            nabu_nac_diag("hdr-nacd failed\n");
            NABU_AA_OS_LOG("NABU AA16 hardware-signing nacd=0");
            cb(nil,nil);
        }
    }});
}
static void (*original_absinthe_headers_flow)(id, SEL, id, id, void (^)(NSDictionary *, NSError *));
static int g_late_absHdrFlow = 0;
static int g_late_akSync = 0;
static int g_late_akAsync = 0;

static void absinthe_headers_flow(id self, SEL cmd, id data, id flowID, void (^completion)(NSDictionary *, NSError *)) {
    (void)self; (void)cmd;
    nabu_nac_diag("hdrflow-call data=%lu flow=%d has_cb=%d\n",
                  (unsigned long)([data isKindOfClass:NSData.class] ? [data length] : 0),
                  flowID != nil, completion != nil);
    if (!completion) return;
    void (^cb)(NSDictionary *, NSError *) = [completion copy];
    NSData *bodyCopy = [data isKindOfClass:NSData.class] ? [data copy] : [NSData data];
    nabu_nac_conf_t conf;
    if (nabu_read_nac_conf(&conf)) {
        nabu_nac_conf_t confCopy = conf;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            @autoreleasepool {
                NSData *sig = nabu_nac_bridge_sign(&confCopy, bodyCopy);
                if (sig.length > 0) {
                    NSString *b64 = [sig base64EncodedStringWithOptions:0];
                    nabu_nac_diag("hdrflow-bridge ok bytes=%lu b64=%lu\n",
                                  (unsigned long)sig.length, (unsigned long)b64.length);
                    cb(b64 ? @{@"X-MMe-Nas-Qualify": b64} : nil, nil);
                } else {
                    nabu_nac_diag("hdrflow-bridge failed\n");
                    cb(nil, nil);
                }
            }
        });
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSData *sig = nabu_nac_local_sign(bodyCopy);
            if (sig.length > 0) {
                NSString *b64 = [sig base64EncodedStringWithOptions:0];
                nabu_nac_diag("hdrflow-nacd ok bytes=%lu b64=%lu\n",
                              (unsigned long)sig.length, (unsigned long)b64.length);
                cb(b64 ? @{@"X-MMe-Nas-Qualify": b64} : nil, nil);
            } else {
                nabu_nac_diag("hdrflow-nacd failed\n");
                cb(nil, nil);
            }
        }
    });
}

static void absinthe_headers_request(id self, SEL cmd, id arg, void (^completion)(id, NSError *)) {
    (void)self; (void)cmd;
    NSData *body = [NSData data];
    NSString *path = nil;
    if ([arg isKindOfClass:NSURLRequest.class]) {
        NSURLRequest *req = (NSURLRequest *)arg;
        path = req.URL.path;
        if (req.HTTPBody) body = [req.HTTPBody copy];
    } else if ([arg isKindOfClass:NSData.class]) {
        body = [(NSData *)arg copy];
    }
    nabu_nac_diag("hdrreq-call arg=%s path=%s body=%lu has_cb=%d\n",
                  arg ? class_getName(object_getClass(arg)) : "nil",
                  path ? path.UTF8String : "-", (unsigned long)body.length, completion != nil);
    if (!completion) return;
    void (^cb)(id, NSError *) = [completion copy];
    nabu_nac_conf_t conf;
    if (nabu_read_nac_conf(&conf)) {
        nabu_nac_conf_t confCopy = conf;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            @autoreleasepool {
                NSData *sig = nabu_nac_bridge_sign(&confCopy, body);
                if (sig.length > 0) {
                    NSString *b64 = [sig base64EncodedStringWithOptions:0];
                    nabu_nac_diag("hdrreq-bridge ok bytes=%lu b64=%lu\n", (unsigned long)sig.length, (unsigned long)b64.length);
                    cb(b64 ? @{@"X-MMe-Nas-Qualify": b64} : nil, nil);
                } else {
                    nabu_nac_diag("hdrreq-bridge failed\n");
                    cb(nil, nil);
                }
            }
        });
        return;
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSData *sig = nabu_nac_local_sign(body);
            if (sig.length > 0) {
                NSString *b64 = [sig base64EncodedStringWithOptions:0];
                nabu_nac_diag("hdrreq-nacd ok bytes=%lu b64=%lu\n", (unsigned long)sig.length, (unsigned long)b64.length);
                cb(b64 ? @{@"X-MMe-Nas-Qualify": b64} : nil, nil);
            } else {
                nabu_nac_diag("hdrreq-nacd failed\n");
                cb(nil, nil);
            }
        }
    });
}

static int nabu_hook_abs_request_classes(void) {
    SEL sel = sel_registerName("_additionalAbsintheHeadersForRequest:completion:");
    int num = objc_getClassList(NULL, 0);
    if (num <= 0) return 0;
    Class *classes = (Class *)malloc((size_t)num * sizeof(Class));
    if (!classes) return 0;
    num = objc_getClassList(classes, num);
    int hooked = 0;
    for (int i = 0; i < num; i++) {
        Class cls = classes[i];
        if (!cls) continue;
        Method m = class_getInstanceMethod(cls, sel);
        if (!m) continue;
        if (method_getImplementation(m) == (IMP)absinthe_headers_request) continue;
        const char *enc = method_getTypeEncoding(m);
        method_setImplementation(m, (IMP)absinthe_headers_request);
        nabu_nac_diag("hooked-absreq class=%s enc=%s\n", class_getName(cls), enc ? enc : "?");
        ++hooked;
    }
    free(classes);
    return hooked;
}

static NSString *ak_absinthe_sig_req(id self, SEL cmd, NSURLRequest *request) {
    (void)self; (void)cmd;
    NSData *body = ([request isKindOfClass:NSURLRequest.class] && request.HTTPBody) ? [request.HTTPBody copy] : [NSData data];
    nabu_nac_diag("ak-sign-call body=%lu\n", (unsigned long)body.length);
    NSData *sig = nabu_nac_local_sign(body);
    if (sig.length > 0) {
        nabu_nac_diag("ak-sign-nacd ok bytes=%lu\n", (unsigned long)sig.length);
        return [sig base64EncodedStringWithOptions:0];
    }
    nabu_nac_diag("ak-sign-nacd failed\n");
    return nil;
}

static void ak_absinthe_sig_req_comp(id self, SEL cmd, NSURLRequest *request, void (^completion)(NSString *, NSError *)) {
    (void)self; (void)cmd;
    if (!completion) { nabu_nac_diag("ak-sign-async no-cb\n"); return; }
    void (^cb)(NSString *, NSError *) = [completion copy];
    NSData *bodyCopy = ([request isKindOfClass:NSURLRequest.class] && request.HTTPBody) ? [request.HTTPBody copy] : [NSData data];
    nabu_nac_diag("ak-sign-async-call body=%lu\n", (unsigned long)bodyCopy.length);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSData *sig = nabu_nac_local_sign(bodyCopy);
            if (sig.length > 0) {
                NSString *b64 = [sig base64EncodedStringWithOptions:0];
                nabu_nac_diag("ak-sign-async-nacd ok bytes=%lu\n", (unsigned long)sig.length);
                cb(b64, nil);
            } else {
                nabu_nac_diag("ak-sign-async-nacd failed\n");
                cb(nil, nil);
            }
        }
    });
}

static void (*original_done)(id,SEL,id,id,id);
static void final_request_diagnostic(NSURLRequest *request){
    NSDictionary *headers=request.allHTTPHeaderFields;
    nabu_nac_diag("req-url method=%s host=%s path=%s query=%d body=%lu stream=%d\n",
        request.HTTPMethod ? request.HTTPMethod.UTF8String : "-",
        request.URL.host ? request.URL.host.UTF8String : "-",
        request.URL.path ? request.URL.path.UTF8String : "-",
        request.URL.query.length > 0 ? 1 : 0,
        (unsigned long)(request.HTTPBody ? request.HTTPBody.length : 0),
        request.HTTPBodyStream != nil ? 1 : 0);
    NSData *raw=request.HTTPBody;NSPropertyListFormat format=0;
    id parsed=raw?[NSPropertyListSerialization propertyListWithData:raw options:NSPropertyListImmutable format:&format error:NULL]:nil;
    NSDictionary *body=[parsed isKindOfClass:NSDictionary.class]?parsed:nil;
    NSDictionary *user=[body[@"userInfo"] isKindOfClass:NSDictionary.class]?body[@"userInfo"]:nil;
    NSUInteger invalid=0,total=0;
    NSArray *sortedKeys=[headers.allKeys sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
    for(NSString *key in sortedKeys){
        NSString *v=headers[key];total+=key.length+v.length;
        if([v rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"\r\n"]].location!=NSNotFound)++invalid;
        NABU_AA_OS_LOG("NABU AA16 final-all-header name=%{public}s bytes=%{public}lu",key.UTF8String,(unsigned long)v.length);
    }
    NABU_AA_OS_LOG("NABU AA16 final-shape post=%{public}d endpoint=%{public}d query=%{public}d body_bytes=%{public}lu stream=%{public}d format=%{public}lu header_bytes=%{public}lu invalid_headers=%{public}lu",[request.HTTPMethod isEqual:@"POST"],[request.URL.path isEqual:@"/setup/signin/v2/login"],request.URL.query.length>0,(unsigned long)raw.length,request.HTTPBodyStream!=nil,(unsigned long)format,(unsigned long)total,(unsigned long)invalid);
    for(NSString *key in @[@"protocolVersion",@"userInfo",@"delegates"])
        NABU_AA_OS_LOG("NABU AA16 final-body name=%{public}s present=%{public}d",key.UTF8String,body[key]!=nil);
    for(NSString *key in @[@"timezone",@"language",@"client-id"])
        NABU_AA_OS_LOG("NABU AA16 final-user name=%{public}s present=%{public}d",key.UTF8String,user[key]!=nil);
    for(NSString *key in @[@"X-Apple-MD",@"X-Apple-MD-M",@"X-Apple-I-MD",@"X-Apple-I-MD-M",@"X-Apple-I-MD-RINFO",@"X-Mme-Device-Id",@"X-Mme-Client-Info",@"X-MMe-Nas-E",@"X-MMe-Nas-Qualify",@"X-Apple-I-SRL-NO",@"Authorization",@"Content-Type",@"Content-Length",@"Transfer-Encoding",@"User-Agent"]){
        NSString *v=[request valueForHTTPHeaderField:key];
        NABU_AA_OS_LOG("NABU AA16 final-field name=%{public}s present=%{public}d bytes=%{public}lu comma=%{public}d",key.UTF8String,v!=nil,(unsigned long)v.length,[v containsString:@","]);
    }
    NSString *mid=[request valueForHTTPHeaderField:@"X-Apple-MD-M"],*imid=[request valueForHTTPHeaderField:@"X-Apple-I-MD-M"];
    NSString *otp=[request valueForHTTPHeaderField:@"X-Apple-MD"],*iotp=[request valueForHTTPHeaderField:@"X-Apple-I-MD"];
    NSString *ci=[request valueForHTTPHeaderField:@"X-Mme-Client-Info"],*contentLength=[request valueForHTTPHeaderField:@"Content-Length"];
    NABU_AA_OS_LOG("NABU AA16 final-pairs mid_equal=%{public}d otp_equal=%{public}d client_null=%{public}d content_length_match=%{public}d xml_type=%{public}d",mid&&imid&&[mid isEqual:imid],otp&&iotp&&[otp isEqual:iotp],[ci containsString:@"(null)"],!contentLength||contentLength.longLongValue==(long long)raw.length,[[request valueForHTTPHeaderField:@"Content-Type"] isEqual:@"application/xml"]);
    nabu_nac_diag("final-shape post=%d endpoint=%d body=%lu stream=%d nasq=%d nase=%d srl=%d auth=%d ci=%d md=%d mdm=%d\n",[request.HTTPMethod isEqual:@"POST"],[request.URL.path isEqual:@"/setup/signin/v2/login"],(unsigned long)raw.length,request.HTTPBodyStream!=nil,[request valueForHTTPHeaderField:@"X-MMe-Nas-Qualify"]!=nil,[request valueForHTTPHeaderField:@"X-MMe-Nas-E"]!=nil,[request valueForHTTPHeaderField:@"X-Apple-I-SRL-NO"]!=nil,[request valueForHTTPHeaderField:@"Authorization"]!=nil,[request valueForHTTPHeaderField:@"X-Mme-Client-Info"]!=nil,[request valueForHTTPHeaderField:@"X-Apple-I-MD"]!=nil,[request valueForHTTPHeaderField:@"X-Apple-I-MD-M"]!=nil);
}
static id (*original_task)(id,SEL,id,id);
static id (*original_aa_body_task)(id,SEL,id,id);
static id (*original_aa_data_task)(id,SEL,id,id);
static id (*original_aa_enqueue)(id,SEL,id,id);
#ifdef NABU_AA_TEST
static unsigned final_callback_count;
#endif

static NSData *materialize_body_stream(NSInputStream *stream){
    if(!stream || stream.streamStatus!=NSStreamStatusNotOpen)return nil;
    [stream open];
    NSMutableData *data=[NSMutableData data];
    uint8_t buffer[4096];
    while(1){
        NSInteger n=[stream read:buffer maxLength:sizeof buffer];
        if(n<=0)break;
        [data appendBytes:buffer length:(NSUInteger)n];
    }
    [stream close];
    return data.length?data:nil;
}

static NSMutableURLRequest *request_with_materialized_body_stream(NSURLRequest *request,NSData **body_out){
    NSData *body=materialize_body_stream(request.HTTPBodyStream);
    if(!body)return nil;
    NSMutableURLRequest *fixed=[request mutableCopy];
    fixed.HTTPBody=body;
    [fixed setValue:[NSString stringWithFormat:@"%lu",(unsigned long)body.length] forHTTPHeaderField:@"Content-Length"];
    if(body_out)*body_out=body;
    return fixed;
}

typedef id (*AADataTaskFunction)(id,SEL,id,id);
static id aa_task_with_rewrite(id self,SEL cmd,NSURLRequest *request,void(^completion)(NSData *,NSURLResponse *,NSError *),AADataTaskFunction original,const char *entry){
    if(!request.HTTPBodyStream || ![request.URL.host isEqual:@"setup.icloud.com"] ||
       ![request.URL.path isEqual:@"/setup/signin/v2/login"] || !original)
        return original?original(self,cmd,request,completion):nil;
    NSData *body=nil;
    NSMutableURLRequest *fixed=request_with_materialized_body_stream(request,&body);
    if(!fixed)return original(self,cmd,request,completion);
    NABU_AA_OS_LOG("NABU AA16 body-rewrite endpoint=1 stream=1 entry=%{public}s body_bytes=%{public}lu content_length_set=1",entry,(unsigned long)body.length);
    return original(self,cmd,fixed,completion);
}
static id aa_body_task_with_request(id self,SEL cmd,NSURLRequest *request,void(^completion)(NSData *,NSURLResponse *,NSError *)){
    return aa_task_with_rewrite(self,cmd,request,completion,original_aa_body_task,"bodyTaskWithRequest");
}
static id aa_data_task_with_request(id self,SEL cmd,NSURLRequest *request,void(^completion)(NSData *,NSURLResponse *,NSError *)){
    return aa_task_with_rewrite(self,cmd,request,completion,original_aa_data_task,"dataTaskWithRequest");
}
static id aa_enqueue_request(id self,SEL cmd,NSURLRequest *request,void(^completion)(NSData *,NSURLResponse *,NSError *)){
    NSString *host=request.URL.host,*path=request.URL.path;
    BOOL login=[host isEqual:@"setup.icloud.com"] && [path isEqual:@"/setup/signin/v2/login"];
    NSData *body=request.HTTPBody;NSString *contentLength=[request valueForHTTPHeaderField:@"Content-Length"];
    NABU_AA_OS_LOG("NABU AA16 enqueue-entry post=%{public}d endpoint=%{public}d body_bytes=%{public}lu stream=%{public}d content_length_present=%{public}d content_length_value=%{public}lld",
        [request.HTTPMethod isEqual:@"POST"],login,(unsigned long)body.length,request.HTTPBodyStream!=nil,contentLength!=nil,(long long)contentLength.longLongValue);
    if(login && request.HTTPBodyStream){
        NSData *streamBody=nil;NSMutableURLRequest *fixed=request_with_materialized_body_stream(request,&streamBody);
        if(fixed){
            NABU_AA_OS_LOG("NABU AA16 body-rewrite endpoint=1 entry=enqueue stream=1 body_bytes=%{public}lu content_length_set=1",(unsigned long)streamBody.length);
            request=fixed;
        }
    }else if(login && body && contentLength && contentLength.longLongValue!=(long long)body.length){
        NSMutableURLRequest *fixed=[request mutableCopy];
        [fixed setValue:[NSString stringWithFormat:@"%lu",(unsigned long)body.length] forHTTPHeaderField:@"Content-Length"];
        NABU_AA_OS_LOG("NABU AA16 body-rewrite endpoint=1 entry=enqueue stream=0 body_bytes=%{public}lu content_length_set=1",(unsigned long)body.length);
        request=fixed;
    }
    return original_aa_enqueue(self,cmd,request,completion);
}

static id task_with_request(id self,SEL cmd,NSURLRequest *request,void(^completion)(NSData *,NSURLResponse *,NSError *)){
    if(![request.URL.host isEqual:@"setup.icloud.com"] || ![request.URL.path isEqual:@"/setup/signin/v2/login"] || !completion)return original_task(self,cmd,request,completion);
    __block __weak id observed=nil;
    id task=original_task(self,cmd,request,^(NSData *data,NSURLResponse *response,NSError *error){
#ifdef NABU_AA_TEST
        ++final_callback_count;
#endif
        final_request_diagnostic(nabu_msg0(observed,"currentRequest")?:request);
        NABU_AA_OS_LOG("NABU AA16 final-response status=%{public}ld body_bytes=%{public}lu error=%{public}ld",(long)[(NSHTTPURLResponse *)response statusCode],(unsigned long)data.length,(long)error.code);
        nabu_nac_diag("login-resp status=%ld bytes=%lu error=%ld\n",(long)[(NSHTTPURLResponse *)response statusCode],(unsigned long)data.length,(long)error.code);
        completion(data,response,error);
    });observed=task;return task;
}
static void (*original_session_end)(id,SEL,id,id,id);
#ifdef NABU_AA_TEST
static unsigned native_callback_count;
#endif
static void response_headers_diagnostic(NSURLResponse *resp){
    if(![resp isKindOfClass:NSHTTPURLResponse.class])return;
    NSHTTPURLResponse *hr=(NSHTTPURLResponse *)resp;
    NSDictionary *hdrs=hr.allHeaderFields;
    NSArray *keys=[hdrs.allKeys sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
    for(NSString *k in keys){
        NSString *v=[hdrs[k] description]?:@"";
        NSString *kl=k.lowercaseString;
        BOOL safeVal=[kl isEqual:@"content-type"]||[kl isEqual:@"content-length"]||[kl isEqual:@"server"]||[kl isEqual:@"via"]||
            [kl isEqual:@"x-responding-instance"]||[kl isEqual:@"x-apple-request-uuid"]||[kl isEqual:@"x-apple-reason"]||
            [kl isEqual:@"x-mme-error"]||[kl isEqual:@"x-apple-i-e"]||[kl isEqual:@"x-apple-error"]||[kl isEqual:@"date"]||
            [kl hasPrefix:@"x-apple-"]||[kl hasPrefix:@"x-mme-"];
        if(safeVal && ![kl containsString:@"token"] && ![kl containsString:@"cookie"] && ![kl containsString:@"auth"] && ![kl containsString:@"md"]){
            NABU_AA_OS_LOG("NABU AA16 resp-header name=%{public}s bytes=%{public}lu val=%{public}s",k.UTF8String,(unsigned long)v.length,v.UTF8String);
        }else{
            NABU_AA_OS_LOG("NABU AA16 resp-header name=%{public}s bytes=%{public}lu",k.UTF8String,(unsigned long)v.length);
        }
    }
}
static void session_end(id self,SEL cmd,id session,id task,NSError *error){
    NSURLRequest *request=nabu_msg0(task,"currentRequest")?:nabu_msg0(task,"originalRequest");
    if([request.URL.host isEqual:@"setup.icloud.com"]){
#ifdef NABU_AA_TEST
        ++native_callback_count;
#endif
        final_request_diagnostic(request);
        id response=nabu_msg0(task,"response");
        response_headers_diagnostic(response);
        long long received=((long long(*)(id,SEL))objc_msgSend)(task,sel_registerName("countOfBytesReceived"));
        NABU_AA_OS_LOG("NABU AA16 final-response status=%{public}ld body_bytes=%{public}lld error=%{public}ld",(long)[(NSHTTPURLResponse *)response statusCode],received,(long)error.code);
    }
    original_session_end(self,cmd,session,task,error);
}
static void response_diagnostic(NSData *data,NSInteger status){
    id object=data?[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL]:nil;
    if(!object && data)object=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    NSDictionary *value=[object isKindOfClass:NSDictionary.class]?object:nil;
    NABU_AA_OS_LOG("NABU AA16 response-summary status=%{public}ld bytes=%{public}lu dictionary=%{public}d",(long)status,(unsigned long)data.length,value!=nil);
    for(NSString *key in @[@"status",@"statusCode",@"errorCode",@"code",@"error"]){
        id v=value[key];
        if([v isKindOfClass:NSNumber.class])NABU_AA_OS_LOG("NABU AA16 response-code field=%{public}s code=%{public}ld",key.UTF8String,(long)[v integerValue]);
        else if([v isKindOfClass:NSString.class]){
            NSScanner *scanner=[NSScanner scannerWithString:v];NSInteger number=0;
            if([scanner scanInteger:&number] && scanner.isAtEnd)NABU_AA_OS_LOG("NABU AA16 response-code field=%{public}s code=%{public}ld",key.UTF8String,(long)number);
        }
    }
    nabu_nac_diag("resp-summary status=%ld bytes=%lu dict=%d has_nasq=%d\n",(long)status,(unsigned long)data.length,value!=nil,[value[@"X-MMe-Nas-Qualify"] isKindOfClass:NSString.class]?1:0);
    NSString *description=[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding].lowercaseString;
    for(NSString *marker in @[@"invalid token",@"invalid request",@"bad request",@"missing",@"authentication",@"anisette",@"machine",@"serial",@"device",@"unsupported",@"region",@"china",@"terms",@"privacy",@"upgrade",@"account",@"password"]){
        if([description containsString:marker]){NABU_AA_OS_LOG("NABU AA16 response-marker category=%{public}s",marker.UTF8String);nabu_nac_diag("resp-marker %s\n",marker.UTF8String);}
    }
}
static void completed(id self,SEL cmd,NSData *data,NSURLResponse *response,NSError *error){
    NSString *host=response.URL.host;
    if(!host)host=[NSURL URLWithString:((id(*)(id,SEL))objc_msgSend)(self,sel_registerName("urlString"))].host;
    BOOL apple=[host hasSuffix:@".apple.com"] || [host hasSuffix:@".icloud.com"] || [host hasSuffix:@".apple.com.cn"] || [host hasSuffix:@".icloud.com.cn"];
    NABU_AA_OS_LOG("NABU AA16 request-complete class=%{public}s host=%{public}s status=%{public}ld error=%{public}ld",class_getName(object_getClass(self)),apple?host.UTF8String:"other",(long)[(NSHTTPURLResponse *)response statusCode],(long)error.code);
    nabu_nac_diag("req-done class=%s host=%s status=%ld error=%ld bytes=%lu\n",class_getName(object_getClass(self)),apple?host.UTF8String:"other",(long)[(NSHTTPURLResponse *)response statusCode],(long)error.code,(unsigned long)data.length);
    if([(NSHTTPURLResponse *)response statusCode]>=400)response_diagnostic(data,[(NSHTTPURLResponse *)response statusCode]);
    original_done(self,cmd,data,response,error);
}
static id (*original_login_request)(id,SEL);
static id login_request(id self,SEL cmd){
    NSURLRequest *request=original_login_request(self,cmd);
    for(NSString *key in @[@"X-Apple-MD",@"X-Apple-MD-M",@"X-Apple-I-MD",@"X-Apple-I-MD-M",@"X-Apple-I-MD-RINFO",@"X-Apple-I-SRL-NO",@"X-Mme-Client-Info",@"X-MMe-Nas-E",@"Authorization",@"Content-Type"]){
        NABU_AA_OS_LOG("NABU AA16 request-field name=%{public}s present=%{public}d bytes=%{public}lu",key.UTF8String,[request valueForHTTPHeaderField:key]!=nil,(unsigned long)[[request valueForHTTPHeaderField:key] length]);
    }
    id body=request.HTTPBody?[NSPropertyListSerialization propertyListWithData:request.HTTPBody options:NSPropertyListImmutable format:NULL error:NULL]:nil;
    if(!body && request.HTTPBody)body=[NSJSONSerialization JSONObjectWithData:request.HTTPBody options:0 error:NULL];
    if([body isKindOfClass:NSDictionary.class]){
        for(NSString *key in @[@"protocolVersion",@"userInfo",@"delegates"]){
            NABU_AA_OS_LOG("NABU AA16 request-body-field name=%{public}s present=%{public}d",key.UTF8String,body[key]!=nil);
        }
        id pv=body[@"protocolVersion"];
        if(pv)NABU_AA_OS_LOG("NABU AA16 body-meta name=protocolVersion val=%{public}s",[[pv description] UTF8String]);
        NSDictionary *ui=[body[@"userInfo"] isKindOfClass:NSDictionary.class]?body[@"userInfo"]:nil;
        for(NSString *k in [ui.allKeys sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)]){
            NABU_AA_OS_LOG("NABU AA16 body-user-key name=%{public}s bytes=%{public}lu",k.UTF8String,(unsigned long)[[ui[k] description] length]);
        }
        NSDictionary *dl=[body[@"delegates"] isKindOfClass:NSDictionary.class]?body[@"delegates"]:nil;
        for(NSString *k in [dl.allKeys sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)]){
            NABU_AA_OS_LOG("NABU AA16 body-delegate-key name=%{public}s",k.UTF8String);
        }
    }
    NSString *auth=[request valueForHTTPHeaderField:@"Authorization"];
    NSString *scheme=auth?[[auth componentsSeparatedByString:@" "] firstObject]:@"none";
    NSString *mode=[request valueForHTTPHeaderField:@"X-Apple-I-Device-Configuration-Mode"]?:@"none";
    NSString *country=[request valueForHTTPHeaderField:@"X-MMe-Country"]?:@"none";
    NABU_AA_OS_LOG("NABU AA16 auth-meta name=scheme val=%{public}s",scheme.UTF8String?:"none");
    NABU_AA_OS_LOG("NABU AA16 auth-meta name=mode val=%{public}s",mode.UTF8String?:"none");
    NABU_AA_OS_LOG("NABU AA16 auth-meta name=country val=%{public}s",country.UTF8String?:"none");
    nabu_nac_diag("login-req nasq=%d nase=%d srl=%d auth=%d ci=%d md=%d mdm=%d body=%lu\n",
                  [request valueForHTTPHeaderField:@"X-MMe-Nas-Qualify"]!=nil,
                  [request valueForHTTPHeaderField:@"X-MMe-Nas-E"]!=nil,
                  [request valueForHTTPHeaderField:@"X-Apple-I-SRL-NO"]!=nil,
                  [request valueForHTTPHeaderField:@"Authorization"]!=nil,
                  [request valueForHTTPHeaderField:@"X-Mme-Client-Info"]!=nil,
                  [request valueForHTTPHeaderField:@"X-Apple-I-MD"]!=nil,
                  [request valueForHTTPHeaderField:@"X-Apple-I-MD-M"]!=nil,
                  (unsigned long)request.HTTPBody.length);
    return request;
}
static void (*original_get_appleid_hdrs)(id,SEL,id,id,id,void(^)(BOOL,NSDictionary *));
static void hook_get_appleid_hdrs(id self,SEL cmd,id session,id task,id response,void(^completion)(BOOL,NSDictionary *)){
    NSURLRequest *req=nabu_msg0(task,"currentRequest")?:nabu_msg0(task,"originalRequest");
    BOOL target=[req.URL.host isEqual:@"setup.icloud.com"] && [req.URL.path isEqual:@"/setup/signin/v2/login"];
    if(!target || !completion){
        if(original_get_appleid_hdrs)original_get_appleid_hdrs(self,cmd,session,task,response,completion);
        return;
    }
    void (^cb)(BOOL,NSDictionary *)=[completion copy];
    original_get_appleid_hdrs(self,cmd,session,task,response,^(BOOL cont,NSDictionary *hdrs){
        NABU_AA_OS_LOG("NABU AA16 wire-summary continue=%{public}d count=%{public}lu",cont?1:0,(unsigned long)hdrs.count);
        for(NSString *k in [hdrs.allKeys sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)]){
            NSString *v=[hdrs[k] description]?:@"";
            NABU_AA_OS_LOG("NABU AA16 wire-header name=%{public}s bytes=%{public}lu",k.UTF8String,(unsigned long)v.length);
        }
        cb(cont,hdrs);
    });
}
static unsigned replace(const char *cls,const char *selector,IMP replacement){
    Method method=class_getInstanceMethod(objc_getClass(cls),sel_registerName(selector));if(!method)return 0;
    method_setImplementation(method,replacement);return 1;
}
int nabu_appleaccount16_install(void){
    static int installed=-1;if(installed>=0)return installed;
    dlopen("/System/Library/PrivateFrameworks/AuthKit.framework/AuthKit",RTLD_NOW|RTLD_LOCAL);
    dlopen("/System/Library/PrivateFrameworks/AppleAccount.framework/AppleAccount",RTLD_NOW|RTLD_LOCAL);
    unsigned count=0;
    const char *cls="AKAnisetteProvisioningController";
    count+=replace(cls,"anisetteDataWithError:",(IMP)data_error);
    count+=replace(cls,"anisetteDataWithCompletion:",(IMP)data_completion);
    count+=replace(cls,"anisetteDataForURLRequest:error:",(IMP)request_error);
    count+=replace(cls,"anisetteDataForURLRequest:completion:",(IMP)request_completion);
    count+=replace(cls,"fetchAnisetteDataAndProvisionIfNecessary:error:",(IMP)fetch_error);
    count+=replace(cls,"fetchAnisetteDataAndProvisionIfNecessary:withCompletion:",(IMP)fetch_completion);
    count+=replace(cls,"legacyAnisetteDataForDSID:withCompletion:",(IMP)request_completion);
    count+=replace(cls,"syncWithSIMData:completion:",(IMP)sync_completion);
    count+=replace(cls,"provisionWithCompletion:",(IMP)provision_completion);
    count+=replace("NSMutableURLRequest","ak_addAnisetteHeaders",(IMP)add_headers);
    count+=replace("AADeviceProvisioningSession","deviceProvisioningInfo",(IMP)device_info);
    Method absHdr=class_getInstanceMethod(objc_getClass("AAURLSessionContext"),sel_registerName("_additionalAbsintheHeadersForData:completion:"));
    if(absHdr){original_absinthe_headers=(void *)method_setImplementation(absHdr,(IMP)absinthe_headers);++count;}
    Method absSign=class_getInstanceMethod(objc_getClass("AAAbsintheSigner"),sel_registerName("signatureForData:completion:"));
    if(absSign){original_absinthe_sign=(void *)method_setImplementation(absSign,(IMP)hook_absinthe_sign);++count;}
    Method absHdrFlow=class_getInstanceMethod(objc_getClass("AAURLSessionContext"),sel_registerName("_additionalAbsintheHeadersForData:withFlowID:completion:"));
    if(absHdrFlow){original_absinthe_headers_flow=(void *)method_setImplementation(absHdrFlow,(IMP)absinthe_headers_flow);g_late_absHdrFlow=1;++count;nabu_nac_diag("hook=absHdrFlow\n");}
    { int nreq = nabu_hook_abs_request_classes(); if (nreq > 0) { count += (unsigned)nreq; nabu_nac_diag("hook=absReq n=%d\n", nreq); } }
    Method akSync=class_getInstanceMethod(objc_getClass("AKAbsintheSigner"),sel_registerName("signatureForURLRequest:"));
    if(akSync){method_setImplementation(akSync,(IMP)ak_absinthe_sig_req);g_late_akSync=1;++count;nabu_nac_diag("hook=akSync\n");}
    Method akAsync=class_getInstanceMethod(objc_getClass("AKAbsintheSigner"),sel_registerName("signatureForURLRequest:completionHandler:"));
    if(akAsync){method_setImplementation(akAsync,(IMP)ak_absinthe_sig_req_comp);g_late_akAsync=1;++count;nabu_nac_diag("hook=akAsync\n");}
    Method done=class_getInstanceMethod(objc_getClass("AARequest"),sel_registerName("_handleDataTaskCompletionWithData:response:error:"));
    if(done){original_done=(void *)method_setImplementation(done,(IMP)completed);++count;}
    Method login=class_getInstanceMethod(objc_getClass("AALoginAccountRequest"),sel_registerName("urlRequest"));
    if(login){original_login_request=(void *)method_setImplementation(login,(IMP)login_request);++count;}
    Class sessionClass=nabu_runtime_class("NSURL","Session");
    Class configClass=nabu_runtime_class("NSURL","SessionConfiguration");
    id session=((id(*)(id,SEL,id))objc_msgSend)(sessionClass,sel_registerName("sessionWithConfiguration:"),nabu_msg0(configClass,"ephemeralSessionConfiguration"));
    Method task=class_getInstanceMethod(object_getClass(session),@selector(dataTaskWithRequest:completionHandler:));
    if(task){original_task=(void *)method_setImplementation(task,(IMP)task_with_request);++count;}
    ((void(*)(id,SEL))objc_msgSend)(session,sel_registerName("finishTasksAndInvalidate"));
    Method native=class_getInstanceMethod(objc_getClass("AAURLSession"),sel_registerName("URLSession:task:didCompleteWithError:"));
    if(native){original_session_end=(void *)method_setImplementation(native,(IMP)session_end);++count;}
    Method bodyTask=class_getInstanceMethod(objc_getClass("AAURLSession"),sel_registerName("bodyTaskWithRequest:completion:"));
    if(bodyTask){original_aa_body_task=(void *)method_setImplementation(bodyTask,(IMP)aa_body_task_with_request);++count;}
    Method dataTask=class_getInstanceMethod(objc_getClass("AAURLSession"),sel_registerName("dataTaskWithRequest:completion:"));
    if(dataTask){original_aa_data_task=(void *)method_setImplementation(dataTask,(IMP)aa_data_task_with_request);++count;}
    Method enqueue=class_getInstanceMethod(objc_getClass("AAURLSession"),sel_registerName("_enqueueRequest:completion:"));
    if(enqueue){original_aa_enqueue=(void *)method_setImplementation(enqueue,(IMP)aa_enqueue_request);++count;}
    Method wire=class_getInstanceMethod(objc_getClass("AAURLSessionContext"),sel_registerName("URLSession:task:getAppleIDHeadersForResponse:completionHandler:"));
    if(wire){original_get_appleid_hdrs=(void *)method_setImplementation(wire,(IMP)hook_get_appleid_hdrs);}
    installed=(int)count;nabu_nac_diag("installed=%d proc=%s\n",installed,getprogname());NABU_AA_OS_LOG("NABU AA16 installed=%{public}d revision=15 proc=%{public}s",installed,getprogname());return installed;
}

static void nabu_install_late_absinthe_hooks(void) {
    if (!g_late_absHdrFlow) {
        Method m = class_getInstanceMethod(objc_getClass("AAURLSessionContext"), sel_registerName("_additionalAbsintheHeadersForData:withFlowID:completion:"));
        if (m) { original_absinthe_headers_flow = (void *)method_setImplementation(m, (IMP)absinthe_headers_flow); g_late_absHdrFlow = 1; nabu_nac_diag("late-hook=absHdrFlow\n"); }
    }
    if (!g_late_akSync) {
        Method m = class_getInstanceMethod(objc_getClass("AKAbsintheSigner"), sel_registerName("signatureForURLRequest:"));
        if (m) { method_setImplementation(m, (IMP)ak_absinthe_sig_req); g_late_akSync = 1; nabu_nac_diag("late-hook=akSync\n"); }
    }
    if (!g_late_akAsync) {
        Method m = class_getInstanceMethod(objc_getClass("AKAbsintheSigner"), sel_registerName("signatureForURLRequest:completionHandler:"));
        if (m) { method_setImplementation(m, (IMP)ak_absinthe_sig_req_comp); g_late_akAsync = 1; nabu_nac_diag("late-hook=akAsync\n"); }
    }    { int nreq = nabu_hook_abs_request_classes(); if (nreq > 0) nabu_nac_diag("late-absReq n=%d\n", nreq); }
}
#ifndef NABU_AA_TEST
static int wants_aa_hooks(const char *p);
static void nabu_aa_image_added(const struct mach_header *hdr, intptr_t slide) {
    (void)hdr; (void)slide;
    if (wants_aa_hooks(getprogname())) nabu_install_late_absinthe_hooks();
}
static int wants_aa_hooks(const char *p){
    return p && (!strcmp(p,"Preferences") || !strcmp(p,"accountsd") || !strcmp(p,"appleaccountd") ||
                 !strcmp(p,"AAUIFollowUpExtension") || !strcmp(p,"AppleIDSettings") ||
                 !strcmp(p,"AppleAccountUIService") || !strcmp(p,"AppleIDSetupUIService"));
}
__attribute__((constructor)) static void initialize(void){
    if (wants_aa_hooks(getprogname())) {
        nabu_appleaccount16_install();
        _dyld_register_func_for_add_image(nabu_aa_image_added);
        nabu_install_late_absinthe_hooks();
    }
}
#else
@interface NABURequestFixture : NSURLProtocol
@end
@implementation NABURequestFixture
+(BOOL)canInitWithRequest:(NSURLRequest *)request{return [request.URL.host isEqual:@"setup.icloud.com"];}
+(NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request{return request;}
-(void)startLoading{
    NSHTTPURLResponse *response=[[NSHTTPURLResponse alloc] initWithURL:self.request.URL statusCode:400 HTTPVersion:@"HTTP/1.1" headerFields:@{@"Content-Length":@"0"}];
    [self.client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    [self.client URLProtocolDidFinishLoading:self];
}
-(void)stopLoading{}
@end
int main(void){setgid(501);setuid(501);@autoreleasepool{
    int count=nabu_appleaccount16_install();printf("AA389 installed=%d\n",count);if(count!=19)return 2;
    id controller=[[objc_getClass("AKAnisetteProvisioningController") alloc] init];NSError *error=nil;
    id value=((id(*)(id,SEL,NSError **))objc_msgSend)(controller,sel_registerName("anisetteDataWithError:"),&error);
    NSUInteger mid=[((id(*)(id,SEL))objc_msgSend)(value,sel_registerName("machineID")) length];
    printf("AA389 sync ok=%d error=%ld mid_chars=%lu\n",value!=nil,(long)error.code,(unsigned long)mid);if(!value||error||!mid)return 3;
    dispatch_semaphore_t sem=dispatch_semaphore_create(0);__block BOOL ok=NO;
    ((void(*)(id,SEL,id,void(^)(id,NSError *)))objc_msgSend)(controller,sel_registerName("anisetteDataForURLRequest:completion:"),[NSURLRequest requestWithURL:[NSURL URLWithString:@"https://setup.icloud.com/"]],^(id d,NSError *e){ok=d&&!e;dispatch_semaphore_signal(sem);});
    if(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,12*NSEC_PER_SEC)) || !ok)return 4;puts("AA389 async ok=1");
    id provision=((id(*)(id,SEL,id))objc_msgSend)([objc_getClass("AADeviceProvisioningSession") alloc],sel_registerName("initWithDSID:"),@"0");
    NSDictionary *info=((id(*)(id,SEL))objc_msgSend)(provision,sel_registerName("deviceProvisioningInfo"));
    BOOL paired=[info[@"mid_data"] length]>0 && [info[@"otp_data"] length]>0;printf("AA389 device-info paired=%d\n",paired);if(!paired)return 5;
    id context=[[objc_getClass("AAURLSessionContext") alloc] init];ok=NO;
    ((void(*)(id,SEL,id,void(^)(id,NSError *)))objc_msgSend)(context,sel_registerName("_additionalAbsintheHeadersForData:completion:"),[NSData data],^(id h,NSError *e){ok=!h&&!e;dispatch_semaphore_signal(sem);});
    if(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,12*NSEC_PER_SEC)) || !ok)return 6;puts("AA389 hardware-signing omitted=1 callback=1");
    NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://setup.icloud.com/"]];
    ((void(*)(id,SEL))objc_msgSend)(request,sel_registerName("ak_addAnisetteHeaders"));
    BOOL headerPair=[[request valueForHTTPHeaderField:@"X-Apple-I-MD-M"] length]>0 && [[request valueForHTTPHeaderField:@"X-Apple-I-MD"] length]>0;
    printf("AA389 request-headers paired=%d\n",headerPair);if(!headerPair)return 7;
    ok=NO;((void(*)(id,SEL,void(^)(BOOL,NSError *)))objc_msgSend)(controller,sel_registerName("provisionWithCompletion:"),^(BOOL yes,NSError *e){ok=yes&&!e;dispatch_semaphore_signal(sem);});
    if(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,12*NSEC_PER_SEC)) || !ok)return 8;puts("AA389 provision callback=1");
    ok=NO;((void(*)(id,SEL,id,void(^)(BOOL,NSError *)))objc_msgSend)(controller,sel_registerName("syncWithSIMData:completion:"),nil,^(BOOL yes,NSError *e){ok=yes&&!e;dispatch_semaphore_signal(sem);});
    if(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,12*NSEC_PER_SEC)) || !ok)return 9;puts("AA389 sync callback=1");
    ok=NO;((void(*)(id,SEL,id,void(^)(id,NSError *)))objc_msgSend)(controller,sel_registerName("legacyAnisetteDataForDSID:withCompletion:"),@"0",^(id d,NSError *e){ok=d&&!e;dispatch_semaphore_signal(sem);});
    if(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,12*NSEC_PER_SEC)) || !ok)return 10;puts("AA389 legacy callback=1");
    Class fixtureCfgClass=nabu_runtime_class("NSURL","SessionConfiguration");
    id fixtureCfg=nabu_msg0(fixtureCfgClass,"ephemeralSessionConfiguration");
    ((void(*)(id,SEL,id))objc_msgSend)(fixtureCfg,sel_registerName("setProtocolClasses:"),@[NABURequestFixture.class]);
    Class fixtureSessionClass=nabu_runtime_class("NSURL","Session");
    id fixtureSession=((id(*)(id,SEL,id))objc_msgSend)(fixtureSessionClass,sel_registerName("sessionWithConfiguration:"),fixtureCfg);
    NSMutableURLRequest *fixture=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://setup.icloud.com/setup/signin/v2/login"]];fixture.HTTPMethod=@"POST";
    fixture.HTTPBody=[NSPropertyListSerialization dataWithPropertyList:@{@"protocolVersion":@"1",@"userInfo":@{@"timezone":@"UTC",@"language":@"en",@"client-id":@"synthetic"},@"delegates":@{}} format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];
    [fixture setValue:@"application/xml" forHTTPHeaderField:@"Content-Type"];ok=NO;
    id fixtureTask=((id(*)(id,SEL,id,void(^)(NSData *,NSURLResponse *,NSError *)))objc_msgSend)(fixtureSession,sel_registerName("dataTaskWithRequest:completionHandler:"),fixture,^(NSData *data,NSURLResponse *r,NSError *e){ok=!e && [(NSHTTPURLResponse *)r statusCode]==400 && data.length==0;dispatch_semaphore_signal(sem);});
    ((void(*)(id,SEL))objc_msgSend)(fixtureTask,sel_registerName("resume"));
    if(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,12*NSEC_PER_SEC))||!ok||final_callback_count!=1)return 11;
    ((void(*)(id,SEL))objc_msgSend)(fixtureSession,sel_registerName("finishTasksAndInvalidate"));puts("AA389 final-request fixture=1 callback=1 external_request=0");
    Class sessionClass=objc_getClass("AAURLSession");
    id native=((id(*)(id,SEL))objc_msgSend)(sessionClass,sel_registerName("sharedSession"));
    NSURLRequest *noCredentials=[NSURLRequest requestWithURL:[NSURL URLWithString:@"https://setup.icloud.com/setup/signin/v2/login"] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];ok=NO;
    id nativeTask=((id(*)(id,SEL,id,void(^)(NSData *,NSURLResponse *,NSError *)))objc_msgSend)(native,sel_registerName("dataTaskWithRequest:completion:"),noCredentials,^(NSData *data,NSURLResponse *r,NSError *e){(void)data;ok=[r isKindOfClass:NSHTTPURLResponse.class]&&!e;dispatch_semaphore_signal(sem);});
    ((void(*)(id,SEL))objc_msgSend)(nativeTask,sel_registerName("resume"));
    if(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,30*NSEC_PER_SEC))||!ok||native_callback_count<1)return 12;
    puts("AA389 native-session callback=1 external_GET=1 credentials=0");
    NSData *fixtureBody=[@"<plist><dict><key>probe</key><string>stream-length</string></dict></plist>" dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableURLRequest *streamFixture=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://setup.icloud.com/setup/signin/v2/login"]];
    streamFixture.HTTPMethod=@"POST";streamFixture.HTTPBodyStream=[NSInputStream inputStreamWithData:fixtureBody];
    [streamFixture setValue:@"3" forHTTPHeaderField:@"Content-Length"];
    NSInteger fixtureStreamStatus=streamFixture.HTTPBodyStream.streamStatus;
    NSData *rewrittenBody=nil;NSMutableURLRequest *rewritten=request_with_materialized_body_stream(streamFixture,&rewrittenBody);
    BOOL bodyMatches=rewritten && [rewritten.HTTPBody isEqual:fixtureBody];
    BOOL streamCleared=rewritten && rewritten.HTTPBodyStream==nil;
    BOOL lengthMatches=rewritten && [rewritten valueForHTTPHeaderField:@"Content-Length"].longLongValue==(long long)fixtureBody.length;
    BOOL outputMatches=[rewrittenBody isEqual:fixtureBody];
    BOOL streamOK=bodyMatches && streamCleared && lengthMatches && outputMatches;
    printf("AA389 body-stream-rewrite=%d input-status=%ld request-stream=%d rewritten=%d body=%d output=%d length=%d observed-length=%lld expected-length=%lu\n",
        streamOK,(long)fixtureStreamStatus,streamFixture.HTTPBodyStream!=nil,rewritten!=nil,bodyMatches,outputMatches,lengthMatches,
        rewritten?(long long)[rewritten valueForHTTPHeaderField:@"Content-Length"].longLongValue:-1,(unsigned long)fixtureBody.length);
    if(!streamOK)return 13;
    return 0;
}}
#endif
