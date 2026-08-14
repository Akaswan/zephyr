/*
 * Measure the acceleration curve that is actually in effect.
 *
 * libinput hands every pointer-motion event to the client twice: the raw device
 * delta (libinput_event_pointer_get_d[xy]_unaccelerated) and the delta after
 * the acceleration profile has been applied (get_d[xy]). The ratio of the two,
 * as a function of the raw speed, IS the gain function -- no guessing from
 * feel, no reading the compositor's mind.
 *
 * This exists to settle two things the libinput header leaves ambiguous: whether
 * the custom profile's y-axis is an output speed or a gain factor, and whether
 * its x-axis is in the same units as the deltas reported here. Both fall out of
 * comparing measured gain against the curve we asked for.
 *
 * Run it with the shim preloaded so the curve under test is the one installed.
 * Emits CSV on stdout; pipe to a file and hand it to analyze.py.
 *
 *   sudo LD_PRELOAD=$PWD/accelshim.so \
 *        NIRI_ACCEL_CONF=$HOME/.config/niri/pointer-accel.conf \
 *        ./measure /dev/input/event8 25 > /tmp/accel-measure.csv
 *
 * Needs root for /dev/input. Changes nothing that outlives the process.
 */

#include <errno.h>
#include <fcntl.h>
#include <libinput.h>
#include <math.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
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

int
main(int argc, char **argv)
{
	const char *path = argc > 1 ? argv[1] : "/dev/input/event8";
	int seconds = argc > 2 ? atoi(argv[2]) : 25;
	if (seconds <= 0)
		seconds = 25;

	struct libinput *li = libinput_path_create_context(&iface, NULL);
	if (!li) {
		fprintf(stderr, "cannot create libinput context\n");
		return 1;
	}
	struct libinput_device *dev = libinput_path_add_device(li, path);
	if (!dev) {
		fprintf(stderr, "cannot add %s (root? right eventN?)\n", path);
		libinput_unref(li);
		return 1;
	}

	/*
	 * Report what libinput says it can do with this device before measuring
	 * what it actually does. get_profiles() is a bitmask of the profiles
	 * available -- if CUSTOM is absent from it, no amount of set_points will
	 * ever take effect, and a success return from accel_apply means nothing.
	 */
	{
		uint32_t mask = libinput_device_config_accel_get_profiles(dev);
		fprintf(stderr, "device: \"%s\"\n", libinput_device_get_name(dev));
		fprintf(stderr, "profiles available:%s%s%s\n",
			(mask & LIBINPUT_CONFIG_ACCEL_PROFILE_FLAT) ? " flat" : "",
			(mask & LIBINPUT_CONFIG_ACCEL_PROFILE_ADAPTIVE) ? " adaptive" : "",
			(mask & LIBINPUT_CONFIG_ACCEL_PROFILE_CUSTOM) ? " CUSTOM" : "");
		if (!(mask & LIBINPUT_CONFIG_ACCEL_PROFILE_CUSTOM))
			fprintf(stderr,
				"  ^^ CUSTOM is NOT offered for this device -- set_points\n"
				"     can never take effect here, whatever apply() returns.\n");
		fprintf(stderr, "profile in effect: %d (flat=%d adaptive=%d custom=%d)\n\n",
			(int)libinput_device_config_accel_get_profile(dev),
			(int)LIBINPUT_CONFIG_ACCEL_PROFILE_FLAT,
			(int)LIBINPUT_CONFIG_ACCEL_PROFILE_ADAPTIVE,
			(int)LIBINPUT_CONFIG_ACCEL_PROFILE_CUSTOM);
	}

	fprintf(stderr,
		"Measuring for %d seconds on %s.\n"
		"Move ONE finger continuously. Cover the whole range: slow\n"
		"precise drags, medium strokes, and fast flicks. Lift and\n"
		"re-place freely -- gaps are discarded automatically.\n\n",
		seconds, path);

	printf("time_us,dx_raw,dy_raw,dx_acc,dy_acc\n");

	struct pollfd pfd = { .fd = libinput_get_fd(li), .events = POLLIN };
	uint64_t t_first = 0, t_now = 0;
	long n = 0;

	while (poll(&pfd, 1, 1000) >= 0) {
		libinput_dispatch(li);

		struct libinput_event *ev;
		while ((ev = libinput_get_event(li)) != NULL) {
			if (libinput_event_get_type(ev) ==
			    LIBINPUT_EVENT_POINTER_MOTION) {
				struct libinput_event_pointer *p =
					libinput_event_get_pointer_event(ev);

				double rx = libinput_event_pointer_get_dx_unaccelerated(p);
				double ry = libinput_event_pointer_get_dy_unaccelerated(p);
				double ax = libinput_event_pointer_get_dx(p);
				double ay = libinput_event_pointer_get_dy(p);

				t_now = libinput_event_pointer_get_time_usec(p);
				if (!t_first)
					t_first = t_now;

				printf("%llu,%.6f,%.6f,%.6f,%.6f\n",
				       (unsigned long long)t_now, rx, ry, ax, ay);
				n++;
			}
			libinput_event_destroy(ev);
		}

		if (t_first && (t_now - t_first) > (uint64_t)seconds * 1000000ULL)
			break;
	}

	fflush(stdout);
	fprintf(stderr, "\ncaptured %ld motion events\n", n);
	if (n < 200)
		fprintf(stderr,
			"That is thin. Re-run and keep the finger moving for the\n"
			"whole window, or the fast end of the curve will be noise.\n");

	libinput_unref(li);
	return 0;
}
