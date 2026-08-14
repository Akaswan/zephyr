/*
 * Offline test for accelshim's config parser.
 *
 * The parser is the part you touch on every iteration, and a curve that silently
 * fails to parse looks exactly like a curve that did not change anything. This
 * exercises it in a normal process so a bad file is caught here rather than
 * diagnosed by feel inside a live session.
 *
 * Includes the .c directly so the static functions are reachable.
 */

#include "accelshim.c"

#include <assert.h>
#include <unistd.h>

static int failures;

static void
check(int cond, const char *what)
{
	printf("  %-58s %s\n", what, cond ? "ok" : "FAIL");
	if (!cond)
		failures++;
}

static void
write_file(const char *path, const char *content)
{
	FILE *f = fopen(path, "w");
	assert(f);
	fputs(content, f);
	fclose(f);
}

int
main(void)
{
	char path[] = "/tmp/accelshim-selftest.conf";
	setenv("NIRI_ACCEL_CONF", path, 1);

	printf("parse_curve:\n");
	struct curve c;

	memset(&c, 0, sizeof c);
	check(parse_curve("0.25:0,0.25,0.5,0.75", &c) == 1, "well-formed curve parses");
	check(c.set && c.n == 4 && c.step == 0.25, "step and point count are right");
	check(c.pts[3] == 0.75, "last point value survives");

	memset(&c, 0, sizeof c);
	check(parse_curve("0.25:1.0", &c) == 0, "single point rejected (no segment)");
	check(c.set == 0, "rejected curve leaves struct unset");

	memset(&c, 0, sizeof c);
	check(parse_curve("0:1,2,3", &c) == 0, "zero step rejected");

	memset(&c, 0, sizeof c);
	check(parse_curve("-1:1,2,3", &c) == 0, "negative step rejected");

	memset(&c, 0, sizeof c);
	check(parse_curve("0.25 1,2,3", &c) == 0, "missing colon rejected");

	memset(&c, 0, sizeof c);
	check(parse_curve("0.25:1,banana,3", &c) == 0, "garbage point rejected");

	memset(&c, 0, sizeof c);
	check(parse_curve("0.5:  1.0 , 2.0 ,3.0  ", &c) == 1, "whitespace tolerated");
	check(c.n == 3, "whitespace curve has 3 points");

	printf("\nload_config:\n");

	write_file(path,
		   "# comment\n"
		   "\n"
		   "match=Touchpad\n"
		   "motion=0.25:0,0.3,0.7\n"
		   "scroll=1.0:0,1.0,2.0\n"
		   "\n"
		   "match=Mouse\n"
		   "motion=0.5:0,0.5\n");
	load_config();
	check(g_nrules == 2, "two rules loaded");
	check(strcmp(g_rules[0].match, "Touchpad") == 0, "first rule matches Touchpad");
	check(g_rules[0].motion.set && g_rules[0].motion.n == 3, "motion curve loaded");
	check(g_rules[0].scroll.set && g_rules[0].scroll.n == 3, "scroll curve loaded");
	check(g_rules[0].fallback.set == 0, "absent fallback stays unset");
	check(strcmp(g_rules[1].match, "Mouse") == 0, "second rule matches Mouse");

	write_file(path, "motion=0.25:0,1,2\n");
	load_config();
	check(g_nrules == 0, "curve before any match= is ignored");

	write_file(path, "match=Touchpad\nmotion=0.25:0,broken\n");
	load_config();
	check(g_nrules == 1 && g_rules[0].motion.set == 0,
	      "rule survives a bad curve, curve does not");

	unlink(path);
	load_config();
	check(g_nrules == 0, "missing config yields no rules");

	printf("\nconfig_changed:\n");
	write_file(path, "match=Touchpad\nmotion=0.25:0,1,2\n");
	g_cfg_mtime = 0;
	g_cfg_size = -1;
	check(config_changed() == 1, "first look reports changed");

	printf("\n%s\n", failures ? "FAILURES" : "all passed");
	unlink(path);
	return failures ? 1 : 0;
}
