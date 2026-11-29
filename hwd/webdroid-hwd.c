/*
 * webdroid-hwd: WebDroid x86's hardware helper, the one root process behind Lunacy's driver
 * packages and button remapper. Nothing in it knows any one device: drivers come from
 * packages signed with the WebDroid drivers key (the separate drivers repo), and buttons are
 * whatever the user captures.
 *
 * Lunacy, an app, can't do root work, so it leaves requests in its own device-protected
 * storage (INBOX) and sets sys.webdroid.hwd; init runs this helper for it (webdroid-hwd.rc):
 *
 *   boot     at post-fs-data, before zygote: runs each installed driver's boot.sh, so a
 *            driver can bind a device before the framework's HALs look for it; then applies
 *            the button map's scancode changes.
 *   apply    (sys.webdroid.hwd=apply) installs the driver bundles staged in INBOX/drivers that
 *            carry a good signature, removes installed ones no longer staged, and applies the
 *            button map. Results go to INBOX/status.
 *   capture  (sys.webdroid.hwd=capture) waits for the next key press on any key device and
 *            writes what it sent to INBOX/capture, for the button remapper.
 *   keys     (sys.boot_completed, or sys.webdroid.hwd=keys after the Buttons app changes the
 *            map) applies the button map, opening changed devices again so Android reads them.
 *
 * Each command sets sys.webdroid.hwd back to "idle" when it is done.
 *
 * Driver bundles (.wdd) are plain ustar archives: a `manifest` (id=, version=, name=,
 * reboot=yes when the framework only sees the device after a restart) and a `boot.sh`, run
 * with sh as `boot.sh install|boot|remove` from the driver's folder. Each comes with a
 * detached Ed25519 signature (.wdd.sig, 64 bytes) by the key whose public half is PUBKEY.
 * A bundle is read into memory once, checked, and unpacked from that copy into STORE, which
 * only root can write, so nothing can swap it between the check and the run.
 *
 * The button map (INBOX/keymap) has one line per assigned button:
 *   key <vendor> <product> <version> <bus> <scancode|-> <linux keycode> <ANDROID_KEY>
 * (hex ids and scancode, decimal keycode). A button with a scancode gets its own Linux key
 * code from the KEY_MACRO1.. range (EVIOCSKEYCODE), so its assignment can't disturb any
 * other button; one without (a device that reports no scancodes) is mapped by its key code.
 * Each device with assignments gets a key layout in /data/system/devices/keylayout, which
 * Android reads after its own folders: Vendor_*_Product_*_Version_*.kl, the most specific name,
 * built from the layout the device used before with the assigned keys put in.
 */

#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <poll.h>
#include <signal.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <limits.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#include <cutils/properties.h>
#include <log/log.h>
#include <openssl/curve25519.h>
#include <openssl/sha.h>

#undef LOG_TAG
#define LOG_TAG "webdroid-hwd"

/* Overridable for a test build run by hand. */
#ifndef INBOX
#define INBOX "/data/user_de/0/org.webosarchive.lunacy/files/webdroid"
#endif
#ifndef STORE
#define STORE "/data/vendor/webdroid/drivers"
#endif
#ifndef KEYSTATE
#define KEYSTATE "/data/vendor/webdroid/keys"
#endif
#ifndef PUBKEY
#define PUBKEY "/system/etc/webdroid/drivers.pub"
#endif
#ifndef KEYLAYOUTS
#define KEYLAYOUTS "/data/system/devices/keylayout"
#endif
#define PROP "sys.webdroid.hwd"

#define MAX_BUNDLE (8 * 1024 * 1024)
#define SCRIPT_TIMEOUT 20      /* seconds, per driver script */
#define CAPTURE_TIMEOUT 20     /* seconds to wait for a press */
#define MAX_DEVICES 32
#define MAX_KEYS 64
#define MACRO_BASE KEY_MACRO1  /* the first Linux key code given to captured buttons */
#define MACRO_COUNT 30

/* ---- small helpers ---- */

static FILE *status_out;

static void note(const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    char buf[512];
    vsnprintf(buf, sizeof buf, fmt, ap);
    va_end(ap);
    ALOGI("%s", buf);
}

/* INBOX belongs to Lunacy; what this helper writes there must stay readable by it. */
static void give_to_lunacy(const char *path) {
    struct stat st;
    if (stat(INBOX, &st) == 0) {
        if (chown(path, st.st_uid, st.st_gid) != 0) ALOGW("chown %s: %s", path, strerror(errno));
        chmod(path, 0640);
    }
}

static bool mkdirs(const char *path, mode_t mode) {
    char tmp[PATH_MAX];
    snprintf(tmp, sizeof tmp, "%s", path);
    for (char *p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = 0;
            if (mkdir(tmp, mode) != 0 && errno != EEXIST) return false;
            *p = '/';
        }
    }
    return mkdir(tmp, mode) == 0 || errno == EEXIST;
}

static void remove_tree(const char *path) {
    DIR *d = opendir(path);
    if (d) {
        struct dirent *e;
        while ((e = readdir(d))) {
            if (!strcmp(e->d_name, ".") || !strcmp(e->d_name, "..")) continue;
            char sub[PATH_MAX];
            snprintf(sub, sizeof sub, "%s/%s", path, e->d_name);
            struct stat st;
            if (lstat(sub, &st) == 0 && S_ISDIR(st.st_mode)) remove_tree(sub);
            else unlink(sub);
        }
        closedir(d);
        rmdir(path);
    } else {
        unlink(path);
    }
}

static unsigned char *read_all(const char *path, size_t max, size_t *len) {
    int fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
    if (fd < 0) return NULL;
    struct stat st;
    if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode) || (size_t)st.st_size > max) { close(fd); return NULL; }
    unsigned char *buf = malloc(st.st_size ? st.st_size : 1);
    size_t got = 0;
    while (buf && got < (size_t)st.st_size) {
        ssize_t n = read(fd, buf + got, st.st_size - got);
        if (n <= 0) { free(buf); buf = NULL; break; }
        got += n;
    }
    close(fd);
    if (buf) *len = got;
    return buf;
}

static bool write_all(const char *path, const void *data, size_t len, mode_t mode) {
    char tmp[PATH_MAX];
    snprintf(tmp, sizeof tmp, "%s.tmp", path);
    int fd = open(tmp, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC | O_NOFOLLOW, mode);
    if (fd < 0) return false;
    const unsigned char *p = data;
    while (len) {
        ssize_t n = write(fd, p, len);
        if (n <= 0) { close(fd); unlink(tmp); return false; }
        p += n; len -= n;
    }
    fsync(fd);
    close(fd);
    return rename(tmp, path) == 0;
}

static int hexval(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static void hex(const unsigned char *in, size_t n, char *out) {
    static const char d[] = "0123456789abcdef";
    for (size_t i = 0; i < n; i++) { out[2 * i] = d[in[i] >> 4]; out[2 * i + 1] = d[in[i] & 15]; }
    out[2 * n] = 0;
}

/* ---- signatures ---- */

static bool load_pubkey(unsigned char key[32]) {
    size_t len;
    unsigned char *text = read_all(PUBKEY, 4096, &len);
    if (!text) { ALOGE("no drivers key at %s", PUBKEY); return false; }
    int n = 0;
    for (size_t i = 0; i < len && n < 64; i++) {
        int v = hexval(text[i]);
        if (v < 0) continue;
        if (n % 2 == 0) key[n / 2] = v << 4; else key[n / 2] |= v;
        n++;
    }
    free(text);
    return n == 64;
}

/* ---- ustar ---- */

static unsigned long octal(const char *p, size_t n) {
    unsigned long v = 0;
    for (size_t i = 0; i < n && p[i]; i++) {
        if (p[i] == ' ') continue;
        if (p[i] < '0' || p[i] > '7') break;
        v = v * 8 + (p[i] - '0');
    }
    return v;
}

/* A relative path with no "..", "." or empty parts. */
static bool safe_name(const char *name) {
    if (!*name || name[0] == '/') return false;
    const char *p = name;
    for (;;) {
        const char *slash = strchr(p, '/');
        size_t n = slash ? (size_t)(slash - p) : strlen(p);
        if (n == 0 || (n == 1 && p[0] == '.') || (n == 2 && !strncmp(p, "..", 2))) return false;
        if (!slash) return true;
        p = slash + 1;
    }
}

/* Unpacks a ustar archive held in memory into dir. Regular files and folders only. */
static bool untar(const unsigned char *tar, size_t len, const char *dir) {
    size_t off = 0;
    while (off + 512 <= len) {
        const char *h = (const char *)tar + off;
        if (!h[0]) return true;                       /* the end blocks */
        char name[256 + 101];
        if (!memcmp(h + 257, "ustar", 5) && h[345]) snprintf(name, sizeof name, "%.155s/%.100s", h + 345, h);
        else snprintf(name, sizeof name, "%.100s", h);
        while (!strncmp(name, "./", 2)) memmove(name, name + 2, strlen(name) - 1);
        unsigned long size = octal(h + 124, 12);
        unsigned long mode = octal(h + 100, 8);
        char type = h[156];
        off += 512;
        if (size > len - off) { note("bundle: %s runs past the end", name); return false; }
        size_t n = strlen(name);
        while (n && name[n - 1] == '/') name[--n] = 0;
        if (!n) { off += (size + 511) & ~511UL; continue; }
        if (!safe_name(name)) { note("bundle: unsafe path %s", name); return false; }
        char path[PATH_MAX];
        snprintf(path, sizeof path, "%s/%s", dir, name);
        if (type == '5') {
            if (!mkdirs(path, 0755)) return false;
        } else if (type == '0' || type == 0) {
            char *slash = strrchr(path, '/');
            *slash = 0; bool ok = mkdirs(path, 0755); *slash = '/';
            if (!ok || !write_all(path, tar + off, size, (mode & 0111) ? 0755 : 0644)) {
                note("bundle: can't write %s", name);
                return false;
            }
        } else {
            note("bundle: %s isn't a file or folder (type %c), refused", name, type);
            return false;
        }
        off += (size + 511) & ~511UL;
    }
    return true;
}

/* ---- manifests ---- */

struct manifest { char id[128], version[64], name[128]; bool reboot; };

static bool valid_id(const char *s) {
    if (!*s) return false;
    for (; *s; s++)
        if (!((*s >= 'a' && *s <= 'z') || (*s >= 'A' && *s <= 'Z') || (*s >= '0' && *s <= '9') ||
              *s == '.' || *s == '-' || *s == '_' || *s == '+')) return false;
    return true;
}

static void read_manifest(const char *path, struct manifest *m) {
    memset(m, 0, sizeof *m);
    FILE *f = fopen(path, "re");
    if (!f) return;
    char line[512];
    while (fgets(line, sizeof line, f)) {
        line[strcspn(line, "\r\n")] = 0;
        char *eq = strchr(line, '=');
        if (!eq) continue;
        *eq = 0;
        const char *v = eq + 1;
        if (!strcmp(line, "id")) snprintf(m->id, sizeof m->id, "%s", v);
        else if (!strcmp(line, "version")) snprintf(m->version, sizeof m->version, "%s", v);
        else if (!strcmp(line, "name")) snprintf(m->name, sizeof m->name, "%s", v);
        else if (!strcmp(line, "reboot")) m->reboot = !strcmp(v, "yes");
    }
    fclose(f);
}

/* ---- running driver scripts ---- */

static int run_script(const char *dir, const char *action) {
    char script[PATH_MAX];
    snprintf(script, sizeof script, "%s/boot.sh", dir);
    if (access(script, R_OK) != 0) return 0;
    int pipefd[2];
    if (pipe2(pipefd, O_CLOEXEC) != 0) return -1;
    pid_t pid = fork();
    if (pid < 0) return -1;
    if (pid == 0) {
        setpgid(0, 0);
        dup2(pipefd[1], 1);
        dup2(pipefd[1], 2);
        if (chdir(dir) != 0) _exit(126);
        setenv("PATH", "/system/bin:/system/xbin:/vendor/bin", 1);
        setenv("WEBDROID_DRIVER", dir, 1);
        execl("/system/bin/sh", "sh", script, action, (char *)NULL);
        _exit(127);
    }
    close(pipefd[1]);
    fcntl(pipefd[0], F_SETFL, O_NONBLOCK);
    time_t deadline = time(NULL) + SCRIPT_TIMEOUT;
    char line[512];
    size_t used = 0;
    int status = 0;
    for (;;) {
        struct pollfd p = { pipefd[0], POLLIN, 0 };
        poll(&p, 1, 200);
        ssize_t n;
        while ((n = read(pipefd[0], line + used, sizeof line - 1 - used)) > 0) {
            used += n;
            line[used] = 0;
            char *nl;
            while ((nl = strchr(line, '\n'))) {
                *nl = 0;
                note("[%s %s] %s", strrchr(dir, '/') + 1, action, line);
                used -= nl + 1 - line;
                memmove(line, nl + 1, used + 1);
            }
            if (used == sizeof line - 1) used = 0;
        }
        pid_t r = waitpid(pid, &status, WNOHANG);
        if (r == pid) break;
        if (time(NULL) > deadline) {
            note("[%s %s] timed out", strrchr(dir, '/') + 1, action);
            kill(-pid, SIGKILL);
            waitpid(pid, &status, 0);
            close(pipefd[0]);
            return 124;
        }
    }
    close(pipefd[0]);
    return WIFEXITED(status) ? WEXITSTATUS(status) : 128;
}

static void status_line(const char *id, const char *version, const char *state, const char *msg) {
    note("driver %s %s: %s %s", id, version, state, msg);
    if (status_out) fprintf(status_out, "%s\t%s\t%s\t%s\n", id, version, state, msg);
}

/* ---- boot ---- */

static void boot_drivers(void) {
    DIR *d = opendir(STORE);
    if (!d) return;
    struct dirent *e;
    while ((e = readdir(d))) {
        if (e->d_name[0] == '.' || !valid_id(e->d_name)) continue;
        char dir[PATH_MAX];
        snprintf(dir, sizeof dir, STORE "/%s", e->d_name);
        struct stat st;
        if (stat(dir, &st) != 0 || !S_ISDIR(st.st_mode)) continue;
        int rc = run_script(dir, "boot");
        if (rc) note("driver %s: boot exited %d", e->d_name, rc);
    }
    closedir(d);
}

/* ---- apply ---- */

static bool staged(const char *id) {
    char path[PATH_MAX];
    snprintf(path, sizeof path, INBOX "/drivers/%s.wdd", id);
    return access(path, F_OK) == 0;
}

static void install_bundle(const char *file, const unsigned char key[32]) {
    char base[256];
    snprintf(base, sizeof base, "%s", file);
    base[strlen(base) - 4] = 0;                            /* drop .wdd */
    if (!valid_id(base)) { status_line(base, "-", "refused", "its name isn't a package id"); return; }

    char path[PATH_MAX], sigpath[PATH_MAX];
    snprintf(path, sizeof path, INBOX "/drivers/%s", file);
    snprintf(sigpath, sizeof sigpath, "%s.sig", path);
    size_t len, siglen;
    unsigned char *bundle = read_all(path, MAX_BUNDLE, &len);
    unsigned char *sig = read_all(sigpath, 1024, &siglen);
    if (!bundle) { status_line(base, "-", "refused", "can't read the bundle"); free(sig); return; }
    if (!sig || siglen != 64 || !ED25519_verify(bundle, len, sig, key)) {
        status_line(base, "-", "refused", "not signed with the WebDroid drivers key");
        free(bundle); free(sig);
        return;
    }
    free(sig);

    unsigned char digest[SHA256_DIGEST_LENGTH];
    SHA256(bundle, len, digest);
    char digest_hex[2 * SHA256_DIGEST_LENGTH + 1];
    hex(digest, sizeof digest, digest_hex);

    char dir[PATH_MAX], shapath[PATH_MAX];
    snprintf(dir, sizeof dir, STORE "/%s", base);
    snprintf(shapath, sizeof shapath, STORE "/%s.sha256", base);
    size_t oldlen;
    char *old = (char *)read_all(shapath, 128, &oldlen);
    bool same = old && oldlen >= 64 && !memcmp(old, digest_hex, 64) && access(dir, F_OK) == 0;
    free(old);

    struct manifest m;
    if (same) {
        char mpath[PATH_MAX];
        snprintf(mpath, sizeof mpath, "%s/manifest", dir);
        read_manifest(mpath, &m);
        status_line(base, m.version, "installed", "");
        free(bundle);
        return;
    }

    /* A changed bundle replaces the old one whole, after the old one's remove step. */
    if (access(dir, F_OK) == 0) { run_script(dir, "remove"); remove_tree(dir); }
    char tmpdir[PATH_MAX];
    snprintf(tmpdir, sizeof tmpdir, STORE "/.new-%s", base);
    remove_tree(tmpdir);
    if (!mkdirs(tmpdir, 0700) || !untar(bundle, len, tmpdir)) {
        remove_tree(tmpdir);
        status_line(base, "-", "failed", "the bundle can't be unpacked");
        free(bundle);
        return;
    }
    free(bundle);
    char mpath[PATH_MAX];
    snprintf(mpath, sizeof mpath, "%s/manifest", tmpdir);
    read_manifest(mpath, &m);
    if (strcmp(m.id, base)) {
        remove_tree(tmpdir);
        status_line(base, "-", "refused", "its manifest names another driver");
        return;
    }
    if (rename(tmpdir, dir) != 0) { remove_tree(tmpdir); status_line(base, m.version, "failed", strerror(errno)); return; }

    int rc = run_script(dir, "install");
    if (rc == 0) rc = run_script(dir, "boot");
    if (rc != 0) {
        char msg[64];
        snprintf(msg, sizeof msg, "its script exited %d", rc);
        run_script(dir, "remove");
        remove_tree(dir);
        status_line(base, m.version, "failed", msg);
        return;
    }
    write_all(shapath, digest_hex, 64, 0600);
    status_line(base, m.version, m.reboot ? "restart" : "installed",
                m.reboot ? "restart the device to finish" : "");
}

static void remove_unstaged(void) {
    DIR *d = opendir(STORE);
    if (!d) return;
    struct dirent *e;
    while ((e = readdir(d))) {
        if (e->d_name[0] == '.' || !valid_id(e->d_name) || strstr(e->d_name, ".sha256")) continue;
        if (staged(e->d_name)) continue;
        char dir[PATH_MAX], shapath[PATH_MAX], mpath[PATH_MAX];
        snprintf(dir, sizeof dir, STORE "/%s", e->d_name);
        snprintf(shapath, sizeof shapath, STORE "/%s.sha256", e->d_name);
        snprintf(mpath, sizeof mpath, "%s/manifest", dir);
        struct manifest m;
        read_manifest(mpath, &m);
        run_script(dir, "remove");
        remove_tree(dir);
        unlink(shapath);
        status_line(e->d_name, m.version[0] ? m.version : "-", "removed", m.reboot ? "restart the device to finish" : "");
    }
    closedir(d);
}

static void apply_drivers(void) {
    unsigned char key[32];
    bool have_key = load_pubkey(key);
    mkdirs(STORE, 0700);
    char spath[PATH_MAX];
    snprintf(spath, sizeof spath, INBOX "/status.new");
    status_out = fopen(spath, "we");

    DIR *d = opendir(INBOX "/drivers");
    if (d) {
        struct dirent *e;
        while ((e = readdir(d))) {
            size_t n = strlen(e->d_name);
            if (n < 5 || strcmp(e->d_name + n - 4, ".wdd")) continue;
            if (!have_key) { status_line(e->d_name, "-", "refused", "this system has no drivers key"); continue; }
            install_bundle(e->d_name, key);
        }
        closedir(d);
    }
    remove_unstaged();

    if (status_out) {
        fclose(status_out);
        status_out = NULL;
        give_to_lunacy(spath);
        rename(spath, INBOX "/status");
    }
}

/* ---- input devices ---- */

struct device {
    char node[64], name[256];
    struct input_id id;
    int fd;
};

static bool test_bit(const unsigned long *bits, int n) {
    return bits[n / (8 * sizeof(long))] & (1UL << (n % (8 * sizeof(long))));
}

/* A device that has buttons a person presses: keys, not only a touch surface's or mouse's. */
static bool is_key_device(int fd) {
    unsigned long ev[EV_MAX / (8 * sizeof(long)) + 1] = {0};
    unsigned long keys[KEY_MAX / (8 * sizeof(long)) + 1] = {0};
    if (ioctl(fd, EVIOCGBIT(0, sizeof ev), ev) < 0 || !test_bit(ev, EV_KEY)) return false;
    if (ioctl(fd, EVIOCGBIT(EV_KEY, sizeof keys), keys) < 0) return false;
    for (int k = 1; k < KEY_MAX; k++) {
        if (k >= BTN_MISC && k < KEY_OK) {
            /* Pointer and touch buttons don't count; gamepad and other buttons do. */
            if ((k >= BTN_MOUSE && k < BTN_JOYSTICK) || (k >= BTN_DIGI && k < BTN_WHEEL)) continue;
        }
        if (test_bit(keys, k)) return true;
    }
    return false;
}

static int open_devices(struct device *devs, int max) {
    int n = 0;
    DIR *d = opendir("/dev/input");
    if (!d) return 0;
    struct dirent *e;
    while ((e = readdir(d)) && n < max) {
        if (strncmp(e->d_name, "event", 5)) continue;
        struct device *dv = &devs[n];
        snprintf(dv->node, sizeof dv->node, "/dev/input/%s", e->d_name);
        dv->fd = open(dv->node, O_RDWR | O_CLOEXEC | O_NONBLOCK);
        if (dv->fd < 0) continue;
        if (!is_key_device(dv->fd)) { close(dv->fd); continue; }
        if (ioctl(dv->fd, EVIOCGID, &dv->id) < 0) memset(&dv->id, 0, sizeof dv->id);
        if (ioctl(dv->fd, EVIOCGNAME(sizeof dv->name - 1), dv->name) < 0) dv->name[0] = 0;
        dv->name[sizeof dv->name - 1] = 0;
        n++;
    }
    closedir(d);
    return n;
}

static void close_devices(struct device *devs, int n) {
    for (int i = 0; i < n; i++) close(devs[i].fd);
}

/* ---- capture ---- */

static void capture(void) {
    struct device devs[MAX_DEVICES];
    int n = open_devices(devs, MAX_DEVICES);
    /* Held for the capture, so the button does only this and not its usual job. */
    for (int i = 0; i < n; i++) ioctl(devs[i].fd, EVIOCGRAB, 1);
    struct pollfd p[MAX_DEVICES];
    for (int i = 0; i < n; i++) { p[i].fd = devs[i].fd; p[i].events = POLLIN; }
    int scan[MAX_DEVICES];
    for (int i = 0; i < n; i++) scan[i] = -1;

    char result[768] = "timeout\n";
    time_t deadline = time(NULL) + CAPTURE_TIMEOUT;
    bool done = false;
    while (!done && time(NULL) < deadline) {
        if (poll(p, n, 250) <= 0) continue;
        for (int i = 0; i < n && !done; i++) {
            if (!(p[i].revents & POLLIN)) continue;
            struct input_event ev;
            while (read(devs[i].fd, &ev, sizeof ev) == sizeof ev) {
                if (ev.type == EV_MSC && ev.code == MSC_SCAN) scan[i] = ev.value;
                else if (ev.type == EV_KEY && ev.value == 1) {
                    char sc[16] = "-";
                    if (scan[i] >= 0) snprintf(sc, sizeof sc, "%x", scan[i]);
                    /* Tabs: the name may hold spaces. */
                    snprintf(result, sizeof result, "ok\t%04x\t%04x\t%04x\t%04x\t%s\t%d\t%s\t%s\n",
                             devs[i].id.vendor, devs[i].id.product, devs[i].id.version, devs[i].id.bustype,
                             sc, ev.code, devs[i].node, devs[i].name);
                    done = true;
                    break;
                } else if (ev.type == EV_SYN) scan[i] = -1;
            }
        }
    }
    /* Let the release go by while still held, so it doesn't reach the system alone. */
    if (done) usleep(400 * 1000);
    for (int i = 0; i < n; i++) ioctl(devs[i].fd, EVIOCGRAB, 0);
    close_devices(devs, n);
    note("capture: %s", result);
    char path[] = INBOX "/capture";
    write_all(path, result, strlen(result), 0640);
    give_to_lunacy(path);
}

/* ---- the button map ---- */

struct keymap_entry {
    unsigned vendor, product, version, bus;
    int scancode;              /* -1 when the device reports none */
    int code;                  /* the Linux key code the button sent when captured */
    char android[48];
    int assigned;              /* the Linux key code it sends now */
};

static int read_keymap(struct keymap_entry *k, int max) {
    FILE *f = fopen(INBOX "/keymap", "re");
    if (!f) return 0;
    char line[256];
    int n = 0;
    while (n < max && fgets(line, sizeof line, f)) {
        char sc[16], android[64];
        struct keymap_entry *e = &k[n];
        if (sscanf(line, "key %x %x %x %x %15s %d %63s", &e->vendor, &e->product, &e->version, &e->bus,
                   sc, &e->code, android) != 7) continue;
        bool ok = android[0] != 0 && strlen(android) < sizeof e->android;
        for (char *c = android; *c; c++) if (!((*c >= 'A' && *c <= 'Z') || (*c >= '0' && *c <= '9') || *c == '_')) ok = false;
        if (!ok || e->code < 0 || e->code >= KEY_MAX) continue;
        e->scancode = strcmp(sc, "-") ? (int)strtol(sc, NULL, 16) : -1;
        snprintf(e->android, sizeof e->android, "%s", android);
        n++;
    }
    fclose(f);
    return n;
}

static bool same_device(const struct keymap_entry *e, const struct input_id *id) {
    return e->vendor == id->vendor && e->product == id->product && e->version == id->version && e->bus == id->bustype;
}

/* Where Android looks for a layout, in its order (frameworks/native libs/input/InputDevice.cpp),
 * not counting /data, which is where the generated one goes. */
static bool find_layout(const char *name, char *out, size_t len) {
    static const char *dirs[] = { "/product/usr", "/system_ext/usr", "/odm/usr", "/vendor/usr", "/system/usr" };
    for (size_t i = 0; i < sizeof dirs / sizeof *dirs; i++) {
        snprintf(out, len, "%s/keylayout/%s.kl", dirs[i], name);
        if (access(out, R_OK) == 0) return true;
    }
    return false;
}

static void canonical_name(const char *in, char *out, size_t len) {
    size_t i = 0;
    for (; in[i] && i < len - 1; i++) {
        char c = in[i];
        out[i] = ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '-' || c == '_') ? c : '_';
    }
    out[i] = 0;
}

/* The layout the device would use with no generated one: by ids, then name, then Generic. */
static bool base_layout(const struct device *dv, char *out, size_t len) {
    char name[300];
    if (dv->id.vendor && dv->id.product) {
        snprintf(name, sizeof name, "Vendor_%04x_Product_%04x_Version_%04x", dv->id.vendor, dv->id.product, dv->id.version);
        if (find_layout(name, out, len)) return true;
        snprintf(name, sizeof name, "Vendor_%04x_Product_%04x", dv->id.vendor, dv->id.product);
        if (find_layout(name, out, len)) return true;
    }
    canonical_name(dv->name, name, sizeof name);
    if (find_layout(name, out, len)) return true;
    return find_layout("Generic", out, len);
}

static void layout_path(const struct input_id *id, char *out, size_t len) {
    snprintf(out, len, KEYLAYOUTS "/Vendor_%04x_Product_%04x_Version_%04x.kl", id->vendor, id->product, id->version);
}

/* Writes the device's generated layout: its base layout with the assigned keys replaced.
 * Returns whether the file changed. */
static bool write_layout(const struct device *dv, const struct keymap_entry *k, int n) {
    char base[PATH_MAX], out[PATH_MAX];
    if (!base_layout(dv, base, sizeof base)) base[0] = 0;
    layout_path(&dv->id, out, sizeof out);
    char tmp[PATH_MAX];
    snprintf(tmp, sizeof tmp, "%s.tmp", out);
    FILE *o = fopen(tmp, "we");
    if (!o) { note("keys: can't write %s: %s", tmp, strerror(errno)); return false; }
    fprintf(o, "# webdroid-hwd: made from %s with the buttons assigned in Lunacy. Rewritten on each change.\n",
            base[0] ? base : "(no layout)");
    FILE *b = base[0] ? fopen(base, "re") : NULL;
    if (b) {
        char line[512];
        while (fgets(line, sizeof line, b)) {
            int code;
            char word[16];
            /* Drop the base's lines for key codes assigned here; keep "key usage" and the rest. */
            if (sscanf(line, " key %15s", word) == 1 && sscanf(word, "%d", &code) == 1) {
                bool replaced = false;
                for (int i = 0; i < n; i++)
                    if (same_device(&k[i], &dv->id) && k[i].assigned == code) replaced = true;
                if (replaced) continue;
            }
            fputs(line, o);
        }
        fclose(b);
    }
    fputs("\n# Assigned in Lunacy\n", o);
    for (int i = 0; i < n; i++)
        if (same_device(&k[i], &dv->id)) fprintf(o, "key %d %s\n", k[i].assigned, k[i].android);
    fclose(o);
    /* Unchanged: leave the file, so Android isn't made to open the device again for nothing. */
    size_t a, b2;
    unsigned char *now = read_all(tmp, 1 << 20, &a), *before = read_all(out, 1 << 20, &b2);
    bool same = now && before && a == b2 && !memcmp(now, before, a);
    free(now); free(before);
    if (same) { unlink(tmp); return false; }
    chmod(tmp, 0644);
    if (chown(tmp, 1000, 1000) != 0) ALOGW("chown %s: %s", tmp, strerror(errno));
    return rename(tmp, out) == 0;
}

/* Scancode changes made before, so they can be put back: lines "<vendor> <product> <version>
 * <bus> <scancode> <original code>". */
struct saved { unsigned vendor, product, version, bus; int scancode, code; };

static int read_saved(struct saved *s, int max) {
    FILE *f = fopen(KEYSTATE, "re");
    if (!f) return 0;
    int n = 0;
    while (n < max && fscanf(f, "%x %x %x %x %x %d", &s[n].vendor, &s[n].product, &s[n].version, &s[n].bus,
                             (unsigned *)&s[n].scancode, &s[n].code) == 6) n++;
    fclose(f);
    return n;
}

static bool set_keycode(int fd, int scancode, int code) {
    struct input_keymap_entry ke = {0};
    ke.len = sizeof(unsigned);
    memcpy(ke.scancode, &scancode, sizeof(unsigned));
    ke.keycode = code;
    return ioctl(fd, EVIOCSKEYCODE_V2, &ke) == 0;
}

static int get_keycode(int fd, int scancode) {
    struct input_keymap_entry ke = {0};
    ke.len = sizeof(unsigned);
    memcpy(ke.scancode, &scancode, sizeof(unsigned));
    if (ioctl(fd, EVIOCGKEYCODE_V2, &ke) != 0) return -1;
    return ke.keycode;
}

/* Makes Android open the device again, so it reads its new layout: the driver lets the device
 * go and takes it back, through sysfs (atkbd's serio port, a HID or USB device alike). */
static void rebind(const char *node) {
    char link[PATH_MAX], real[PATH_MAX];
    snprintf(link, sizeof link, "/sys/class/input/%s/device/device", strrchr(node, '/') + 1);
    if (!realpath(link, real)) return;
    char drv[PATH_MAX], drvreal[PATH_MAX];
    snprintf(drv, sizeof drv, "%s/driver", real);
    if (!realpath(drv, drvreal)) return;
    const char *dev = strrchr(real, '/') + 1;
    char path[PATH_MAX];
    snprintf(path, sizeof path, "%s/unbind", drvreal);
    int fd = open(path, O_WRONLY | O_CLOEXEC);
    if (fd < 0) return;
    bool ok = write(fd, dev, strlen(dev)) > 0;
    close(fd);
    if (!ok) return;
    snprintf(path, sizeof path, "%s/bind", drvreal);
    fd = open(path, O_WRONLY | O_CLOEXEC);
    if (fd < 0) return;
    if (write(fd, dev, strlen(dev)) <= 0) note("keys: can't bind %s again: %s", dev, strerror(errno));
    close(fd);
    note("keys: %s (%s) opened again", dev, node);
}

static void apply_keys(bool reload) {
    static struct keymap_entry k[MAX_KEYS];
    static struct saved s[MAX_KEYS];
    int nk = read_keymap(k, MAX_KEYS);
    int ns = read_saved(s, MAX_KEYS);
    mkdirs(KEYLAYOUTS, 0775);

    /* Each captured button with a scancode gets its own code from the macro range. */
    int next = 0;
    for (int i = 0; i < nk; i++) {
        if (k[i].scancode >= 0 && next < MACRO_COUNT) k[i].assigned = MACRO_BASE + next++;
        else k[i].assigned = k[i].code;
    }

    struct device devs[MAX_DEVICES];
    int nd = open_devices(devs, MAX_DEVICES);
    FILE *saved_out = fopen(KEYSTATE ".new", "we");
    bool changed[MAX_DEVICES] = {0};

    for (int d = 0; d < nd; d++) {
        /* Put back scancodes changed before and no longer assigned. */
        for (int j = 0; j < ns; j++) {
            if (s[j].vendor != devs[d].id.vendor || s[j].product != devs[d].id.product ||
                s[j].version != devs[d].id.version || s[j].bus != devs[d].id.bustype) continue;
            bool still = false;
            for (int i = 0; i < nk; i++)
                if (same_device(&k[i], &devs[d].id) && k[i].scancode == s[j].scancode) still = true;
            if (!still && set_keycode(devs[d].fd, s[j].scancode, s[j].code)) changed[d] = true;
        }
        bool any = false;
        for (int i = 0; i < nk; i++) {
            if (!same_device(&k[i], &devs[d].id)) continue;
            any = true;
            if (k[i].scancode < 0) continue;
            /* The original code: from before, if this helper changed it already. */
            int orig = k[i].code;
            for (int j = 0; j < ns; j++)
                if (s[j].vendor == k[i].vendor && s[j].product == k[i].product && s[j].version == k[i].version &&
                    s[j].bus == k[i].bus && s[j].scancode == k[i].scancode) orig = s[j].code;
            if (get_keycode(devs[d].fd, k[i].scancode) != k[i].assigned) {
                if (set_keycode(devs[d].fd, k[i].scancode, k[i].assigned)) changed[d] = true;
                else note("keys: %s: scancode %x can't be changed: %s", devs[d].name, k[i].scancode, strerror(errno));
            }
            if (saved_out) fprintf(saved_out, "%04x %04x %04x %04x %x %d\n", k[i].vendor, k[i].product, k[i].version,
                                   k[i].bus, k[i].scancode, orig);
        }
        char path[PATH_MAX];
        layout_path(&devs[d].id, path, sizeof path);
        if (any) {
            if (write_layout(&devs[d], k, nk)) changed[d] = true;
        } else if (access(path, F_OK) == 0) {
            /* Only remove what this helper made. */
            FILE *f = fopen(path, "re");
            char first[64] = "";
            if (f) { if (!fgets(first, sizeof first, f)) first[0] = 0; fclose(f); }
            if (!strncmp(first, "# webdroid-hwd", 14) && unlink(path) == 0) changed[d] = true;
        }
    }
    if (saved_out) { fclose(saved_out); rename(KEYSTATE ".new", KEYSTATE); }

    /* Android has the devices open already except at boot; make it read the new layouts. Rebinding
     * resets the driver's scancode table, so the changes are made again on the new node. */
    char nodes[MAX_DEVICES][64];
    int nr = 0;
    for (int d = 0; d < nd; d++) if (reload && changed[d]) snprintf(nodes[nr++], 64, "%s", devs[d].node);
    close_devices(devs, nd);
    if (nr) {
        for (int i = 0; i < nr; i++) rebind(nodes[i]);
        usleep(500 * 1000);
        apply_keys(false);
    }
}

/* ---- main ---- */

int main(int argc, char **argv) {
    const char *cmd = argc > 1 ? argv[1] : "";
    umask(022);
    if (!strcmp(cmd, "boot")) {
        boot_drivers();
        apply_keys(false);
    } else if (!strcmp(cmd, "apply")) {
        apply_drivers();
        apply_keys(true);
    } else if (!strcmp(cmd, "capture")) {
        capture();
    } else if (!strcmp(cmd, "keys")) {
        apply_keys(true);
    } else {
        fprintf(stderr, "usage: webdroid-hwd boot|apply|capture|keys\n");
        return 2;
    }
    if (strcmp(cmd, "boot")) property_set(PROP, "idle");
    return 0;
}
