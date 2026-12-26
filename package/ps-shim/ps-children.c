/*
 * ps-children - print the teams whose parent is the given team, one per
 * line, as `ps -o pid --no-headers --ppid TEAM` does with GNU ps. Exits 1
 * when there are none, as GNU ps does.
 *
 * Claude Code kills a command's process tree that way (its bundled
 * tree-kill). Haiku's ps knows none of those options, prints its system
 * info and exits 0, and tree-kill then takes every number in that text for
 * a child and asks again for each, without end: Claude runs out of file
 * descriptors and can start no command and no hook any more.
 *
 * SPDX-License-Identifier: MIT
 */
#include <OS.h>
#include <stdio.h>
#include <stdlib.h>

int
main(int argc, char** argv)
{
	char* end;
	long parent;
	int32 cookie = 0;
	team_info info;
	int found = 0;

	if (argc != 2 || argv[1][0] == '\0') {
		fprintf(stderr, "usage: ps-children TEAM\n");
		return 2;
	}
	parent = strtol(argv[1], &end, 10);
	if (*end != '\0')
		return 1;

	while (get_next_team_info(&cookie, &info) == B_OK) {
		if (info.parent == parent) {
			printf("%ld\n", (long)info.team);
			found = 1;
		}
	}
	return found ? 0 : 1;
}
