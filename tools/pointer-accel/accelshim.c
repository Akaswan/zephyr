/*
 * accelshim -- LD_PRELOAD shim that gives niri libinput's custom acceleration
 * profile, which niri 26.04 has no config node for.
 *
 * niri only understands accel-profile "adaptive" | "flat" (verified against its
 * own parser error string). libinput 1.23+ additionally offers
 * LIBINPUT_CONFIG_ACCEL_PROFILE_CUSTOM, an arbitrary speed -> speed lookup
 * table. This shim interposes the call niri makes when it configures a pointer
 * device and substitutes a custom curve read from a config file.
 *
 * The curve file is re-stat'd (throttled) from inside libinput_dispatch(), which
 * niri calls on its main thread, so a saved edit takes effect within a second
 * without restarting anything. That is the whole point: it makes the curve
 * something you tune by feel in a live session.
 *
 * SAFETY: this runs inside the compositor. A crash here is a dead session with
 * no way back except a TTY. Every path is therefore written to degrade to
 * "do nothing and call the real function". Nothing here asserts, aborts, or
 * allocates on the heap.
 *
 * Build:  see build.sh
 * Config: $NIRI_ACCEL_CONF, else ~/.config/niri/pointer-accel.conf
 * Debug:  NIRI_ACCEL_DEBUG=1  (messages land in the niri.service journal)
 */

#define _GNU_SOURCE
#include <dlfcn.h>
#include <libinput.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>

#define MAX_POINTS 256
#define MAX_RULES 8
#define MAX_DEVS 32
#define MAX_MATCH 128

/* One acceleration function: y-values at 0, step, 2*step, ... */
struct curve {
	int set;
	double step;
	size_t n;
	double pts[MAX_POINTS];
};

/* One device rule, selected by substring match on the libinput device name. */
struct rule {
	char match[MAX_MATCH];
	struct curve motion;
	struct curve scroll;
	struct curve fallback;
};

static struct rule g_rules[MAX_RULES];
static int g_nrules;

struct tracked {
	struct libinput_device *dev;
	int applied;   /* have we attempted this device since the last reload */
	int ok;        /* did the attempt install a curve */
};

static struct tracked g_devs[MAX_DEVS];
static int g_ndevs;

/*
 * Re-entrancy guard. THE bug that took a session down: applying a config calls
 * libinput_device_config_accel_apply(), and libinput internally calls
 * libinput_device_config_accel_set_profile() -- which resolves to OUR symbol,
 * because LD_PRELOAD wins symbol lookup even for libinput's own internal calls.
 * That re-entered the hook, which applied again, until the stack ran out.
 *
 * While this is set, every hook is a straight pass-through to the real
 * function. Thread-local because libinput is single-threaded per context and a
 * process-wide flag would let one context mask another's legitimate calls.
 */
static __thread int g_inside;

static time_t g_cfg_mtime;
static long g_cfg_size = -1;
static int g_debug;
static int g_debug_read;

static void
dbg(const char *fmt, ...)
{
	if (!g_debug_read) {
		const char *e = getenv("NIRI_ACCEL_DEBUG");
		g_debug = (e && *e && strcmp(e, "0") != 0);
		g_debug_read = 1;
	}
	if (!g_debug)
		return;

	va_list ap;
	va_start(ap, fmt);
	fputs("accelshim: ", stderr);
	vfprintf(stderr, fmt, ap);
	fputc('\n', stderr);
	va_end(ap);
}

static const char *
config_path(void)
{
	static char buf[512];
	const char *env = getenv("NIRI_ACCEL_CONF");

	if (env && *env)
		return env;

	const char *xdg = getenv("XDG_CONFIG_HOME");
	if (xdg && *xdg) {
		snprintf(buf, sizeof buf, "%s/niri/pointer-accel.conf", xdg);
		return buf;
	}

	const char *home = getenv("HOME");
	if (!home || !*home)
		return NULL;

	snprintf(buf, sizeof buf, "%s/.config/niri/pointer-accel.conf", home);
	return buf;
}

/*
 * Parse "<step>:<y0>,<y1>,..." into a curve. Returns 1 on success. A malformed
 * line leaves the curve unset rather than half-filled -- a partial curve applied
 * to a live pointer would be worse than no curve at all.
 */
static int
parse_curve(const char *val, struct curve *out)
{
	struct curve c;
	memset(&c, 0, sizeof c);

	char *end = NULL;
	c.step = strtod(val, &end);
	if (end == val || !end || *end != ':' || !(c.step > 0.0))
		return 0;

	const char *p = end + 1;
	while (*p) {
		while (*p == ' ' || *p == '\t' || *p == ',')
			p++;
		if (!*p)
			break;

		char *e2 = NULL;
		double v = strtod(p, &e2);
		if (e2 == p || !e2)
			return 0;
		if (c.n >= MAX_POINTS)
			return 0;
		c.pts[c.n++] = v;
		p = e2;
	}

	/* libinput needs at least two points to define a segment. */
	if (c.n < 2)
		return 0;

	c.set = 1;
	*out = c;
	return 1;
}

static void
load_config(void)
{
	const char *path = config_path();

	g_nrules = 0;
	if (!path)
		return;

	FILE *f = fopen(path, "re");
	if (!f) {
		dbg("no config at %s -- passing through", path);
		return;
	}

	char line[4096];
	struct rule *cur = NULL;

	while (fgets(line, sizeof line, f)) {
		char *s = line;
		while (*s == ' ' || *s == '\t')
			s++;
		if (*s == '#' || *s == '\n' || *s == '\0')
			continue;

		size_t len = strlen(s);
		while (len && (s[len - 1] == '\n' || s[len - 1] == '\r' ||
			       s[len - 1] == ' ' || s[len - 1] == '\t'))
			s[--len] = '\0';

		char *eq = strchr(s, '=');
		if (!eq)
			continue;
		*eq = '\0';
		const char *key = s;
		const char *val = eq + 1;
		while (*val == ' ' || *val == '\t')
			val++;

		if (strcmp(key, "match") == 0) {
			if (g_nrules >= MAX_RULES) {
				cur = NULL;
				continue;
			}
			cur = &g_rules[g_nrules++];
			memset(cur, 0, sizeof *cur);
			snprintf(cur->match, sizeof cur->match, "%s", val);
			continue;
		}

		if (!cur)
			continue;

		if (strcmp(key, "motion") == 0)
			parse_curve(val, &cur->motion);
		else if (strcmp(key, "scroll") == 0)
			parse_curve(val, &cur->scroll);
		else if (strcmp(key, "fallback") == 0)
			parse_curve(val, &cur->fallback);
	}

	fclose(f);

	for (int i = 0; i < g_nrules; i++)
		dbg("rule %d: match=\"%s\" motion=%s(step=%g n=%zu) scroll=%s fallback=%s",
		    i, g_rules[i].match,
		    g_rules[i].motion.set ? "yes" : "no",
		    g_rules[i].motion.step, g_rules[i].motion.n,
		    g_rules[i].scroll.set ? "yes" : "no",
		    g_rules[i].fallback.set ? "yes" : "no");
}

/*
 * Returns 1 if the config changed since last look. Throttled: libinput_dispatch
 * runs on every input batch and we do not want a stat() per mouse move.
 */
static int
config_changed(void)
{
	static struct timespec last;
	struct timespec now;

	if (clock_gettime(CLOCK_MONOTONIC, &now) == 0) {
		long ms = (now.tv_sec - last.tv_sec) * 1000 +
			  (now.tv_nsec - last.tv_nsec) / 1000000;
		if (last.tv_sec != 0 && ms < 500)
			return 0;
		last = now;
	}

	const char *path = config_path();
	if (!path)
		return 0;

	struct stat st;
	if (stat(path, &st) != 0) {
		if (g_cfg_size == -1)
			return 0;
		g_cfg_size = -1;
		g_cfg_mtime = 0;
		return 1;
	}

	if (st.st_mtime == g_cfg_mtime && (long)st.st_size == g_cfg_size)
		return 0;

	g_cfg_mtime = st.st_mtime;
	g_cfg_size = (long)st.st_size;
	return 1;
}

/* Status of the most recent set_points call that failed, for the status file. */
static enum libinput_config_status g_last_points_status;

static const char *
status_name(enum libinput_config_status s)
{
	switch (s) {
	case LIBINPUT_CONFIG_STATUS_SUCCESS:     return "success";
	case LIBINPUT_CONFIG_STATUS_UNSUPPORTED: return "UNSUPPORTED";
	case LIBINPUT_CONFIG_STATUS_INVALID:     return "INVALID";
	default:                                 return "?";
	}
}

static struct rule *
rule_for(struct libinput_device *dev)
{
	if (!dev)
		return NULL;

	const char *name = libinput_device_get_name(dev);
	if (!name)
		return NULL;

	for (int i = 0; i < g_nrules; i++) {
		if (g_rules[i].match[0] && strstr(name, g_rules[i].match))
			return &g_rules[i];
	}
	return NULL;
}

/*
 * Returns 1 if a custom curve was applied to this device.
 *
 * Every libinput call below happens with g_inside set, so any call libinput
 * makes back into a symbol we interpose lands on the real implementation.
 * Never call this from a context that cannot tolerate re-entry being disabled.
 */
static int
apply_curve(struct libinput_device *dev)
{
	if (g_inside)
		return 0;

	struct rule *r;
	struct libinput_config_accel *cfg;
	enum libinput_config_status st;
	int ok = 0;

	g_inside = 1;

	r = rule_for(dev);
	if (!r)
		goto out;
	if (!r->motion.set && !r->scroll.set && !r->fallback.set)
		goto out;

	cfg = libinput_config_accel_create(LIBINPUT_CONFIG_ACCEL_PROFILE_CUSTOM);
	if (!cfg) {
		dbg("accel_create failed -- leaving device alone");
		goto out;
	}

	/*
	 * CHECK THESE RETURNS. Ignoring them cost hours: libinput will happily
	 * accept the config object and apply it, leaving the profile reading
	 * CUSTOM with no function attached -- which behaves as identity, i.e.
	 * exactly like acceleration being switched off. A rejected set_points is
	 * silent everywhere else.
	 */
	g_last_points_status = LIBINPUT_CONFIG_STATUS_SUCCESS;

	if (r->fallback.set) {
		enum libinput_config_status s = libinput_config_accel_set_points(
			cfg, LIBINPUT_ACCEL_TYPE_FALLBACK,
			r->fallback.step, r->fallback.n, r->fallback.pts);
		if (s != LIBINPUT_CONFIG_STATUS_SUCCESS) {
			g_last_points_status = s;
			dbg("set_points(FALLBACK, step=%g, n=%zu) REJECTED: %s",
			    r->fallback.step, r->fallback.n, status_name(s));
		}
	}
	if (r->motion.set) {
		enum libinput_config_status s = libinput_config_accel_set_points(
			cfg, LIBINPUT_ACCEL_TYPE_MOTION,
			r->motion.step, r->motion.n, r->motion.pts);
		if (s != LIBINPUT_CONFIG_STATUS_SUCCESS) {
			g_last_points_status = s;
			dbg("set_points(MOTION, step=%g, n=%zu) REJECTED: %s",
			    r->motion.step, r->motion.n, status_name(s));
		}
	}
	if (r->scroll.set) {
		enum libinput_config_status s = libinput_config_accel_set_points(
			cfg, LIBINPUT_ACCEL_TYPE_SCROLL,
			r->scroll.step, r->scroll.n, r->scroll.pts);
		if (s != LIBINPUT_CONFIG_STATUS_SUCCESS) {
			g_last_points_status = s;
			dbg("set_points(SCROLL, step=%g, n=%zu) REJECTED: %s",
			    r->scroll.step, r->scroll.n, status_name(s));
		}
	}

	st = libinput_device_config_accel_apply(dev, cfg);
	libinput_config_accel_destroy(cfg);

	if (st != LIBINPUT_CONFIG_STATUS_SUCCESS)
		dbg("apply failed (status %d) on \"%s\"", (int)st,
		    libinput_device_get_name(dev));
	else {
		dbg("applied custom curve to \"%s\"",
		    libinput_device_get_name(dev));
		ok = 1;
	}

out:
	g_inside = 0;
	return ok;
}

static void
track_device(struct libinput_device *dev)
{
	if (!dev)
		return;

	for (int i = 0; i < g_ndevs; i++) {
		if (g_devs[i].dev == dev)
			return;
	}
	if (g_ndevs >= MAX_DEVS)
		return;

	/* Hold a ref so the pointer stays valid for later re-application. */
	g_devs[g_ndevs].dev = libinput_device_ref(dev);
	g_devs[g_ndevs].applied = 0;
	g_devs[g_ndevs].ok = 0;
	g_ndevs++;
}

/*
 * Dump what the shim thinks is going on to a file.
 *
 * Written because "I feel no change" is otherwise indistinguishable between a
 * curve that applied and felt the same, a device that was never discovered, and
 * a config file read from a path nobody expected. Reading a file beats
 * restarting the compositor with a debug env var set.
 */
static void
write_status(void)
{
	static char path[512];

	if (!path[0]) {
		const char *rt = getenv("XDG_RUNTIME_DIR");
		if (rt && *rt)
			snprintf(path, sizeof path, "%s/accelshim.status", rt);
		else
			snprintf(path, sizeof path, "/tmp/accelshim.status");
	}

	FILE *f = fopen(path, "we");
	if (!f)
		return;

	const char *cfg = config_path();
	fprintf(f, "config      %s\n", cfg ? cfg : "(unresolved)");
	fprintf(f, "config_seen %s\n", g_cfg_size >= 0 ? "yes" : "no (missing)");
	fprintf(f, "set_points  %s\n", status_name(g_last_points_status));
	fprintf(f, "rules       %d\n", g_nrules);
	for (int i = 0; i < g_nrules; i++)
		fprintf(f, "  rule[%d]   match=\"%s\" motion=%s\n", i,
			g_rules[i].match, g_rules[i].motion.set ? "yes" : "no");
	fprintf(f, "devices     %d\n", g_ndevs);
	for (int i = 0; i < g_ndevs; i++) {
		const char *name = libinput_device_get_name(g_devs[i].dev);
		fprintf(f, "  dev[%d]    %-40s %s\n", i, name ? name : "?",
			!g_devs[i].applied ? "pending"
			: g_devs[i].ok     ? "CURVE APPLIED"
					   : "no matching rule / apply failed");
	}

	fclose(f);
}

/*
 * The two config hooks below do NOT apply the curve. They only note that a
 * device exists and hand straight off to the real function. Applying from here
 * is what caused the recursion: libinput calls back into these symbols from
 * inside accel_apply(). All application happens in libinput_dispatch(), which
 * libinput never calls internally, so there is no cycle to fall into.
 *
 * Letting the real calls through also means niri's own accel-profile is what
 * remains in effect if our curve never applies -- a visible fallback rather
 * than a device left in a half-configured state.
 */
enum libinput_config_status
libinput_device_config_accel_set_profile(struct libinput_device *device,
					 enum libinput_config_accel_profile profile)
{
	static enum libinput_config_status (*real)(struct libinput_device *,
						   enum libinput_config_accel_profile);
	if (!real)
		real = dlsym(RTLD_NEXT, "libinput_device_config_accel_set_profile");

	if (!real)
		return LIBINPUT_CONFIG_STATUS_UNSUPPORTED;

	if (!g_inside)
		track_device(device);

	return real(device, profile);
}

enum libinput_config_status
libinput_device_config_accel_set_speed(struct libinput_device *device,
				       double speed)
{
	static enum libinput_config_status (*real)(struct libinput_device *, double);
	if (!real)
		real = dlsym(RTLD_NEXT, "libinput_device_config_accel_set_speed");

	if (!real)
		return LIBINPUT_CONFIG_STATUS_UNSUPPORTED;

	/*
	 * niri sets accel-speed as well as accel-profile and we cannot rely on
	 * the order. Marking the device unapplied means the next dispatch puts
	 * our curve back on top, so a late set_speed cannot strand it on a
	 * stock profile.
	 */
	if (!g_inside) {
		track_device(device);
		for (int i = 0; i < g_ndevs; i++) {
			if (g_devs[i].dev == device)
				g_devs[i].applied = 0;
		}
	}

	return real(device, speed);
}

/*
 * Primary device discovery.
 *
 * Do NOT rely on the config hooks above to find devices: they only fire if the
 * compositor actually calls them, and niri may skip accel_set_profile entirely
 * when the configured profile ("adaptive") is already libinput's default. Every
 * libinput consumer, by contrast, must pump DEVICE_ADDED out of the event
 * queue -- that is how it learns a device exists at all. So we watch for it
 * here, which makes discovery independent of what the compositor chooses to
 * configure.
 *
 * Only tracks. Application stays in libinput_dispatch().
 */
struct libinput_event *
libinput_get_event(struct libinput *li)
{
	static struct libinput_event *(*real)(struct libinput *);
	if (!real)
		real = dlsym(RTLD_NEXT, "libinput_get_event");

	if (!real)
		return NULL;

	struct libinput_event *ev = real(li);

	if (ev && !g_inside &&
	    libinput_event_get_type(ev) == LIBINPUT_EVENT_DEVICE_ADDED) {
		struct libinput_device *dev = libinput_event_get_device(ev);
		if (dev) {
			dbg("device added: \"%s\"", libinput_device_get_name(dev));
			track_device(dev);
		}
	}

	return ev;
}

/*
 * Where the curve actually gets installed. niri calls this on its main thread
 * for every input batch, which makes it both a safe place to touch libinput
 * (not thread-safe) and a natural heartbeat for picking up an edited file.
 */
int
libinput_dispatch(struct libinput *li)
{
	static int (*real)(struct libinput *);
	if (!real)
		real = dlsym(RTLD_NEXT, "libinput_dispatch");

	if (!g_inside) {
		int dirty = 0;

		if (config_changed()) {
			load_config();
			for (int i = 0; i < g_ndevs; i++)
				g_devs[i].applied = 0;
			dirty = 1;
		}

		for (int i = 0; i < g_ndevs; i++) {
			if (g_devs[i].applied)
				continue;
			g_devs[i].ok = apply_curve(g_devs[i].dev);
			/* Mark applied either way; a device with no matching
			 * rule must not be retried on every single dispatch. */
			g_devs[i].applied = 1;
			dirty = 1;
		}

		if (dirty)
			write_status();
	}

	if (!real)
		return -1;
	return real(li);
}
