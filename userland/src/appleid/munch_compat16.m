/* munch: from buhuo666/xiaomi-pad5-nabu-ipad-os userland/common-mainline/nabu_compat16.m (MIT, (c) 2026 buhuo666 and project contributors; see src/appleid/LICENSE.nabu). */
/* SPDX-License-Identifier: MIT
 * Nabu 20F66 Common Mainline App Store / installd high-tier capability compat.
 *  - Scoped strictly to AppStore, appstored, installd, amsaccountsd.
 *  - Toggleable via /private/var/nabu_auth/store_compat.txt ("0" = native passthrough).
 *  - Never alters device identity, UDID, ProductType, or serial numbers.
 */
#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <mach-o/dyld.h>
#import <os/log.h>
#include <arpa/inet.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <netinet/in.h>
#include <poll.h>
#include <pthread.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/types.h>
#include <unistd.h>
#include "nabu_common_auth_policy.h"

extern CFTypeRef MGCopyAnswer(CFStringRef key, CFDictionaryRef options);
extern CFTypeRef MGCopyAnswerWithError(CFStringRef key, CFDictionaryRef options, int *outError);
extern Boolean MGGetBoolAnswer(CFStringRef key);

static bool g_store_compat_proc = false;

static bool storeCompatEnabled(void) {
    if (!g_store_compat_proc) return false;
    int fd = open("/private/var/nabu_auth/store_compat.txt", O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return true;
    char buf[32];
    ssize_t n = read(fd, buf, sizeof(buf) - 1);
    close(fd);
    if (n <= 0) return true;
    buf[n] = '\0';
    return nabu_parse_toggle_flag(buf, (size_t)n);
}

static bool cfKeyToCstr(CFStringRef key, char *buf, size_t cap) {
    if (!key || CFGetTypeID(key) != CFStringGetTypeID()) return false;
    return CFStringGetCString(key, buf, (CFIndex)cap, kCFStringEncodingUTF8);
}

static CFTypeRef nabu_MGCopyAnswer(CFStringRef key, CFDictionaryRef options) {
    if (storeCompatEnabled()) {
        char kbuf[128];
        bool bval = false;
        if (cfKeyToCstr(key, kbuf, sizeof(kbuf)) && nabu_store_compat_bool_override(kbuf, &bval)) {
            CFBooleanRef ref = bval ? kCFBooleanTrue : kCFBooleanFalse;
            CFRetain(ref);
            return ref;
        }
    }
    return MGCopyAnswer(key, options);
}

static CFTypeRef nabu_MGCopyAnswerWithError(CFStringRef key, CFDictionaryRef options, int *outError) {
    if (storeCompatEnabled()) {
        char kbuf[128];
        bool bval = false;
        if (cfKeyToCstr(key, kbuf, sizeof(kbuf)) && nabu_store_compat_bool_override(kbuf, &bval)) {
            if (outError) *outError = 0;
            CFBooleanRef ref = bval ? kCFBooleanTrue : kCFBooleanFalse;
            CFRetain(ref);
            return ref;
        }
    }
    return MGCopyAnswerWithError(key, options, outError);
}

static Boolean nabu_MGGetBoolAnswer(CFStringRef key) {
    if (storeCompatEnabled()) {
        char kbuf[128];
        bool bval = false;
        if (cfKeyToCstr(key, kbuf, sizeof(kbuf)) && nabu_store_compat_bool_override(kbuf, &bval)) {
            return bval ? true : false;
        }
    }
    return MGGetBoolAnswer(key);
}

struct dyld_interpose_entry {
    const void *replacement;
    const void *replacee;
};

__attribute__((used, section("__DATA,__interpose")))
static const struct dyld_interpose_entry g_mg_interposes[] = {
    { (const void *)nabu_MGCopyAnswer, (const void *)MGCopyAnswer },
    { (const void *)nabu_MGCopyAnswerWithError, (const void *)MGCopyAnswerWithError },
    { (const void *)nabu_MGGetBoolAnswer, (const void *)MGGetBoolAnswer },
};

/* ============================================================================
 * BEGIN FAIRPLAY_INSTALL_HOOKS
 * installd FairPlay SINF compat & auto-decrypt trigger.
 * Ported from dev.idroid.ext.appleauth src/auth_compat.mm PART 5 (tiann/iDroid
 * PR #4065 inject_store26.m / inject_fp26 Role 5), GPL-3.0-or-later; see
 * userland/src/fpdec/LICENSE. Adapted for munch (iOS 16.5 arm64, plain POSIX
 * sockets; never log bundle paths, credentials or selectors).
 *   - -[MIExecutableBundle validateSinfWithError:]: ignores MIInstallerErrorDomain
 *     Code=120 (-42056) / Code=174 (-42057) when no hardware FairPlay silicon exists.
 *   - -[MIInstallableBundle finalizeInstallationWithError:]: on success and when
 *     .rw_fpdec_armed exists, notifies loopback munch_anisetted
 *     (POST 127.0.0.1:6969/v1/fairplay/decrypt, fallback atomic .rw_fpdec_req_
 *     file) before LaunchServices finishes the install progress ring.
 * ========================================================================== */

#define RW_FP_APPS_ROOT_PRIV        "/private/var/containers/Bundle/Application"
#define RW_FP_APPS_ROOT_VAR         "/var/containers/Bundle/Application"
#define RW_FP_ARMED_MARKER_PATH     "/private/var/containers/Bundle/Application/.rw_fpdec_armed"
#define RW_FP_MI_ERR_SINF_NOT_VALID 120L
#define RW_FP_MI_ERR_SINF_MISSING   174L

static bool fairplay_install_hooks_active = false;

static BOOL (*orig_mi_validate_sinf)(id, SEL, NSError *__autoreleasing *);
static BOOL (*orig_mi_finalize_install)(id, SEL, NSError *__autoreleasing *);
static bool g_fp_validate_hooked = false;
static bool g_fp_finalize_hooked = false;
static bool g_fp_hooks_logged = false;
static int g_fp_in_add_image_register = 0;
static pthread_mutex_t g_fp_install_mu = PTHREAD_MUTEX_INITIALIZER;
static uint32_t g_mi_fpdec_req_seq = 0u;

static bool
rw_fp_mi_has_app_suffix(const char *s, size_t len)
{
    if (s == NULL || len < 5u) return false;
    const char *suf = s + len - 4u;
    return suf[0] == '.' &&
        (suf[1] == 'a' || suf[1] == 'A') &&
        (suf[2] == 'p' || suf[2] == 'P') &&
        (suf[3] == 'p' || suf[3] == 'P');
}

static bool
rw_fp_mi_normalize_app_bundle_path(const char *raw, char *out, size_t cap)
{
    static const char k_priv[] = RW_FP_APPS_ROOT_PRIV "/";
    static const char k_var[]  = RW_FP_APPS_ROOT_VAR "/";
    const char *rel = NULL;
    size_t rlen, rel_len;

    if (out != NULL && cap > 0u) out[0] = '\0';
    if (raw == NULL || out == NULL || cap < 64u) return false;
    rlen = strlen(raw);
    while (rlen > 1u && raw[rlen - 1u] == '/') rlen--;
    if (rlen >= 1024u) return false;
    for (size_t i = 0u; i < rlen; i++) {
        unsigned char c = (unsigned char)raw[i];
        if (c < 0x20u || c == 0x7fu || c == '\\') return false;
    }
    if (rlen > sizeof(k_priv) - 1u && memcmp(raw, k_priv, sizeof(k_priv) - 1u) == 0) {
        rel = raw + (sizeof(k_priv) - 1u);
        rel_len = rlen - (sizeof(k_priv) - 1u);
    } else if (rlen > sizeof(k_var) - 1u && memcmp(raw, k_var, sizeof(k_var) - 1u) == 0) {
        rel = raw + (sizeof(k_var) - 1u);
        rel_len = rlen - (sizeof(k_var) - 1u);
    } else {
        return false;
    }
    if (rel_len < 5u || !rw_fp_mi_has_app_suffix(rel, rel_len)) return false;
    size_t seg_start = 0u;
    for (size_t i = 0u; i <= rel_len; i++) {
        if (i == rel_len || rel[i] == '/') {
            size_t slen = i - seg_start;
            if (slen == 0u) return false;
            if (slen == 1u && rel[seg_start] == '.') return false;
            if (slen == 2u && rel[seg_start] == '.' && rel[seg_start + 1u] == '.') return false;
            seg_start = i + 1u;
        }
    }
    if ((sizeof(k_priv) - 1u) + rel_len + 1u > cap) return false;
    memcpy(out, k_priv, sizeof(k_priv) - 1u);
    memcpy(out + (sizeof(k_priv) - 1u), rel, rel_len);
    out[(sizeof(k_priv) - 1u) + rel_len] = '\0';
    return true;
}

static bool
rw_fp_mi_find_app_in_container_dir(const char *container_path, char *out, size_t cap)
{
    if (container_path == NULL || container_path[0] != '/') return false;
    int dfd = open(container_path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (dfd < 0) return false;
    DIR *d = fdopendir(dfd);
    if (d == NULL) {
        close(dfd);
        return false;
    }
    struct dirent *de;
    bool found = false;
    while ((de = readdir(d)) != NULL) {
        size_t nl = strlen(de->d_name);
        if (de->d_name[0] == '.' || !rw_fp_mi_has_app_suffix(de->d_name, nl)) {
            continue;
        }
        char cand[1024];
        int n = snprintf(cand, sizeof(cand), "%s/%s", container_path, de->d_name);
        if (n > 0 && (size_t)n < sizeof(cand) &&
            rw_fp_mi_normalize_app_bundle_path(cand, out, cap)) {
            found = true;
            break;
        }
    }
    closedir(d);
    return found;
}

static const char *
rw_fp_mi_url_fsrep(id url)
{
    if (url == nil) return NULL;
    if ([url isKindOfClass:[NSURL class]]) {
        return [(NSURL *)url fileSystemRepresentation];
    }
    if ([url respondsToSelector:@selector(fileSystemRepresentation)]) {
        return ((const char *(*)(id, SEL))objc_msgSend)(url, @selector(fileSystemRepresentation));
    }
    return NULL;
}

static bool
rw_fp_mi_resolve_live_bundle_path(id installable, char *out, size_t cap)
{
    SEL sel_bc = sel_registerName("bundleContainer");
    SEL sel_bun = sel_registerName("bundle");
    SEL sel_burl = sel_registerName("bundleURL");
    SEL sel_curl = sel_registerName("containerURL");
    SEL sel_je = sel_registerName("journalEntry");

    id bc = [installable respondsToSelector:sel_bc]
        ? ((id (*)(id, SEL))objc_msgSend)(installable, sel_bc) : nil;
    if (bc != nil && [bc respondsToSelector:sel_bun]) {
        id b = ((id (*)(id, SEL))objc_msgSend)(bc, sel_bun);
        if (b != nil && [b respondsToSelector:sel_burl]) {
            const char *p = rw_fp_mi_url_fsrep(((id (*)(id, SEL))objc_msgSend)(b, sel_burl));
            if (p != NULL && rw_fp_mi_normalize_app_bundle_path(p, out, cap)) {
                return true;
            }
        }
    }
    if ([installable respondsToSelector:sel_bun]) {
        id b = ((id (*)(id, SEL))objc_msgSend)(installable, sel_bun);
        if (b != nil && [b respondsToSelector:sel_burl]) {
            const char *p = rw_fp_mi_url_fsrep(((id (*)(id, SEL))objc_msgSend)(b, sel_burl));
            if (p != NULL && rw_fp_mi_normalize_app_bundle_path(p, out, cap)) {
                return true;
            }
        }
    }
    if (bc != nil && [bc respondsToSelector:sel_curl]) {
        const char *cp = rw_fp_mi_url_fsrep(((id (*)(id, SEL))objc_msgSend)(bc, sel_curl));
        if (rw_fp_mi_find_app_in_container_dir(cp, out, cap)) {
            return true;
        }
    }
    if ([installable respondsToSelector:sel_je]) {
        id je = ((id (*)(id, SEL))objc_msgSend)(installable, sel_je);
        if (je != nil && [je respondsToSelector:sel_bc]) {
            id jbc = ((id (*)(id, SEL))objc_msgSend)(je, sel_bc);
            if (jbc != nil && [jbc respondsToSelector:sel_curl]) {
                const char *cp = rw_fp_mi_url_fsrep(((id (*)(id, SEL))objc_msgSend)(jbc, sel_curl));
                if (rw_fp_mi_find_app_in_container_dir(cp, out, cap)) {
                    return true;
                }
            }
        }
    }
    return false;
}

static bool
rw_fp_mi_try_http_decrypt(const char *bundle_path)
{
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return false;
    (void)fcntl(fd, F_SETFD, FD_CLOEXEC);
    int fl = fcntl(fd, F_GETFL, 0);
    if (fl >= 0) (void)fcntl(fd, F_SETFL, fl | O_NONBLOCK);

    struct sockaddr_in sa;
    memset(&sa, 0, sizeof(sa));
    sa.sin_family = AF_INET;
    sa.sin_port = htons(6969);
    sa.sin_addr.s_addr = htonl(INADDR_LOOPBACK);

    int rc = connect(fd, (struct sockaddr *)&sa, sizeof(sa));
    if (rc < 0 && errno != EINPROGRESS) {
        close(fd);
        return false;
    }
    if (rc < 0) {
        struct pollfd pfd;
        pfd.fd = fd;
        pfd.events = POLLOUT;
        pfd.revents = 0;
        int pr = poll(&pfd, 1, 1500);
        int soerr = 0;
        socklen_t slen = sizeof(soerr);
        if (pr <= 0 || getsockopt(fd, SOL_SOCKET, SO_ERROR, &soerr, &slen) != 0 || soerr != 0) {
            close(fd);
            return false;
        }
    }
    if (fl >= 0) (void)fcntl(fd, F_SETFL, fl & ~O_NONBLOCK);
    struct timeval stv = { 5, 0 };
    struct timeval rtv = { 45, 0 };
    (void)setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &stv, sizeof(stv));
    (void)setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &rtv, sizeof(rtv));
    int one = 1;
    (void)setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));

    size_t blen = strlen(bundle_path);
    char req[1408];
    int rlen = snprintf(req, sizeof(req),
        "POST /v1/fairplay/decrypt HTTP/1.1\r\n"
        "Host: 127.0.0.1:6969\r\n"
        "Content-Type: text/plain\r\n"
        "Content-Length: %zu\r\n"
        "Connection: close\r\n\r\n%s",
        blen, bundle_path);
    if (rlen <= 0 || (size_t)rlen >= sizeof(req)) {
        close(fd);
        return false;
    }
    size_t off = 0u;
    while (off < (size_t)rlen) {
        ssize_t nw = send(fd, req + off, (size_t)rlen - off, 0);
        if (nw < 0 && errno == EINTR) continue;
        if (nw <= 0) {
            close(fd);
            return false;
        }
        off += (size_t)nw;
    }
    char resp[512];
    size_t got = 0u;
    for (;;) {
        ssize_t nr = recv(fd, resp + got, sizeof(resp) - 1u - got, 0);
        if (nr < 0 && errno == EINTR) continue;
        if (nr <= 0) break;
        got += (size_t)nr;
        if (got >= sizeof(resp) - 1u) {
            char drain[256];
            while (recv(fd, drain, sizeof(drain), 0) > 0) {}
            break;
        }
    }
    close(fd);
    resp[got] = '\0';
    return got >= 12u && strncmp(resp, "HTTP/1.", 7u) == 0 && strstr(resp, " 200 ") != NULL;
}

static void
rw_fp_mi_sync_decrypt_bundle(const char *bundle_path)
{
    if (bundle_path == NULL || bundle_path[0] == '\0') return;
    if (rw_fp_mi_try_http_decrypt(bundle_path)) {
        return;
    }
    char tmp_path[192], req_path[192];
    uint32_t seq = __atomic_fetch_add(&g_mi_fpdec_req_seq, 1u, __ATOMIC_RELAXED) + 1u;
    int tn = snprintf(tmp_path, sizeof(tmp_path), "%s/.rw_fpdec_tmp_%d_%u",
        RW_FP_APPS_ROOT_PRIV, (int)getpid(), (unsigned)(seq & 0x7fffffffu));
    int rn = snprintf(req_path, sizeof(req_path), "%s/.rw_fpdec_req_%d_%u",
        RW_FP_APPS_ROOT_PRIV, (int)getpid(), (unsigned)(seq & 0x7fffffffu));
    if (tn <= 0 || (size_t)tn >= sizeof(tmp_path) || rn <= 0 || (size_t)rn >= sizeof(req_path)) {
        return;
    }
    int fd = open(tmp_path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0644);
    if (fd < 0) return;
    size_t blen = strlen(bundle_path);
    bool wr_ok = true;
    size_t off = 0u;
    while (off < blen) {
        ssize_t nw = write(fd, bundle_path + off, blen - off);
        if (nw < 0 && errno == EINTR) continue;
        if (nw <= 0) { wr_ok = false; break; }
        off += (size_t)nw;
    }
    if (wr_ok) {
        const char nl = '\n';
        ssize_t nw = write(fd, &nl, 1u);
        if (nw != 1) wr_ok = false;
    }
    (void)fchmod(fd, 0644);
    if (close(fd) != 0) wr_ok = false;
    if (!wr_ok || rename(tmp_path, req_path) != 0) {
        (void)unlink(tmp_path);
        return;
    }
    for (unsigned step = 0u; step < 900u; step++) {
        if (access(req_path, F_OK) != 0) {
            return;
        }
        (void)usleep(50000u);
    }
    (void)unlink(req_path);
}

static BOOL
hook_mi_validate_sinf(id self, SEL _cmd, NSError *__autoreleasing *error)
{
    BOOL (*orig_fn)(id, SEL, NSError *__autoreleasing *) = orig_mi_validate_sinf;
    if (orig_fn == NULL) {
        return NO;
    }
    NSError *local_err = nil;
    BOOL ok = orig_fn(self, _cmd, &local_err);
    if (ok != NO) {
        if (error != NULL) *error = local_err;
        return ok;
    }
    if (fairplay_install_hooks_active && local_err != nil &&
        [local_err.domain isEqualToString:@"MIInstallerErrorDomain"] &&
        (local_err.code == RW_FP_MI_ERR_SINF_NOT_VALID ||
         local_err.code == RW_FP_MI_ERR_SINF_MISSING)) {
        if (error != NULL) *error = nil;
        return YES;
    }
    if (error != NULL) *error = local_err;
    return NO;
}

static BOOL
hook_mi_finalize_install(id self, SEL _cmd, NSError *__autoreleasing *error)
{
    BOOL (*orig_fn)(id, SEL, NSError *__autoreleasing *) = orig_mi_finalize_install;
    if (orig_fn == NULL) {
        return NO;
    }
    BOOL ok = orig_fn(self, _cmd, error);
    if (ok == NO || self == nil || !fairplay_install_hooks_active) {
        return ok;
    }
    SEL sel_ph = sel_registerName("isPlaceholderInstall");
    if ([self respondsToSelector:sel_ph] &&
        ((BOOL (*)(id, SEL))objc_msgSend)(self, sel_ph) != NO) {
        return YES;
    }
    if (access(RW_FP_ARMED_MARKER_PATH, F_OK) != 0) {
        return YES;
    }
    char bundle_path[1024];
    if (!rw_fp_mi_resolve_live_bundle_path(self, bundle_path, sizeof(bundle_path))) {
        return YES;
    }
    char sc_dir[1056];
    int sn = snprintf(sc_dir, sizeof(sc_dir), "%s/SC_Info", bundle_path);
    struct stat scst;
    if (sn <= 0 || (size_t)sn >= sizeof(sc_dir) ||
        stat(sc_dir, &scst) != 0 || !S_ISDIR(scst.st_mode)) {
        return YES;
    }
    rw_fp_mi_sync_decrypt_bundle(bundle_path);
    return YES;
}

static bool
hook_class_method(const char *cls_name, const char *sel_name, IMP replacement, IMP *orig_out)
{
    Class cls = objc_getClass(cls_name);
    if (cls == Nil) return false;
    Method method = class_getInstanceMethod(cls, sel_registerName(sel_name));
    if (method == NULL) return false;
    IMP current = method_getImplementation(method);
    if (current == replacement) {
        /* Already hooked (same IMP); never clobber, report installed only if
         * the original IMP was captured. */
        return orig_out == NULL || *orig_out != NULL;
    }
    IMP previous = method_setImplementation(method, replacement);
    if (previous == NULL) return false;
    if (orig_out != NULL) *orig_out = previous;
    return true;
}

static bool
fairplay_try_install_hooks(void)
{
    if (!fairplay_install_hooks_active) return false;
    pthread_mutex_lock(&g_fp_install_mu);
    if (!g_fp_validate_hooked && objc_getClass("MIExecutableBundle") != Nil) {
        if (hook_class_method("MIExecutableBundle", "validateSinfWithError:",
                              (IMP)hook_mi_validate_sinf, (IMP *)&orig_mi_validate_sinf)) {
            g_fp_validate_hooked = true;
        }
    }
    if (!g_fp_finalize_hooked && objc_getClass("MIInstallableBundle") != Nil) {
        if (hook_class_method("MIInstallableBundle", "finalizeInstallationWithError:",
                              (IMP)hook_mi_finalize_install, (IMP *)&orig_mi_finalize_install)) {
            g_fp_finalize_hooked = true;
        }
    }
    bool all_installed = g_fp_validate_hooked && g_fp_finalize_hooked;
    bool log_now = all_installed && !g_fp_hooks_logged;
    if (log_now) g_fp_hooks_logged = true;
    pthread_mutex_unlock(&g_fp_install_mu);
    if (log_now) {
        os_log(OS_LOG_DEFAULT, "compat16: fairplay hooks installed");
    }
    return all_installed;
}

static void
fairplay_install_image_added(const struct mach_header *hdr, intptr_t slide)
{
    (void)hdr;
    (void)slide;
    if (__atomic_load_n(&g_fp_in_add_image_register, __ATOMIC_ACQUIRE) != 0) {
        return;
    }
    (void)fairplay_try_install_hooks();
}

static void
fairplay_install_hooks(void)
{
    if (fairplay_try_install_hooks()) {
        return;
    }
    __atomic_store_n(&g_fp_in_add_image_register, 1, __ATOMIC_RELEASE);
    _dyld_register_func_for_add_image(fairplay_install_image_added);
    __atomic_store_n(&g_fp_in_add_image_register, 0, __ATOMIC_RELEASE);
    (void)fairplay_try_install_hooks();
}

__attribute__((constructor))
static void nabu_compat16_init(void) {
    const char *prog = getprogname();
    if (!prog) return;
    g_store_compat_proc = (
        strcmp(prog, "AppStore") == 0 ||
        strcmp(prog, "appstored") == 0 ||
        strcmp(prog, "installd") == 0 ||
        strcmp(prog, "amsaccountsd") == 0
    );
    fairplay_install_hooks_active = (
        strcmp(prog, "installd") == 0 ||
        strcmp(prog, "installcoordinationd") == 0
    );
    if (fairplay_install_hooks_active) {
        fairplay_install_hooks();
    }
}
