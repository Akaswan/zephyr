/*
 * Preflight test for accelshim, against the real touchpad, in a throwaway
 * process.
 *
 * This exists because the original load test (LD_PRELOAD=... /bin/true) proved
 * only that the shim loads. It could not catch the recursion that killed a
 * session: libinput calls back into the symbols we interpose from inside
 * accel_apply(), so the shim only misbehaves once a device is actually
 * configured. This does what niri does -- open a device, set the profile, set
 * the speed, dispatch -- so that failure happens here instead of at login.
 *
 * Needs root (it opens /dev/input/eventN directly). Nothing it does persists;
 * the device config dies with the process.
 *
 * Run:
 *   sudo LD_PRELOAD=$PWD/accelshim.so NIRI_ACCEL_CONF=$HOME/.config/niri/pointer-accel.conf \
 *        NIRI_ACCEL_DEBUG=1 ./devtest /dev/input/event8
 */

#include <errno.h>
#include <fcntl.h>
#include <libinput.h>
#include <linux/input.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

static int
open_restricted(const char *path, int flags, void *user_data)
{
	(void)user_data;
	int fd = open(path, flags);
	return fd < 0 ? -errno : fd;
}

static void
close_restricted(int fd, void *user_data)
{
	(void)user_data;
	close(fd);
}

static const struct libinput_interface iface = {
	.open_restricted = open_restricted,
	.close_restricted = close_restricted,
};

static const char *
profile_name(enum libinput_config_accel_profile p)
{
	switch (p) {
	case LIBINPUT_CONFIG_ACCEL_PROFILE_NONE:     return "none";
	case LIBINPUT_CONFIG_ACCEL_PROFILE_FLAT:     return "flat";
	case LIBINPUT_CONFIG_ACCEL_PROFILE_ADAPTIVE: return "adaptive";
	case LIBINPUT_CONFIG_ACCEL_PROFILE_CUSTOM:   return "CUSTOM";
	default:                                     return "?";
	}
}

/* Also report the axis resolution, so the curve generator's mm/s column can be
 * made truthful without a second privileged command. */
static void
report_resolution(const char *path)
{
	int fd = open(path, O_RDONLY);
	if (fd < 0) {
		printf("  (could not reopen %s for axis info)\n", path);
		return;
	}

	struct input_absinfo abs;
	if (ioctl(fd, EVIOCGABS(ABS_MT_POSITION_X), &abs) == 0)
		printf("  ABS_MT_POSITION_X  min=%d max=%d resolution=%d units/mm\n",
		       abs.minimum, abs.maximum, abs.resolution);
	if (ioctl(fd, EVIOCGABS(ABS_MT_POSITION_Y), &abs) == 0)
		printf("  ABS_MT_POSITION_Y  min=%d max=%d resolution=%d units/mm\n",
		       abs.minimum, abs.maximum, abs.resolution);

	close(fd);
}

int
main(int argc, char **argv)
{
	const char *path = argc > 1 ? argv[1] : "/dev/input/event8";

	printf("preflight: %s\n\n", path);

	struct libinput *li = libinput_path_create_context(&iface, NULL);
	if (!li) {
		fprintf(stderr, "FAILED: cannot create libinput context\n");
		return 1;
	}

	struct libinput_device *dev = libinput_path_add_device(li, path);
	if (!dev) {
		fprintf(stderr, "FAILED: cannot add device %s (root? right eventN?)\n",
			path);
		libinput_unref(li);
		return 1;
	}

	printf("  device name: \"%s\"\n", libinput_device_get_name(dev));
	report_resolution(path);
	printf("  profile before: %s\n\n",
	       profile_name(libinput_device_config_accel_get_profile(dev)));

	/*
	 * Phase A -- discovery WITHOUT any config call. This is the case that
	 * matters for niri: it may never call accel_set_profile at all, because
	 * "adaptive" is already libinput's default. The shim has to find the
	 * device by watching DEVICE_ADDED come out of the event queue instead.
	 */
	printf("  phase A: drain events, no config calls\n");
	printf("    dispatch + get_event ... ");
	fflush(stdout);
	for (int i = 0; i < 5; i++) {
		libinput_dispatch(li);
		struct libinput_event *ev;
		while ((ev = libinput_get_event(li)) != NULL)
			libinput_event_destroy(ev);
		usleep(200000);
	}
	printf("returned\n");
	enum libinput_config_accel_profile a_after =
		libinput_device_config_accel_get_profile(dev);
	printf("    profile: %s%s\n\n", profile_name(a_after),
	       a_after == LIBINPUT_CONFIG_ACCEL_PROFILE_CUSTOM
		       ? "   <- discovery-only path works" : "");

	/*
	 * Phase B -- the config calls, in niri's order. Mainly a regression
	 * guard on the recursion that killed a session.
	 */
	printf("  phase B: the config sequence\n");
	printf("    set_profile(adaptive) . ");
	fflush(stdout);
	libinput_device_config_accel_set_profile(dev,
		LIBINPUT_CONFIG_ACCEL_PROFILE_ADAPTIVE);
	printf("returned\n");

	printf("    set_speed(0.0) ........ ");
	fflush(stdout);
	libinput_device_config_accel_set_speed(dev, 0.0);
	printf("returned\n");

	printf("    dispatch x5 ........... ");
	fflush(stdout);
	for (int i = 0; i < 5; i++) {
		libinput_dispatch(li);
		usleep(200000);
	}
	printf("returned\n\n");

	enum libinput_config_accel_profile after =
		libinput_device_config_accel_get_profile(dev);
	printf("  profile after: %s\n\n", profile_name(after));

	if (after == LIBINPUT_CONFIG_ACCEL_PROFILE_CUSTOM)
		printf("PASS -- survived, and the custom curve is installed.\n");
	else
		printf("SURVIVED, but the curve did NOT apply (profile is %s).\n"
		       "Check the device name matches the 'match=' line, and that\n"
		       "NIRI_ACCEL_CONF points at your curve file.\n",
		       profile_name(after));

	libinput_unref(li);
	return 0;
}
