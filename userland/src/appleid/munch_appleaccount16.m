/* munch: from buhuo666/xiaomi-pad5-nabu-ipad-os userland/common-mainline/nabu_appleaccount16.m (MIT, (c) 2026 buhuo666 and project contributors; see src/appleid/LICENSE.nabu). */
/* 20F66 Settings client compatibility from NX789J local Anisette/AppleAccount.
 * No account values, headers, request bodies or URLs are logged.
 */
#import <Foundation/Foundation.h>
#include <objc/runtime.h>
#include <objc/message.h>
#include <dlfcn.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>
#include <fcntl.h>
#include <mach-o/dyld.h>
#include <sys/stat.h>
#include <pthread.h>
#include <stdatomic.h>
#include <time.h>
#include <os/log.h>

static NSError *failure(NSInteger code){return [NSError errorWithDomain:@"org.nabu.AppleAccount16" code:code userInfo:nil];}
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
    os_log(OS_LOG_DEFAULT,"NABU AA16 anisette success=%{public}d error=%{public}ld",result!=nil,(long)e.code);return result;
}
static id fetch_error(id self,SEL cmd,BOOL provision,NSError **error){(void)provision;return data_error(self,cmd,error);}
static id request_error(id self,SEL cmd,id request,NSError **error){(void)request;return data_error(self,cmd,error);}
static void data_completion(id self,SEL cmd,void(^completion)(id,NSError *)){
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{@autoreleasepool{NSError *e=nil;id value=data_error(self,cmd,&e);completion(value,e);}});
}
static void request_completion(id self,SEL cmd,id request,void(^completion)(id,NSError *)){(void)request;data_completion(self,cmd,completion);}
static void fetch_completion(id self,SEL cmd,BOOL provision,void(^completion)(id,NSError *)){(void)provision;data_completion(self,cmd,completion);}
static void provision_completion(id self,SEL cmd,void(^completion)(BOOL,NSError *)){
    (void)cmd;
    if(!completion)return;
    id keptSelf=self;
    void(^cb)(BOOL,NSError *)=[completion copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{@autoreleasepool{
        NSError *error=nil;BOOL ok=local_headers(&error)!=nil;cb(ok,error);(void)keptSelf;
    }});
}
static void sync_completion(id self,SEL cmd,id sim,void(^completion)(BOOL,NSError *)){(void)sim;provision_completion(self,cmd,completion);}
static void add_headers(NSMutableURLRequest *self,SEL cmd){
    (void)cmd;NSError *error=nil;NSDictionary *value=local_headers(&error);
    for(NSString *key in value)if([value[key] isKindOfClass:NSString.class])[self setValue:value[key] forHTTPHeaderField:key];
    NSString *host=self.URL.host;
    BOOL apple=[host hasSuffix:@".apple.com"]||[host hasSuffix:@".apple.com.cn"]||[host hasSuffix:@".icloud.com"]||[host hasSuffix:@".icloud.com.cn"];
    os_log(OS_LOG_DEFAULT,"NABU AA16 request-headers host=%{public}s success=%{public}d error=%{public}ld",apple?host.UTF8String:"other",value!=nil,(long)error.code);
}
static id device_info(id self,SEL cmd){
    (void)cmd;Ivar dsid=class_getInstanceVariable(object_getClass(self),"_dsid");
    if(dsid && !object_getIvar(self,dsid))return nil;
    NSError *e=nil;NSDictionary *value=local_headers(&e);
    os_log(OS_LOG_DEFAULT,"NABU AA16 device-info success=%{public}d error=%{public}ld",value!=nil,(long)e.code);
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


/* On-device Absinthe/NAC HTTP client (127.0.0.1:19836/absinthe-sign) for munch_nacd
 * (ported from tiann/iauth 88c16e9b). Used when no external Mac bridge nac_signer.conf is present. */
static BOOL munch_nacd_available(void) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return NO;
    struct timeval tv = {.tv_sec = 1, .tv_usec = 0};
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));
    struct sockaddr_in sa = {
        .sin_len = sizeof(sa),
        .sin_family = AF_INET,
        .sin_port = htons(19836),
        .sin_addr = {.s_addr = htonl(INADDR_LOOPBACK)},
    };
    BOOL ok = (connect(fd, (struct sockaddr *)&sa, sizeof(sa)) == 0);
    close(fd);
    return ok;
}

static NSData *munch_nacd_http_sign(NSData *body) {
    if (!body || body.length == 0 || body.length > 65536) return nil;
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return nil;
    struct timeval tv = {.tv_sec = 20, .tv_usec = 0};
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));
    struct sockaddr_in sa = {
        .sin_len = sizeof(sa),
        .sin_family = AF_INET,
        .sin_port = htons(19836),
        .sin_addr = {.s_addr = htonl(INADDR_LOOPBACK)},
    };
    if (connect(fd, (struct sockaddr *)&sa, sizeof(sa)) != 0) { close(fd); return nil; }
    char hdr[256];
    int hlen = snprintf(hdr, sizeof(hdr),
        "POST /absinthe-sign HTTP/1.1\r\nHost: 127.0.0.1:19836\r\n"
        "Content-Type: application/octet-stream\r\nContent-Length: %lu\r\nConnection: close\r\n\r\n",
        (unsigned long)body.length);
    if (hlen <= 0 || (size_t)hlen >= sizeof(hdr) ||
        !nabu_nac_write_all(fd, hdr, (size_t)hlen) ||
        !nabu_nac_write_all(fd, body.bytes, body.length)) {
        close(fd);
        return nil;
    }
    NSMutableData *resp = [NSMutableData data];
    uint8_t buf[4096];
    for (;;) {
        ssize_t n = recv(fd, buf, sizeof(buf), 0);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) break;
        [resp appendBytes:buf length:(NSUInteger)n];
        if (resp.length > 32768) break;
    }
    close(fd);
    if (resp.length < 16) return nil;
    const char *p = (const char *)resp.bytes;
    if (strncmp(p, "HTTP/1.1 200", 12) != 0 && strncmp(p, "HTTP/1.0 200", 12) != 0) return nil;
    const char *sep = (const char *)memmem(p, resp.length, "\r\n\r\n", 4);
    if (!sep) return nil;
    size_t bodyOff = (size_t)(sep - p) + 4;
    if (bodyOff >= resp.length) return nil;
    size_t sigLen = resp.length - bodyOff;
    if (sigLen == 0 || sigLen > 16384) return nil;
    return [NSData dataWithBytes:(p + bodyOff) length:sigLen];
}

static void (*original_absinthe_headers)(id, SEL, id, void (^)(id, NSError *));
static void (*original_absinthe_sign)(id, SEL, NSData *, void (^)(NSData *, NSError *));

static void hook_absinthe_sign(id self, SEL cmd, NSData *data, void (^completion)(NSData *, NSError *)) {
    nabu_nac_conf_t conf;
    if (nabu_read_nac_conf(&conf) && completion && [data isKindOfClass:NSData.class] && data.length > 0) {
        id keptSelf = self;
        void (^cb)(NSData *, NSError *) = [completion copy];
        NSData *bodyCopy = [data copy];
        nabu_nac_conf_t confCopy = conf;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSData *sig = nabu_nac_bridge_sign(&confCopy, bodyCopy);
            os_log(OS_LOG_DEFAULT, "NABU AA16 nac-bridge ok=%{public}d in=%{public}lu out=%{public}lu",
                   sig != nil, (unsigned long)bodyCopy.length, (unsigned long)sig.length);
            cb(sig, nil);
            (void)keptSelf;
        });
        return;
    }
    if (completion && [data isKindOfClass:NSData.class] && data.length > 0 && munch_nacd_available()) {
        id keptSelf = self;
        void (^cb)(NSData *, NSError *) = [completion copy];
        NSData *bodyCopy = [data copy];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSData *sig = munch_nacd_http_sign(bodyCopy);
            os_log(OS_LOG_DEFAULT, "NABU AA16 munch-nacd ok=%{public}d in=%{public}lu out=%{public}lu",
                   sig != nil, (unsigned long)bodyCopy.length, (unsigned long)sig.length);
            cb(sig, nil);
            (void)keptSelf;
        });
        return;
    }
    if (original_absinthe_sign) {
        original_absinthe_sign(self, cmd, data, completion);
    } else if (completion) {
        completion(nil, nil);
    }
}

static void absinthe_headers(id self,SEL cmd,id data,void(^completion)(id,NSError *)){
    nabu_nac_conf_t conf;
    if((nabu_read_nac_conf(&conf) || munch_nacd_available()) && original_absinthe_headers){
        os_log(OS_LOG_DEFAULT,"NABU AA16 hardware-signing active=1");
        original_absinthe_headers(self,cmd,data,completion);
        return;
    }
    os_log(OS_LOG_DEFAULT,"NABU AA16 hardware-signing omitted=1");
    if(!completion)return;
    id keptSelf=self;
    void(^cb)(id,NSError *)=[completion copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{cb(nil,nil);(void)keptSelf;});
}

/* Ported from SunuWijaya/hakios-xiaomi-munch 8ee511be and 7561c780:
 * iOS 16.5 AAURLSessionContext uses _additionalAbsintheHeadersForRequest:completion:
 * (and newer variants use withFlowID:completion:); AKAbsintheSigner exposes
 * signatureForURLRequest[:completionHandler:]. Sign via bridge conf or munch_nacd. */
static void (*original_absinthe_headers_flow)(id, SEL, id, id, void (^)(NSDictionary *, NSError *));
static int g_late_absHdrFlow = 0;
static int g_late_akSync = 0;
static int g_late_akAsync = 0;
static int g_late_absReq = 0;

static NSData *munch_nac_sign_any(NSData *bodyCopy) {
    if (!bodyCopy || bodyCopy.length == 0) return nil;
    nabu_nac_conf_t conf;
    if (nabu_read_nac_conf(&conf)) {
        nabu_nac_conf_t confCopy = conf;
        NSData *sig = nabu_nac_bridge_sign(&confCopy, bodyCopy);
        os_log(OS_LOG_DEFAULT, "NABU AA16 nac-bridge ok=%{public}d in=%{public}lu out=%{public}lu",
               sig != nil, (unsigned long)bodyCopy.length, (unsigned long)sig.length);
        return sig;
    }
    NSData *sig = munch_nacd_http_sign(bodyCopy);
    os_log(OS_LOG_DEFAULT, "NABU AA16 munch-nacd ok=%{public}d in=%{public}lu out=%{public}lu",
           sig != nil, (unsigned long)bodyCopy.length, (unsigned long)sig.length);
    return sig;
}

static void absinthe_headers_flow(id self, SEL cmd, id data, id flowID, void (^completion)(NSDictionary *, NSError *)) {
    (void)cmd; (void)flowID;
    if (!completion) return;
    id keptSelf = self;
    void (^cb)(NSDictionary *, NSError *) = [completion copy];
    NSData *bodyCopy = [data isKindOfClass:NSData.class] ? [data copy] : [NSData data];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSData *sig = munch_nac_sign_any(bodyCopy);
            NSString *b64 = sig.length > 0 ? [sig base64EncodedStringWithOptions:0] : nil;
            os_log(OS_LOG_DEFAULT, "NABU AA16 hdrflow ok=%{public}d in=%{public}lu out=%{public}lu",
                   b64 != nil, (unsigned long)bodyCopy.length, (unsigned long)sig.length);
            cb(b64 ? @{@"X-MMe-Nas-Qualify": b64} : nil, nil);
            (void)keptSelf;
        }
    });
}

static void absinthe_headers_request(id self, SEL cmd, id arg, void (^completion)(id, NSError *)) {
    (void)cmd;
    NSData *body = [NSData data];
    if ([arg isKindOfClass:NSURLRequest.class]) {
        NSURLRequest *req = (NSURLRequest *)arg;
        if (req.HTTPBody) body = [req.HTTPBody copy];
    } else if ([arg isKindOfClass:NSData.class]) {
        body = [(NSData *)arg copy];
    }
    if (!completion) return;
    id keptSelf = self;
    void (^cb)(id, NSError *) = [completion copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSData *sig = munch_nac_sign_any(body);
            NSString *b64 = sig.length > 0 ? [sig base64EncodedStringWithOptions:0] : nil;
            os_log(OS_LOG_DEFAULT, "NABU AA16 hdrreq ok=%{public}d in=%{public}lu out=%{public}lu",
                   b64 != nil, (unsigned long)body.length, (unsigned long)sig.length);
            cb(b64 ? @{@"X-MMe-Nas-Qualify": b64} : nil, nil);
            (void)keptSelf;
        }
    });
}

static int nabu_hook_abs_request_classes(void) {
    SEL sel = sel_registerName("_additionalAbsintheHeadersForRequest:completion:");
    static const char *const kTargets[] = {
        "AAURLSessionContext",
        "AKAppleIDSigningController",
        "AKAppleIDSession",
        NULL
    };
    int hooked = 0;
    for (int t = 0; kTargets[t]; ++t) {
        Class cls = objc_getClass(kTargets[t]);
        if (!cls) continue;
        unsigned int mcount = 0;
        Method *methods = class_copyMethodList(cls, &mcount);
        if (!methods) continue;
        for (unsigned int j = 0; j < mcount; ++j) {
            if (method_getName(methods[j]) != sel) continue;
            if (method_getImplementation(methods[j]) == (IMP)absinthe_headers_request) continue;
            method_setImplementation(methods[j], (IMP)absinthe_headers_request);
            os_log(OS_LOG_DEFAULT, "NABU AA16 hooked-absreq class=%{public}s", kTargets[t]);
            ++hooked;
        }
        free(methods);
    }
    return hooked;
}

static NSString *ak_absinthe_sig_req(id self, SEL cmd, NSURLRequest *request) {
    (void)self; (void)cmd;
    NSData *body = ([request isKindOfClass:NSURLRequest.class] && request.HTTPBody) ? [request.HTTPBody copy] : [NSData data];
    NSData *sig = munch_nac_sign_any(body);
    return sig.length > 0 ? [sig base64EncodedStringWithOptions:0] : nil;
}

static void ak_absinthe_sig_req_comp(id self, SEL cmd, NSURLRequest *request, void (^completion)(NSString *, NSError *)) {
    (void)cmd;
    if (!completion) return;
    id keptSelf = self;
    void (^cb)(NSString *, NSError *) = [completion copy];
    NSData *bodyCopy = ([request isKindOfClass:NSURLRequest.class] && request.HTTPBody) ? [request.HTTPBody copy] : [NSData data];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSData *sig = munch_nac_sign_any(bodyCopy);
            cb(sig.length > 0 ? [sig base64EncodedStringWithOptions:0] : nil, nil);
            (void)keptSelf;
        }
    });
}

static void nabu_install_late_absinthe_hooks(void) {
    if (!g_late_absHdrFlow) {
        Method m = class_getInstanceMethod(objc_getClass("AAURLSessionContext"), sel_registerName("_additionalAbsintheHeadersForData:withFlowID:completion:"));
        if (m) { original_absinthe_headers_flow = (void *)method_setImplementation(m, (IMP)absinthe_headers_flow); g_late_absHdrFlow = 1; }
    }
    if (!g_late_akSync) {
        Method m = class_getInstanceMethod(objc_getClass("AKAbsintheSigner"), sel_registerName("signatureForURLRequest:"));
        if (m) { method_setImplementation(m, (IMP)ak_absinthe_sig_req); g_late_akSync = 1; }
    }
    if (!g_late_akAsync) {
        Method m = class_getInstanceMethod(objc_getClass("AKAbsintheSigner"), sel_registerName("signatureForURLRequest:completionHandler:"));
        if (m) { method_setImplementation(m, (IMP)ak_absinthe_sig_req_comp); g_late_akAsync = 1; }
    }
    if (!g_late_absReq && nabu_hook_abs_request_classes() > 0) g_late_absReq = 1;
}

/* Clean Sign-Out hooks (ported from tiann/iauth src/auth_compat.mm).
 * Installed with per-hook once-guards so late dyld loads pick up UI/accountsd classes
 * without changing nabu_appleaccount16_install()'s return count used by NABU_AA_TEST. */
static void nabu_signout_completed_restore(id self, SEL cmd, void (^cb)(BOOL)) {
    (void)self; (void)cmd;
    if (cb) cb(YES);
}
static BOOL nabu_signout_yes(id self, SEL cmd) { (void)self; (void)cmd; return YES; }
static BOOL nabu_signout_no(id self, SEL cmd) { (void)self; (void)cmd; return NO; }
static NSDictionary *nabu_signout_empty_dict(id self, SEL cmd) { (void)self; (void)cmd; return @{}; }

static BOOL (*orig_acd_can_remove)(id, SEL, id, id, NSError **);
static BOOL nabu_acd_can_remove(id self, SEL cmd, id account, id store, NSError **error) {
    NSError *localErr = nil;
    BOOL ok = orig_acd_can_remove ? orig_acd_can_remove(self, cmd, account, store, &localErr) : YES;
    if (!ok) {
        NSString *typeID = nil;
        if (account && [account respondsToSelector:sel_registerName("accountType")]) {
            id at = ((id(*)(id, SEL))objc_msgSend)(account, sel_registerName("accountType"));
            if (at && [at respondsToSelector:sel_registerName("identifier")]) {
                typeID = ((id(*)(id, SEL))objc_msgSend)(at, sel_registerName("identifier"));
            }
        }
        if ([typeID isEqual:@"com.apple.account.AppleAccount"] &&
            localErr && [localErr.domain isEqual:@"com.apple.accounts"] && localErr.code == 17) {
            os_log(OS_LOG_DEFAULT, "NABU AA16 signout-override acd-plugin-deny=1");
            if (error) *error = nil;
            return YES;
        }
    }
    if (error) *error = localErr;
    return ok;
}

static BOOL nabu_dead_plugin_can_remove(id self, SEL cmd, id account, id store, NSError **error) {
    (void)self; (void)cmd; (void)account; (void)store;
    if (error) *error = nil;
    return YES;
}
static BOOL nabu_br_will_change(id self, SEL cmd, id account, int type, id store, id oldAccount) {
    (void)self; (void)cmd; (void)account; (void)type; (void)store; (void)oldAccount;
    return NO;
}
static void nabu_br_did_change(id self, SEL cmd, id account, int type, id store, id oldAccount) {
    (void)self; (void)cmd; (void)account; (void)type; (void)store; (void)oldAccount;
}

/* Per-account renewal throttle in accountsd (ported from tiann/iauth dc9228b5):
 * blocks Find My background storms, caches recent renewals for 60s (max 5 answers before
 * ACAccountCredentialRenewResultRejected backoff), and strips ShouldForce from background daemons. */
static int64_t nabu_aa_monotonic_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000LL + (int64_t)(ts.tv_nsec / 1000000LL);
}

static NSString *nabu_acct_type_ident(id account) {
    if (!account || ![account respondsToSelector:sel_registerName("accountType")]) return nil;
    id at = ((id(*)(id, SEL))objc_msgSend)(account, sel_registerName("accountType"));
    if (!at || ![at respondsToSelector:sel_registerName("identifier")]) return nil;
    id ident = ((id(*)(id, SEL))objc_msgSend)(at, sel_registerName("identifier"));
    return [ident isKindOfClass:NSString.class] ? (NSString *)ident : nil;
}

static NSString *nabu_acct_parent_type_ident(id account) {
    if (!account || ![account respondsToSelector:sel_registerName("parentAccount")]) return nil;
    id parent = ((id(*)(id, SEL))objc_msgSend)(account, sel_registerName("parentAccount"));
    return nabu_acct_type_ident(parent);
}

static NSString *nabu_acct_ident(id account) {
    if (!account || ![account respondsToSelector:sel_registerName("identifier")]) return nil;
    id v = ((id(*)(id, SEL))objc_msgSend)(account, sel_registerName("identifier"));
    return ([v isKindOfClass:NSString.class] && [(NSString *)v length] > 0) ? [(NSString *)v copy] : nil;
}

static pthread_mutex_t g_aa_renew_mu = PTHREAD_MUTEX_INITIALIZER;
static NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *g_aa_renewed = nil;
static void (*orig_acd_renew)(id, SEL, id, id, id);

static void nabu_acd_renew(id self, SEL cmd, id account, id options, id comp) {
    NSString *acctType = nabu_acct_type_ident(account);
    NSString *parentType = nabu_acct_parent_type_ident(account);
    BOOL isAA = [acctType isEqual:@"com.apple.account.AppleAccount"] ||
                [parentType isEqual:@"com.apple.account.AppleAccount"] ||
                [acctType isEqual:@"com.apple.account.CloudKit"] ||
                [acctType isEqual:@"com.apple.account.DeviceLocator"] ||
                [acctType isEqual:@"com.apple.account.FindMyFriends"];
    if (isAA) {
        NSString *acctIdent = nabu_acct_ident(account);
        id client = [self respondsToSelector:sel_registerName("client")]
            ? ((id(*)(id, SEL))objc_msgSend)(self, sel_registerName("client")) : nil;
        NSString *bid = (client && [client respondsToSelector:sel_registerName("bundleID")])
            ? ((id(*)(id, SEL))objc_msgSend)(client, sel_registerName("bundleID")) : nil;
        NSString *cname = (client && [client respondsToSelector:sel_registerName("name")])
            ? ((id(*)(id, SEL))objc_msgSend)(client, sel_registerName("name")) : nil;
        NSString *clientTag = ([bid isKindOfClass:NSString.class] && bid.length > 0) ? [bid copy]
                            : (([cname isKindOfClass:NSString.class] && cname.length > 0) ? [cname copy] : @"unknown");
        const char *cstr = clientTag.UTF8String ?: "unknown";
        BOOL isFindMy = (strstr(cstr, "findmy") != NULL || strstr(cstr, "searchpartyd") != NULL);
        BOOL isInteractive = (strstr(cstr, "Preferences") != NULL || strstr(cstr, "Setup") != NULL ||
                              strstr(cstr, "PurpleBuddy") != NULL || strstr(cstr, "AppleID") != NULL);
        if (isFindMy) {
            if (comp) {
                void (^cb)(NSNumber *, NSError *) = comp;
                cb(@1, nil);
            }
            return;
        }
        if (!isInteractive) {
            pthread_mutex_lock(&g_aa_renew_mu);
            NSArray<NSNumber *> *last = acctIdent ? g_aa_renewed[acctIdent] : nil;
            BOOL recent = (last != nil && nabu_aa_monotonic_ms() - last[0].longLongValue < 60000LL);
            long long answers = recent ? last[1].longLongValue + 1 : 0;
            if (recent && acctIdent) g_aa_renewed[acctIdent] = @[ last[0], @(answers) ];
            pthread_mutex_unlock(&g_aa_renew_mu);
            if (recent) {
                if (comp) {
                    void (^cb)(NSNumber *, NSError *) = comp;
                    cb(@(answers <= 5 ? 0 : 1), nil);
                }
                return;
            }
            if ([options isKindOfClass:NSDictionary.class] && ((NSDictionary *)options)[@"ShouldForce"]) {
                NSMutableDictionary *m = [(NSDictionary *)options mutableCopy];
                [m removeObjectForKey:@"ShouldForce"];
                options = m;
            }
        }
        void (^origCb)(NSNumber *, NSError *) = comp;
        void (^wrap)(NSNumber *, NSError *) = ^(NSNumber *resObj, NSError *err) {
            long rv = [resObj respondsToSelector:@selector(longValue)] ? [resObj longValue] : -1L;
            if (rv == 0L && acctIdent) {
                pthread_mutex_lock(&g_aa_renew_mu);
                if (!g_aa_renewed) g_aa_renewed = [NSMutableDictionary dictionaryWithCapacity:4];
                g_aa_renewed[acctIdent] = @[ @(nabu_aa_monotonic_ms()), @0 ];
                pthread_mutex_unlock(&g_aa_renew_mu);
            }
            if (origCb) origCb(resObj, err);
        };
        if (orig_acd_renew) orig_acd_renew(self, cmd, account, options, wrap);
        return;
    }
    if (orig_acd_renew) orig_acd_renew(self, cmd, account, options, comp);
}

/* IDSSignInController & AIDAServiceOwnersManager (Preferences): avoid 180s APNs stall
 * when signing into iCloud on non-SEP hardware without iMessage/FaceTime push registration. */
static double (*orig_ids_signin_timeout)(id, SEL);
static double nabu_ids_signin_timeout(id self, SEL cmd) {
    double orig = orig_ids_signin_timeout ? orig_ids_signin_timeout(self, cmd) : 5.0;
    return (orig > 5.0 || orig <= 0.0) ? 5.0 : orig;
}

static void (*orig_ids_signin_cred)(id, SEL, id, id, unsigned long long, BOOL, id);
static void nabu_ids_signin_cred(id self, SEL cmd, id user, id cred, unsigned long long svc, BOOL waitReg, id comp) {
    if (waitReg) os_log(OS_LOG_DEFAULT, "NABU AA16 ids-signin svc=%{public}llu wait=0", svc);
    if (orig_ids_signin_cred) orig_ids_signin_cred(self, cmd, user, cred, svc, NO, comp);
}

static void (*orig_ids_signin_user)(id, SEL, id, unsigned long long, BOOL, id);
static void nabu_ids_signin_user(id self, SEL cmd, id user, unsigned long long svc, BOOL waitReg, id comp) {
    if (waitReg) os_log(OS_LOG_DEFAULT, "NABU AA16 ids-signin-nocred svc=%{public}llu wait=0", svc);
    if (orig_ids_signin_user) orig_ids_signin_user(self, cmd, user, svc, NO, comp);
}

static void (*orig_aida_signin_svc)(id, SEL, id, id, id);
static void nabu_aida_signin_svc(id self, SEL cmd, id service, id ctx, id comp) {
    NSString *svcName = [service isKindOfClass:NSString.class] ? [(NSString *)service copy] : @"?";
    int64_t t0 = nabu_aa_monotonic_ms();
    void (^origCb)(BOOL, NSError *) = comp;
    void (^wrap)(BOOL, NSError *) = ^(BOOL ok, NSError *err) {
        long long ms = (long long)(nabu_aa_monotonic_ms() - t0);
        os_log(OS_LOG_DEFAULT, "NABU AA16 aida-signin svc=%{public}s ok=%{public}d err=%{public}ld ms=%{public}lld",
            svcName.UTF8String ?: "?", ok ? 1 : 0, err ? (long)err.code : 0L, ms);
        if (origCb) origCb(ok, err);
    };
    if (orig_aida_signin_svc) orig_aida_signin_svc(self, cmd, service, ctx, wrap);
}

/* RUIHTTPRequest (RemoteUI): align webview/Terms/2FA requests to provisioned GSA identity. */
static void nabu_align_webview_mreq(NSMutableURLRequest *req, const char *tag);
static void (*orig_aa_rui_load)(id, SEL, NSMutableURLRequest *);
static void nabu_aa_rui_load(id self, SEL cmd, NSMutableURLRequest *req) {
    nabu_align_webview_mreq(req, "rui_load");
    if (orig_aa_rui_load) orig_aa_rui_load(self, cmd, req);
}
static void (*orig_aa_rui_load_main)(id, SEL, NSMutableURLRequest *);
static void nabu_aa_rui_load_main(id self, SEL cmd, NSMutableURLRequest *req) {
    nabu_align_webview_mreq(req, "rui_main");
    if (orig_aa_rui_load_main) orig_aa_rui_load_main(self, cmd, req);
}

static void nabu_install_signout_hooks(void) {
    const char *p = getprogname();
    if (!p) return;
    unsigned added = 0;
    BOOL is_ui = (!strcmp(p, "Preferences") || !strcmp(p, "AppleIDSettings") ||
                  !strcmp(p, "AppleAccountUIService") || !strcmp(p, "AppleIDSetupUIService"));
    BOOL is_prefs = (!strcmp(p, "Preferences"));
    BOOL is_accountsd = (!strcmp(p, "accountsd"));
    {
        static int h_rui1, h_rui2;
        if (!h_rui1) {
            Method m = class_getInstanceMethod(objc_getClass("RUIHTTPRequest"), sel_registerName("loadRequest:"));
            if (m) { orig_aa_rui_load = (void *)method_setImplementation(m, (IMP)nabu_aa_rui_load); h_rui1 = 1; added++; }
        }
        if (!h_rui2) {
            Method m = class_getInstanceMethod(objc_getClass("RUIHTTPRequest"), sel_registerName("_loadRequestMain:"));
            if (m) { orig_aa_rui_load_main = (void *)method_setImplementation(m, (IMP)nabu_aa_rui_load_main); h_rui2 = 1; added++; }
        }
    }
    if (is_prefs) {
        static int h_ids_to, h_ids_cred, h_ids_user, h_aida_svc;
        if (!h_ids_to) {
            Method m = class_getInstanceMethod(objc_getClass("IDSSignInController"), sel_registerName("signInTimeout"));
            if (m) { orig_ids_signin_timeout = (void *)method_setImplementation(m, (IMP)nabu_ids_signin_timeout); h_ids_to = 1; added++; }
        }
        if (!h_ids_cred) {
            Method m = class_getInstanceMethod(objc_getClass("IDSSignInController"), sel_registerName("signInUsername:withProvidedCredential:onService:waitUntilRegistered:completion:"));
            if (m) { orig_ids_signin_cred = (void *)method_setImplementation(m, (IMP)nabu_ids_signin_cred); h_ids_cred = 1; added++; }
        }
        if (!h_ids_user) {
            Method m = class_getInstanceMethod(objc_getClass("IDSSignInController"), sel_registerName("signInUsername:onService:waitUntilRegistered:withCompletion:"));
            if (m) { orig_ids_signin_user = (void *)method_setImplementation(m, (IMP)nabu_ids_signin_user); h_ids_user = 1; added++; }
        }
        if (!h_aida_svc) {
            Method m = class_getInstanceMethod(objc_getClass("AIDAServiceOwnersManager"), sel_registerName("signInService:withContext:completion:"));
            if (m) { orig_aida_signin_svc = (void *)method_setImplementation(m, (IMP)nabu_aida_signin_svc); h_aida_svc = 1; added++; }
        }
    }
    if (is_ui) {
        static int h_restore, h_loc_known, h_loc_en, h_ff_better, h_ff_redesign, h_dc_opts;
        if (!h_restore) {
            Method m = class_getInstanceMethod(objc_getClass("AAUISignOutFlowControllerDelegate"), sel_registerName("_completedRestoreFromiCloud:"));
            if (m) { method_setImplementation(m, (IMP)nabu_signout_completed_restore); h_restore = 1; added++; }
        }
        if (!h_loc_known) {
            Method m = class_getInstanceMethod(objc_getClass("AAUIDeviceLocatorService"), sel_registerName("isStateKnown"));
            if (m) { method_setImplementation(m, (IMP)nabu_signout_yes); h_loc_known = 1; added++; }
        }
        if (!h_loc_en) {
            Method m = class_getInstanceMethod(objc_getClass("AAUIDeviceLocatorService"), sel_registerName("isEnabled"));
            if (m) { method_setImplementation(m, (IMP)nabu_signout_no); h_loc_en = 1; added++; }
        }
        if (!h_ff_better) {
            Method m = class_getClassMethod(objc_getClass("AAFeatureFlags"), sel_registerName("isBetterSignOutEnabled"));
            if (m) { method_setImplementation(m, (IMP)nabu_signout_no); h_ff_better = 1; added++; }
        }
        if (!h_ff_redesign) {
            Method m = class_getClassMethod(objc_getClass("AAUIFeatureFlags"), sel_registerName("isSignOutRedesignEnabled"));
            if (m) { method_setImplementation(m, (IMP)nabu_signout_no); h_ff_redesign = 1; added++; }
        }
        if (!h_dc_opts) {
            Method m = class_getInstanceMethod(objc_getClass("AAUISignOutController"), sel_registerName("_dataclassOptions"));
            if (m) { method_setImplementation(m, (IMP)nabu_signout_empty_dict); h_dc_opts = 1; added++; }
        }
    }
    if (is_accountsd) {
        static int h_acd_rm, h_acd_renew;
        if (!h_acd_rm) {
            Method m = class_getInstanceMethod(objc_getClass("ACDAccountNotifier"), sel_registerName("canRemoveAccount:inStore:error:"));
            if (m) { orig_acd_can_remove = (void *)method_setImplementation(m, (IMP)nabu_acd_can_remove); h_acd_rm = 1; added++; }
        }
        if (!h_acd_renew) {
            Method m = class_getInstanceMethod(objc_getClass("ACDAccountStore"), sel_registerName("renewCredentialsForAccount:options:completion:"));
            if (m) { orig_acd_renew = (void *)method_setImplementation(m, (IMP)nabu_acd_renew); h_acd_renew = 1; added++; }
        }
        /* Short-circuit AccountNotificationPlugins whose target daemons (homed, bird, passd,
         * NPKCompanionAgent, backupd, identityservicesd, searchpartyd) are not running on HakiOS,
         * preventing 40+ XPC retries that stall "Removing iCloud Data..." during sign-out. */
        static const char *const kDeadPlugins[] = {
            "BRAccountNotificationPlugin",
            "HomeKitNotificationPlugin",
            "PassbookAccountChangeObserver",
            "NPKAccountChangeObserver",
            "ACDatabaseBackupNotificationPlugin",
            "IDSAccountNotificationDelegate",
            "FindMyDeviceAccountNotificationPlugin",
        };
        static uint8_t h_dead[7];
        for (size_t i = 0; i < sizeof(kDeadPlugins) / sizeof(kDeadPlugins[0]); i++) {
            if (h_dead[i]) continue;
            Class cls = objc_getClass(kDeadPlugins[i]);
            if (!cls) continue;
            h_dead[i] = 1;
            Method mc = class_getInstanceMethod(cls, sel_registerName("canRemoveAccount:inStore:error:"));
            if (mc) { method_setImplementation(mc, (IMP)nabu_dead_plugin_can_remove); added++; }
            Method mw = class_getInstanceMethod(cls, sel_registerName("account:willChangeWithType:inStore:oldAccount:"));
            if (mw) { method_setImplementation(mw, (IMP)nabu_br_will_change); added++; }
            Method md = class_getInstanceMethod(cls, sel_registerName("account:didChangeWithType:inStore:oldAccount:"));
            if (md) { method_setImplementation(md, (IMP)nabu_br_did_change); added++; }
        }
    }
    if (added > 0) {
        os_log(OS_LOG_DEFAULT, "NABU AA16 signout-hooks added=%{public}u proc=%{public}s", added, p);
    }
}

static void nabu_on_image_added(const struct mach_header *hdr, intptr_t slide) {
    (void)hdr; (void)slide;
    nabu_install_late_absinthe_hooks();
    nabu_install_signout_hooks();
}
static void (*original_done)(id,SEL,id,id,id);
static void final_request_diagnostic(NSURLRequest *request){
    NSDictionary *headers=request.allHTTPHeaderFields;
    NSData *raw=request.HTTPBody;NSPropertyListFormat format=0;
    id parsed=raw?[NSPropertyListSerialization propertyListWithData:raw options:NSPropertyListImmutable format:&format error:NULL]:nil;
    NSDictionary *body=[parsed isKindOfClass:NSDictionary.class]?parsed:nil;
    NSDictionary *user=[body[@"userInfo"] isKindOfClass:NSDictionary.class]?body[@"userInfo"]:nil;
    NSUInteger invalid=0,total=0;
    NSArray *sortedKeys=[headers.allKeys sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
    for(NSString *key in sortedKeys){
        NSString *v=headers[key];total+=key.length+v.length;
        if([v rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"\r\n"]].location!=NSNotFound)++invalid;
        os_log(OS_LOG_DEFAULT,"NABU AA16 final-all-header name=%{public}s bytes=%{public}lu",key.UTF8String,(unsigned long)v.length);
    }
    os_log(OS_LOG_DEFAULT,"NABU AA16 final-shape post=%{public}d endpoint=%{public}d query=%{public}d body_bytes=%{public}lu stream=%{public}d format=%{public}lu header_bytes=%{public}lu invalid_headers=%{public}lu",[request.HTTPMethod isEqual:@"POST"],[request.URL.path isEqual:@"/setup/signin/v2/login"],request.URL.query.length>0,(unsigned long)raw.length,request.HTTPBodyStream!=nil,(unsigned long)format,(unsigned long)total,(unsigned long)invalid);
    for(NSString *key in @[@"protocolVersion",@"userInfo",@"delegates"])
        os_log(OS_LOG_DEFAULT,"NABU AA16 final-body name=%{public}s present=%{public}d",key.UTF8String,body[key]!=nil);
    for(NSString *key in @[@"timezone",@"language",@"client-id"])
        os_log(OS_LOG_DEFAULT,"NABU AA16 final-user name=%{public}s present=%{public}d",key.UTF8String,user[key]!=nil);
    for(NSString *key in @[@"X-Apple-MD",@"X-Apple-MD-M",@"X-Apple-I-MD",@"X-Apple-I-MD-M",@"X-Apple-I-MD-RINFO",@"X-Mme-Device-Id",@"X-Mme-Client-Info",@"X-MMe-Nas-E",@"Authorization",@"Content-Type",@"Content-Length",@"Transfer-Encoding",@"User-Agent"]){
        NSString *v=[request valueForHTTPHeaderField:key];
        os_log(OS_LOG_DEFAULT,"NABU AA16 final-field name=%{public}s present=%{public}d bytes=%{public}lu comma=%{public}d",key.UTF8String,v!=nil,(unsigned long)v.length,[v containsString:@","]);
    }
    NSString *mid=[request valueForHTTPHeaderField:@"X-Apple-MD-M"],*imid=[request valueForHTTPHeaderField:@"X-Apple-I-MD-M"];
    NSString *otp=[request valueForHTTPHeaderField:@"X-Apple-MD"],*iotp=[request valueForHTTPHeaderField:@"X-Apple-I-MD"];
    NSString *ci=[request valueForHTTPHeaderField:@"X-Mme-Client-Info"],*contentLength=[request valueForHTTPHeaderField:@"Content-Length"];
    os_log(OS_LOG_DEFAULT,"NABU AA16 final-pairs mid_equal=%{public}d otp_equal=%{public}d client_null=%{public}d content_length_match=%{public}d xml_type=%{public}d",mid&&imid&&[mid isEqual:imid],otp&&iotp&&[otp isEqual:iotp],[ci containsString:@"(null)"],!contentLength||contentLength.longLongValue==(long long)raw.length,[[request valueForHTTPHeaderField:@"Content-Type"] isEqual:@"application/xml"]);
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
    os_log(OS_LOG_DEFAULT,"NABU AA16 body-rewrite endpoint=1 stream=1 entry=%{public}s body_bytes=%{public}lu content_length_set=1",entry,(unsigned long)body.length);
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
    os_log(OS_LOG_DEFAULT,"NABU AA16 enqueue-entry post=%{public}d endpoint=%{public}d body_bytes=%{public}lu stream=%{public}d content_length_present=%{public}d content_length_value=%{public}lld",
        [request.HTTPMethod isEqual:@"POST"],login,(unsigned long)body.length,request.HTTPBodyStream!=nil,contentLength!=nil,(long long)contentLength.longLongValue);
    if(login && request.HTTPBodyStream){
        NSData *streamBody=nil;NSMutableURLRequest *fixed=request_with_materialized_body_stream(request,&streamBody);
        if(fixed){
            os_log(OS_LOG_DEFAULT,"NABU AA16 body-rewrite endpoint=1 entry=enqueue stream=1 body_bytes=%{public}lu content_length_set=1",(unsigned long)streamBody.length);
            request=fixed;
        }
    }else if(login && body && contentLength && contentLength.longLongValue!=(long long)body.length){
        NSMutableURLRequest *fixed=[request mutableCopy];
        [fixed setValue:[NSString stringWithFormat:@"%lu",(unsigned long)body.length] forHTTPHeaderField:@"Content-Length"];
        os_log(OS_LOG_DEFAULT,"NABU AA16 body-rewrite endpoint=1 entry=enqueue stream=0 body_bytes=%{public}lu content_length_set=1",(unsigned long)body.length);
        request=fixed;
    }
    return original_aa_enqueue(self,cmd,request,completion);
}

static id task_with_request(id self,SEL cmd,NSURLRequest *request,void(^completion)(NSData *,NSURLResponse *,NSError *)){
    if(![request.URL.host isEqual:@"setup.icloud.com"] || ![request.URL.path isEqual:@"/setup/signin/v2/login"] || !completion)return original_task(self,cmd,request,completion);
    __block __weak NSURLSessionTask *observed=nil;
    id task=original_task(self,cmd,request,^(NSData *data,NSURLResponse *response,NSError *error){
#ifdef NABU_AA_TEST
        ++final_callback_count;
#endif
        final_request_diagnostic(observed.currentRequest?:request);
        long httpSt=(long)[(NSHTTPURLResponse *)response statusCode];
        os_log(OS_LOG_DEFAULT,"NABU AA16 final-response status=%{public}ld body_bytes=%{public}lu error=%{public}ld",httpSt,(unsigned long)data.length,(long)error.code);
        if(httpSt!=200 && data.length>0){
            NSString *rc=[(NSHTTPURLResponse *)response valueForHTTPHeaderField:@"x-apple-reason-code"]?:@"none";
            os_log(OS_LOG_DEFAULT,"NABU AA16 err-reason code=%{public}s",rc.UTF8String?:"none");
            id pl=[NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:nil];
            if([pl isKindOfClass:NSDictionary.class]){
                NSDictionary *pd=(NSDictionary *)pl;
                for(NSString *ek in @[@"status",@"status-message",@"ErrorID",@"description",@"title",@"message"]){
                    id ev=pd[ek];
                    if(ev) os_log(OS_LOG_DEFAULT,"NABU AA16 err-field key=%{public}s val=%{public}s",ek.UTF8String,[[ev description] UTF8String]?:"");
                }
            }
        }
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
            os_log(OS_LOG_DEFAULT,"NABU AA16 resp-header name=%{public}s bytes=%{public}lu val=%{public}s",k.UTF8String,(unsigned long)v.length,v.UTF8String);
        }else{
            os_log(OS_LOG_DEFAULT,"NABU AA16 resp-header name=%{public}s bytes=%{public}lu",k.UTF8String,(unsigned long)v.length);
        }
    }
}
static void session_end(id self,SEL cmd,id session,NSURLSessionTask *task,NSError *error){
    NSURLRequest *request=task.currentRequest?:task.originalRequest;
    if([request.URL.host isEqual:@"setup.icloud.com"]){
#ifdef NABU_AA_TEST
        ++native_callback_count;
#endif
        final_request_diagnostic(request);
        response_headers_diagnostic(task.response);
        os_log(OS_LOG_DEFAULT,"NABU AA16 final-response status=%{public}ld body_bytes=%{public}lld error=%{public}ld",(long)[(NSHTTPURLResponse *)task.response statusCode],task.countOfBytesReceived,(long)error.code);
    }
    original_session_end(self,cmd,session,task,error);
}
static void response_diagnostic(NSData *data,NSInteger status){
    id object=data?[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL]:nil;
    if(!object && data)object=[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    NSDictionary *value=[object isKindOfClass:NSDictionary.class]?object:nil;
    os_log(OS_LOG_DEFAULT,"NABU AA16 response-summary status=%{public}ld bytes=%{public}lu dictionary=%{public}d",(long)status,(unsigned long)data.length,value!=nil);
    for(NSString *key in @[@"status",@"statusCode",@"errorCode",@"code",@"error"]){
        id v=value[key];
        if([v isKindOfClass:NSNumber.class])os_log(OS_LOG_DEFAULT,"NABU AA16 response-code field=%{public}s code=%{public}ld",key.UTF8String,(long)[v integerValue]);
        else if([v isKindOfClass:NSString.class]){
            NSScanner *scanner=[NSScanner scannerWithString:v];NSInteger number=0;
            if([scanner scanInteger:&number] && scanner.isAtEnd)os_log(OS_LOG_DEFAULT,"NABU AA16 response-code field=%{public}s code=%{public}ld",key.UTF8String,(long)number);
        }
    }
    NSString *description=[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding].lowercaseString;
    for(NSString *marker in @[@"invalid token",@"invalid request",@"bad request",@"missing",@"authentication",@"anisette",@"machine",@"serial",@"device",@"unsupported",@"region",@"china",@"terms",@"privacy",@"upgrade",@"account",@"password"]){
        if([description containsString:marker])os_log(OS_LOG_DEFAULT,"NABU AA16 response-marker category=%{public}s",marker.UTF8String);
    }
}
static void completed(id self,SEL cmd,NSData *data,NSURLResponse *response,NSError *error){
    NSString *host=response.URL.host;
    if(!host)host=[NSURL URLWithString:((id(*)(id,SEL))objc_msgSend)(self,sel_registerName("urlString"))].host;
    BOOL apple=[host hasSuffix:@".apple.com"] || [host hasSuffix:@".icloud.com"] || [host hasSuffix:@".apple.com.cn"] || [host hasSuffix:@".icloud.com.cn"];
    os_log(OS_LOG_DEFAULT,"NABU AA16 request-complete class=%{public}s host=%{public}s status=%{public}ld error=%{public}ld",class_getName(object_getClass(self)),apple?host.UTF8String:"other",(long)[(NSHTTPURLResponse *)response statusCode],(long)error.code);
    if([(NSHTTPURLResponse *)response statusCode]>=400)response_diagnostic(data,[(NSHTTPURLResponse *)response statusCode]);
    original_done(self,cmd,data,response,error);
}
static BOOL nabu_is_icloud_host(NSString *host) {
    if (![host isKindOfClass:NSString.class] || !host.length) return NO;
    return [host isEqual:@"setup.icloud.com"] || [host isEqual:@"setup.icloud.com.cn"] ||
           [host hasSuffix:@".icloud.com"] || [host hasSuffix:@".icloud.com.cn"] ||
           [host hasSuffix:@".apple.com"] || [host hasSuffix:@".apple.com.cn"];
}

/* Ported from GIT-LINCC/nx789j-hakios-ios26 64426ec1: strict HTTPS-only password-free
 * RFC 3986 userinfo@*.icloud.com matcher for CoreDAV daemons (dataaccessd / calaccessd).
 */
static BOOL rw_proc_is_dav_daemon(const char *proc) {
    if (!proc || !proc[0]) return NO;
    return strcmp(proc, "dataaccessd") == 0 || strcmp(proc, "calaccessd") == 0;
}

static unsigned char rw_aa_ascii_tolower(unsigned char c) {
    return (c >= 'A' && c <= 'Z') ? (unsigned char)(c + ('a' - 'A')) : c;
}

static BOOL rw_url_is_icloud_dav_host(const char *url) {
    if (!url || !url[0]) return NO;
    static const char k_https[] = "https://";
    const size_t slen = sizeof(k_https) - 1u;
    for (size_t i = 0u; i < slen; i++) {
        if (url[i] == '\0' || rw_aa_ascii_tolower((unsigned char)url[i]) != (unsigned char)k_https[i]) {
            return NO;
        }
    }
    const char *p = url + slen;
    const char *at = NULL;
    size_t auth_len = 0u;
    while (p[auth_len] != '\0' && p[auth_len] != '/' && p[auth_len] != '?') {
        unsigned char c = (unsigned char)p[auth_len];
        if (auth_len >= 384u || c <= 0x20u || c >= 0x7fu || c == '\\' || c == '#') return NO;
        if (c == '@') {
            if (at != NULL) return NO;
            at = p + auth_len;
        }
        auth_len++;
    }
    const char *host_start = p;
    if (at != NULL) {
        size_t ulen = (size_t)(at - p);
        if (ulen == 0u || ulen > 256u) return NO;
        for (size_t i = 0u; i < ulen; i++) {
            unsigned char c = (unsigned char)p[i];
            BOOL ok = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') ||
                      (c >= '0' && c <= '9') || c == '.' || c == '-' ||
                      c == '_' || c == '~' || c == '%' || c == '+' ||
                      c == '!' || c == '$' || c == '&' || c == '\'' ||
                      c == '(' || c == ')' || c == '*' || c == ',' ||
                      c == ';' || c == '=';
            if (!ok) return NO; /* rejects ':' password or invalid chars */
        }
        host_start = at + 1;
    }
    const char *host_end = host_start;
    while (*host_end && *host_end != ':' && *host_end != '/' && *host_end != '?') host_end++;
    if (*host_end == ':' && strncmp(host_end, ":443", 4) != 0) return NO;
    size_t hlen = (size_t)(host_end - host_start);
    if (hlen == 0u || hlen > 253u) return NO;
    char hbuf[256];
    for (size_t i = 0u; i < hlen; i++) hbuf[i] = (char)rw_aa_ascii_tolower((unsigned char)host_start[i]);
    hbuf[hlen] = '\0';
    NSString *hstr = [NSString stringWithUTF8String:hbuf];
    return [hstr isEqual:@"setup.icloud.com"] || [hstr isEqual:@"setup.icloud.com.cn"] ||
           [hstr hasSuffix:@".icloud.com"] || [hstr hasSuffix:@".icloud.com.cn"];
}

static BOOL nabu_url_is_icloud_for_proc(NSURL *url) {
    if (!url) return NO;
    if (rw_proc_is_dav_daemon(getprogname())) {
        const char *u = url.absoluteString.UTF8String;
        return u != NULL && rw_url_is_icloud_dav_host(u);
    }
    return nabu_is_icloud_host(url.host);
}

static void nabu_dict_set_ci(NSMutableDictionary *d, NSString *name, NSString *val) {
    if (!d || !name.length || ![val isKindOfClass:NSString.class] || !val.length) return;
    for (NSString *k in [d.allKeys copy]) {
        if ([k isKindOfClass:NSString.class] && [k caseInsensitiveCompare:name] == NSOrderedSame) {
            [d removeObjectForKey:k];
        }
    }
    d[name] = val;
}

static BOOL nabu_want_mac_client_info(void) {
    FILE *f = fopen("/private/var/nabu_auth/gsa_mac_ci", "r");
    if (!f) return YES;
    int ch = fgetc(f);
    fclose(f);
    return ch != '0';
}

static void nabu_align_icloud_mreq(NSMutableURLRequest *mreq, const char *tag) {
    if (!mreq || !nabu_url_is_icloud_for_proc(mreq.URL)) return;
    NSError *err = nil;
    NSDictionary *h = local_headers(&err);
    NSString *ci = h[@"X-Munch-GSA-Client-Info"] ?: h[@"X-MMe-Client-Info"];
    NSString *did = h[@"X-Mme-Device-Id"];
    NSString *lu = h[@"X-Apple-I-MD-LU"];
    NSString *srl = h[@"X-Apple-I-SRL-NO"];
    NSString *md = h[@"X-Apple-I-MD"];
    NSString *mdm = h[@"X-Apple-I-MD-M"];
    if (![did isKindOfClass:NSString.class] || !did.length) return;
    BOOL useMacCi = nabu_want_mac_client_info() && [ci isKindOfClass:NSString.class] && ci.length > 0;
    if (useMacCi) {
        [mreq setValue:ci forHTTPHeaderField:@"X-MMe-Client-Info"];
        if ([mreq valueForHTTPHeaderField:@"X-Apple-Client-Info"]) {
            [mreq setValue:ci forHTTPHeaderField:@"X-Apple-Client-Info"];
        }
    }
    [mreq setValue:did forHTTPHeaderField:@"X-Mme-Device-Id"];
    [mreq setValue:did forHTTPHeaderField:@"Device-UDID"];
    [mreq setValue:did forHTTPHeaderField:@"X-Apple-I-Provisioning-Device-Id"];
    if ([mreq valueForHTTPHeaderField:@"X-Client-UDID"]) [mreq setValue:did forHTTPHeaderField:@"X-Client-UDID"];
    if ([mreq valueForHTTPHeaderField:@"X-Apple-Device-Id"]) [mreq setValue:did forHTTPHeaderField:@"X-Apple-Device-Id"];
    if ([lu isKindOfClass:NSString.class] && lu.length) [mreq setValue:lu forHTTPHeaderField:@"X-Apple-I-MD-LU"];
    if ([srl isKindOfClass:NSString.class] && srl.length) [mreq setValue:srl forHTTPHeaderField:@"X-Apple-I-SRL-NO"];
    if ([md isKindOfClass:NSString.class] && md.length && [mdm isKindOfClass:NSString.class] && mdm.length) {
        [mreq setValue:md forHTTPHeaderField:@"X-Apple-MD"];
        [mreq setValue:mdm forHTTPHeaderField:@"X-Apple-MD-M"];
    }
    os_log(OS_LOG_DEFAULT, "NABU AA16 aligned tag=%{public}s mac_ci=%{public}d did=%{public}lu srl=%{public}lu",
           tag, useMacCi ? 1 : 0, (unsigned long)did.length, (unsigned long)srl.length);
}

static id (*original_aa_base_request)(id, SEL);
static id aa_base_request(id self, SEL cmd) {
    id reqObj = original_aa_base_request ? original_aa_base_request(self, cmd) : nil;
    if (![reqObj isKindOfClass:NSURLRequest.class]) return reqObj;
    NSURLRequest *req = (NSURLRequest *)reqObj;
    if (!nabu_url_is_icloud_for_proc(req.URL)) return reqObj;
    NSMutableURLRequest *mreq = [req isKindOfClass:NSMutableURLRequest.class]
        ? (NSMutableURLRequest *)req
        : [req mutableCopy];
    if (mreq) nabu_align_icloud_mreq(mreq, "AAReq");
    return mreq ?: reqObj;
}

static id (*original_login_request)(id,SEL);
static id login_request(id self,SEL cmd){
    NSURLRequest *request=original_login_request(self,cmd);
    if([request isKindOfClass:NSURLRequest.class]){
        NSMutableURLRequest *mreq=[request isKindOfClass:NSMutableURLRequest.class]?(NSMutableURLRequest *)request:[request mutableCopy];
        if(mreq){nabu_align_icloud_mreq(mreq,"AALogin");request=mreq;}
    }
    for(NSString *key in @[@"X-Apple-MD",@"X-Apple-MD-M",@"X-Apple-I-MD",@"X-Apple-I-MD-M",@"X-Apple-I-MD-RINFO",@"X-Apple-I-SRL-NO",@"X-Mme-Client-Info",@"X-MMe-Nas-E",@"Authorization",@"Content-Type"]){
        os_log(OS_LOG_DEFAULT,"NABU AA16 request-field name=%{public}s present=%{public}d bytes=%{public}lu",key.UTF8String,[request valueForHTTPHeaderField:key]!=nil,(unsigned long)[[request valueForHTTPHeaderField:key] length]);
    }
    id body=request.HTTPBody?[NSPropertyListSerialization propertyListWithData:request.HTTPBody options:NSPropertyListImmutable format:NULL error:NULL]:nil;
    if(!body && request.HTTPBody)body=[NSJSONSerialization JSONObjectWithData:request.HTTPBody options:0 error:NULL];
    if([body isKindOfClass:NSDictionary.class]){
        for(NSString *key in @[@"protocolVersion",@"userInfo",@"delegates"]){
            os_log(OS_LOG_DEFAULT,"NABU AA16 request-body-field name=%{public}s present=%{public}d",key.UTF8String,body[key]!=nil);
        }
        id pv=body[@"protocolVersion"];
        if(pv)os_log(OS_LOG_DEFAULT,"NABU AA16 body-meta name=protocolVersion val=%{public}s",[[pv description] UTF8String]);
        NSDictionary *ui=[body[@"userInfo"] isKindOfClass:NSDictionary.class]?body[@"userInfo"]:nil;
        for(NSString *k in [ui.allKeys sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)]){
            os_log(OS_LOG_DEFAULT,"NABU AA16 body-user-key name=%{public}s bytes=%{public}lu",k.UTF8String,(unsigned long)[[ui[k] description] length]);
        }
        NSDictionary *dl=[body[@"delegates"] isKindOfClass:NSDictionary.class]?body[@"delegates"]:nil;
        for(NSString *k in [dl.allKeys sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)]){
            os_log(OS_LOG_DEFAULT,"NABU AA16 body-delegate-key name=%{public}s",k.UTF8String);
        }
    }
    NSString *auth=[request valueForHTTPHeaderField:@"Authorization"];
    NSString *scheme=auth?[[auth componentsSeparatedByString:@" "] firstObject]:@"none";
    NSString *mode=[request valueForHTTPHeaderField:@"X-Apple-I-Device-Configuration-Mode"]?:@"none";
    NSString *country=[request valueForHTTPHeaderField:@"X-MMe-Country"]?:@"none";
    os_log(OS_LOG_DEFAULT,"NABU AA16 auth-meta name=scheme val=%{public}s",scheme.UTF8String?:"none");
    os_log(OS_LOG_DEFAULT,"NABU AA16 auth-meta name=mode val=%{public}s",mode.UTF8String?:"none");
    os_log(OS_LOG_DEFAULT,"NABU AA16 auth-meta name=country val=%{public}s",country.UTF8String?:"none");
    return request;
}
static void (*original_get_appleid_hdrs)(id,SEL,id,id,id,void(^)(BOOL,NSDictionary *));
static void hook_get_appleid_hdrs(id self,SEL cmd,id session,NSURLSessionTask *task,id response,void(^completion)(BOOL,NSDictionary *)){
    NSURLRequest *req=task.currentRequest?:task.originalRequest;
    BOOL isApple = nabu_url_is_icloud_for_proc(req.URL);
    BOOL isLogin = ([req.URL.host isEqual:@"setup.icloud.com"] || [req.URL.host isEqual:@"setup.icloud.com.cn"]) &&
                   [req.URL.path isEqual:@"/setup/signin/v2/login"];
    if(!isApple || !completion){
        if(original_get_appleid_hdrs)original_get_appleid_hdrs(self,cmd,session,task,response,completion);
        return;
    }
    void (^cb)(BOOL,NSDictionary *)=[completion copy];
    BOOL hasClientUdid = ([req valueForHTTPHeaderField:@"X-Client-UDID"] != nil);
    original_get_appleid_hdrs(self,cmd,session,task,response,^(BOOL cont,NSDictionary *hdrs){
        NSDictionary *outHdrs = hdrs;
        if (cont) {
            NSError *err = nil;
            NSDictionary *ah = local_headers(&err);
            NSString *ci = ah[@"X-Munch-GSA-Client-Info"] ?: ah[@"X-MMe-Client-Info"];
            NSString *did = ah[@"X-Mme-Device-Id"];
            NSString *lu = ah[@"X-Apple-I-MD-LU"];
            NSString *srl = ah[@"X-Apple-I-SRL-NO"];
            BOOL useMacCi = nabu_want_mac_client_info() && [ci isKindOfClass:NSString.class] && ci.length > 0;
            if ([did isKindOfClass:NSString.class] && did.length) {
                NSMutableDictionary *m = [hdrs isKindOfClass:NSDictionary.class]
                    ? [hdrs mutableCopy]
                    : [NSMutableDictionary dictionaryWithCapacity:10];
                if (useMacCi) {
                    nabu_dict_set_ci(m, @"X-MMe-Client-Info", ci);
                    if ([req valueForHTTPHeaderField:@"X-Apple-Client-Info"] != nil) {
                        nabu_dict_set_ci(m, @"X-Apple-Client-Info", ci);
                    }
                }
                nabu_dict_set_ci(m, @"X-Mme-Device-Id", did);
                nabu_dict_set_ci(m, @"Device-UDID", did);
                nabu_dict_set_ci(m, @"X-Apple-I-Provisioning-Device-Id", did);
                nabu_dict_set_ci(m, @"X-Apple-Device-Id", did);
                if (hasClientUdid) nabu_dict_set_ci(m, @"X-Client-UDID", did);
                if ([lu isKindOfClass:NSString.class] && lu.length) nabu_dict_set_ci(m, @"X-Apple-I-MD-LU", lu);
                if ([srl isKindOfClass:NSString.class] && srl.length) nabu_dict_set_ci(m, @"X-Apple-I-SRL-NO", srl);
                outHdrs = [m copy];
            }
        }
        if (isLogin) {
            os_log(OS_LOG_DEFAULT,"NABU AA16 wire-summary continue=%{public}d count=%{public}lu",cont?1:0,(unsigned long)outHdrs.count);
            for(NSString *k in [outHdrs.allKeys sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)]){
                NSString *v=[outHdrs[k] description]?:@"";
                os_log(OS_LOG_DEFAULT,"NABU AA16 wire-header name=%{public}s bytes=%{public}lu",k.UTF8String,(unsigned long)v.length);
            }
        }
        cb(cont,outHdrs);
    });
}

static void nabu_align_webview_mreq(NSMutableURLRequest *req, const char *tag) {
    if (![req isKindOfClass:NSMutableURLRequest.class] || !nabu_is_icloud_host(req.URL.host)) return;
    NSError *err = nil;
    NSDictionary *h = local_headers(&err);
    for (NSString *k in @[@"X-Apple-I-MD", @"X-Apple-I-MD-M", @"X-Apple-I-MD-RINFO", @"X-Apple-I-MD-LU"]) {
        if ([h[k] isKindOfClass:NSString.class] && [h[k] length] > 0) {
            [req setValue:h[k] forHTTPHeaderField:k];
        }
    }
    nabu_align_icloud_mreq(req, tag);
}

static void (*orig_aa_add_devid)(id, SEL);
static void hook_aa_add_devid(NSMutableURLRequest *self, SEL cmd) {
    if (orig_aa_add_devid) orig_aa_add_devid(self, cmd);
    nabu_align_icloud_mreq(self, "aa_addDeviceID");
}

static void (*orig_aa_ak_ci)(id, SEL);
static void hook_aa_ak_ci(NSMutableURLRequest *self, SEL cmd) {
    if (orig_aa_ak_ci) orig_aa_ak_ci(self, cmd);
    nabu_align_icloud_mreq(self, "ak_addClientInfo");
}

static void (*orig_aa_ak_srl)(id, SEL);
static void hook_aa_ak_srl(NSMutableURLRequest *self, SEL cmd) {
    if (orig_aa_ak_srl) orig_aa_ak_srl(self, cmd);
    nabu_align_icloud_mreq(self, "ak_addSerial");
}

static void (*orig_aa_ak_udid)(id, SEL);
static void hook_aa_ak_udid(NSMutableURLRequest *self, SEL cmd) {
    if (orig_aa_ak_udid) orig_aa_ak_udid(self, cmd);
    nabu_align_icloud_mreq(self, "ak_addDeviceUDID");
}

static id (*orig_aa_delegates_req)(id, SEL);
static id hook_aa_delegates_req(id self, SEL cmd) {
    id reqObj = orig_aa_delegates_req ? orig_aa_delegates_req(self, cmd) : nil;
    if (![reqObj isKindOfClass:NSURLRequest.class]) return reqObj;
    NSMutableURLRequest *mreq = [reqObj isKindOfClass:NSMutableURLRequest.class]
        ? (NSMutableURLRequest *)reqObj
        : [(NSURLRequest *)reqObj mutableCopy];
    if (mreq) nabu_align_icloud_mreq(mreq, "AADelegates");
    return mreq ?: reqObj;
}

static void (*orig_srl_sign_req)(id, SEL, NSMutableURLRequest *);
static void hook_srl_sign_req(id self, SEL cmd, NSMutableURLRequest *req) {
    if (orig_srl_sign_req) orig_srl_sign_req(self, cmd, req);
    nabu_align_webview_mreq(req, "srl_sign");
}

static void (*orig_srl_sign_comp)(id, SEL, NSMutableURLRequest *, void (^)(BOOL, NSError *));
static void hook_srl_sign_comp(id self, SEL cmd, NSMutableURLRequest *req, void (^completion)(BOOL, NSError *)) {
    if (orig_srl_sign_comp) {
        void (^cb)(BOOL, NSError *) = completion ? [completion copy] : nil;
        orig_srl_sign_comp(self, cmd, req, ^(BOOL ok, NSError *err) {
            if (ok) nabu_align_webview_mreq(req, "srl_sign_comp");
            if (cb) cb(ok, err);
        });
    } else {
        nabu_align_webview_mreq(req, "srl_sign_comp");
        if (completion) completion(YES, nil);
    }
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
    if(absHdrFlow){original_absinthe_headers_flow=(void *)method_setImplementation(absHdrFlow,(IMP)absinthe_headers_flow);g_late_absHdrFlow=1;++count;}
    { int nreq = nabu_hook_abs_request_classes(); if (nreq > 0) { g_late_absReq = 1; count += (unsigned)nreq; } }
    Method akSync=class_getInstanceMethod(objc_getClass("AKAbsintheSigner"),sel_registerName("signatureForURLRequest:"));
    if(akSync){method_setImplementation(akSync,(IMP)ak_absinthe_sig_req);g_late_akSync=1;++count;}
    Method akAsync=class_getInstanceMethod(objc_getClass("AKAbsintheSigner"),sel_registerName("signatureForURLRequest:completionHandler:"));
    if(akAsync){method_setImplementation(akAsync,(IMP)ak_absinthe_sig_req_comp);g_late_akAsync=1;++count;}
    Method done=class_getInstanceMethod(objc_getClass("AARequest"),sel_registerName("_handleDataTaskCompletionWithData:response:error:"));
    if(done){original_done=(void *)method_setImplementation(done,(IMP)completed);++count;}
    Method aaReq=class_getInstanceMethod(objc_getClass("AARequest"),sel_registerName("urlRequest"));
    if(aaReq){original_aa_base_request=(void *)method_setImplementation(aaReq,(IMP)aa_base_request);++count;}
    Method login=class_getInstanceMethod(objc_getClass("AALoginAccountRequest"),sel_registerName("urlRequest"));
    if(login && login!=aaReq){original_login_request=(void *)method_setImplementation(login,(IMP)login_request);++count;}
    Method dlg=class_getInstanceMethod(objc_getClass("AALoginDelegatesRequest"),sel_registerName("urlRequest"));
    if(dlg && dlg!=aaReq && dlg!=login){orig_aa_delegates_req=(void *)method_setImplementation(dlg,(IMP)hook_aa_delegates_req);++count;}
    {
        Class rq = objc_getClass("NSMutableURLRequest");
        Method m1 = class_getInstanceMethod(rq, sel_registerName("aa_addDeviceIDHeader"));
        if (m1) { orig_aa_add_devid = (void *)method_setImplementation(m1, (IMP)hook_aa_add_devid); ++count; }
        Method m2 = class_getInstanceMethod(rq, sel_registerName("ak_addClientInfoHeader"));
        if (m2) { orig_aa_ak_ci = (void *)method_setImplementation(m2, (IMP)hook_aa_ak_ci); ++count; }
        Method m3 = class_getInstanceMethod(rq, sel_registerName("ak_addDeviceSerialNumberHeader"));
        if (m3) { orig_aa_ak_srl = (void *)method_setImplementation(m3, (IMP)hook_aa_ak_srl); ++count; }
        Method m4 = class_getInstanceMethod(rq, sel_registerName("ak_addDeviceUDIDHeader"));
        if (m4) { orig_aa_ak_udid = (void *)method_setImplementation(m4, (IMP)hook_aa_ak_udid); ++count; }
    }
    {
        Class srl = objc_getClass("AKAppleIDServerResourceLoadDelegate");
        Method ms1 = class_getInstanceMethod(srl, sel_registerName("signRequest:"));
        if (ms1) { orig_srl_sign_req = (void *)method_setImplementation(ms1, (IMP)hook_srl_sign_req); ++count; }
        Method ms2 = class_getInstanceMethod(srl, sel_registerName("signRequest:withCompletionHandler:"));
        if (ms2) { orig_srl_sign_comp = (void *)method_setImplementation(ms2, (IMP)hook_srl_sign_comp); ++count; }
    }
    NSURLSession *session=[NSURLSession sessionWithConfiguration:[NSURLSessionConfiguration ephemeralSessionConfiguration]];
    Method task=class_getInstanceMethod(object_getClass(session),@selector(dataTaskWithRequest:completionHandler:));
    if(task){original_task=(void *)method_setImplementation(task,(IMP)task_with_request);++count;}
    [session finishTasksAndInvalidate];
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
#ifndef NABU_AA_TEST
    nabu_install_signout_hooks();
#endif
    installed=(int)count;os_log(OS_LOG_DEFAULT,"NABU AA16 installed=%{public}d revision=24 proc=%{public}s",installed,getprogname());return installed;
}
#ifndef NABU_AA_TEST
static int wants_aa_hooks(const char *p){
    return p && (!strcmp(p,"Preferences") || !strcmp(p,"accountsd") || !strcmp(p,"appleaccountd") ||
                 !strcmp(p,"AAUIFollowUpExtension") || !strcmp(p,"AppleIDSettings") ||
                 !strcmp(p,"AppleAccountUIService") || !strcmp(p,"AppleIDSetupUIService") ||
                 !strcmp(p,"dataaccessd") || !strcmp(p,"calaccessd") || !strcmp(p,"mstreamd"));
}
__attribute__((constructor)) static void initialize(void){if(wants_aa_hooks(getprogname())){nabu_appleaccount16_install();_dyld_register_func_for_add_image(nabu_on_image_added);}}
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
    NSURLSessionConfiguration *cfg=[NSURLSessionConfiguration ephemeralSessionConfiguration];cfg.protocolClasses=@[NABURequestFixture.class];
    NSURLSession *session=[NSURLSession sessionWithConfiguration:cfg];
    NSMutableURLRequest *fixture=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"https://setup.icloud.com/setup/signin/v2/login"]];fixture.HTTPMethod=@"POST";
    fixture.HTTPBody=[NSPropertyListSerialization dataWithPropertyList:@{@"protocolVersion":@"1",@"userInfo":@{@"timezone":@"UTC",@"language":@"en",@"client-id":@"synthetic"},@"delegates":@{}} format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL];
    [fixture setValue:@"application/xml" forHTTPHeaderField:@"Content-Type"];ok=NO;
    [[session dataTaskWithRequest:fixture completionHandler:^(NSData *data,NSURLResponse *r,NSError *e){ok=!e && [(NSHTTPURLResponse *)r statusCode]==400 && data.length==0;dispatch_semaphore_signal(sem);}] resume];
    if(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,12*NSEC_PER_SEC))||!ok||final_callback_count!=1)return 11;
    [session finishTasksAndInvalidate];puts("AA389 final-request fixture=1 callback=1 external_request=0");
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
