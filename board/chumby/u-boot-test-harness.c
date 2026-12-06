// Characterization harness for u-boot's `test` builtin (cmd/test.c).
// Reconstructed 2026-12 after /tmp/ab-debug/test_harness.c was lost.
//
// do_test() and the op_adv table are copied verbatim from
// u-boot cmd/test.c (dasdgw/u-boot); the only deviation is two
// (void) casts silencing unused-parameter warnings. Everything else
// is a stub so the file compiles standalone on the host:
//
//   gcc -O2 -o u-boot-test-harness u-boot-test-harness.c
//   ./u-boot-test-harness            # run the built-in cases
//   ./u-boot-test-harness test -eq 1 # run one custom argv sequence
//
// Exit code of do_test(): 0 = success (TRUE), 1 = failure (FALSE),
// 2 = usage error. Malformed expressions return 0 (TRUE) — the trap.

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define ARRAY_SIZE(a) ((int)(sizeof(a) / sizeof((a)[0])))
#define simple_strtol strtol
#define debug(...) do {} while (0)
#define file_exists(dev, part, file, type) (-1)

struct cmd_tbl { int dummy; };

#define OP_INVALID	0
#define OP_NOT		1
#define OP_OR		2
#define OP_AND		3
#define OP_STR_EMPTY	4
#define OP_STR_NEMPTY	5
#define OP_STR_EQ	6
#define OP_STR_NEQ	7
#define OP_STR_LT	8
#define OP_STR_GT	9
#define OP_INT_EQ	10
#define OP_INT_NEQ	11
#define OP_INT_LT	12
#define OP_INT_LE	13
#define OP_INT_GT	14
#define OP_INT_GE	15
#define OP_FILE_EXISTS	16

const struct {
	int arg;
	const char *str;
	int op;
	int adv;
} op_adv[] = {
	{1, "=", OP_STR_EQ, 3},
	{1, "!=", OP_STR_NEQ, 3},
	{1, "<", OP_STR_LT, 3},
	{1, ">", OP_STR_GT, 3},
	{1, "-eq", OP_INT_EQ, 3},
	{1, "-ne", OP_INT_NEQ, 3},
	{1, "-lt", OP_INT_LT, 3},
	{1, "-le", OP_INT_LE, 3},
	{1, "-gt", OP_INT_GT, 3},
	{1, "-ge", OP_INT_GE, 3},
	{0, "!", OP_NOT, 1},
	{0, "-o", OP_OR, 1},
	{0, "-a", OP_AND, 1},
	{0, "-z", OP_STR_EMPTY, 2},
	{0, "-n", OP_STR_NEMPTY, 2},
	{0, "-e", OP_FILE_EXISTS, 4},
};

static int do_test(struct cmd_tbl *cmdtp, int flag, int argc,
		   char *const argv[])
{
	char * const *ap;
	int i, op, left, adv, expr, last_expr, last_unop, last_binop;

	(void)cmdtp; /* stub adaptation */
	(void)flag;  /* stub adaptation */

	/* args? */
	if (argc < 3)
		return 1;

	left = argc - 1;
	ap = argv + 1;
	expr = 0;
	last_unop = OP_INVALID;
	last_binop = OP_INVALID;
	last_expr = -1;
	while (left > 0) {
		for (i = 0; i < ARRAY_SIZE(op_adv); i++) {
			if (left <= op_adv[i].arg)
				continue;
			if (!strcmp(ap[op_adv[i].arg], op_adv[i].str)) {
				op = op_adv[i].op;
				adv = op_adv[i].adv;
				break;
			}
		}
		if (i == ARRAY_SIZE(op_adv)) {
			expr = 1;
			break;
		}
		if (left < adv) {
			expr = 1;
			break;
		}

		switch (op) {
		case OP_STR_EMPTY:
			expr = strlen(ap[1]) == 0 ? 1 : 0;
			break;
		case OP_STR_NEMPTY:
			expr = strlen(ap[1]) == 0 ? 0 : 1;
			break;
		case OP_STR_EQ:
			expr = strcmp(ap[0], ap[2]) == 0;
			break;
		case OP_STR_NEQ:
			expr = strcmp(ap[0], ap[2]) != 0;
			break;
		case OP_STR_LT:
			expr = strcmp(ap[0], ap[2]) < 0;
			break;
		case OP_STR_GT:
			expr = strcmp(ap[0], ap[2]) > 0;
			break;
		case OP_INT_EQ:
			expr = simple_strtol(ap[0], NULL, 0) ==
					simple_strtol(ap[2], NULL, 0);
			break;
		case OP_INT_NEQ:
			expr = simple_strtol(ap[0], NULL, 0) !=
					simple_strtol(ap[2], NULL, 0);
			break;
		case OP_INT_LT:
			expr = simple_strtol(ap[0], NULL, 0) <
					simple_strtol(ap[2], NULL, 0);
			break;
		case OP_INT_LE:
			expr = simple_strtol(ap[0], NULL, 0) <=
					simple_strtol(ap[2], NULL, 0);
			break;
		case OP_INT_GT:
			expr = simple_strtol(ap[0], NULL, 0) >
					simple_strtol(ap[2], NULL, 0);
			break;
		case OP_INT_GE:
			expr = simple_strtol(ap[0], NULL, 0) >=
					simple_strtol(ap[2], NULL, 0);
			break;
		case OP_FILE_EXISTS:
			expr = file_exists(ap[1], ap[2], ap[3], 0);
			break;
		}

		switch (op) {
		case OP_OR:
			last_expr = expr;
			last_binop = OP_OR;
			break;
		case OP_AND:
			last_expr = expr;
			last_binop = OP_AND;
			break;
		case OP_NOT:
			if (last_unop == OP_NOT)
				last_unop = OP_INVALID;
			else
				last_unop = OP_NOT;
			break;
		default:
			if (last_unop == OP_NOT) {
				expr = !expr;
				last_unop = OP_INVALID;
			}

			if (last_binop == OP_OR)
				expr = last_expr || expr;
			else if (last_binop == OP_AND)
				expr = last_expr && expr;
			last_binop = OP_INVALID;

			break;
		}

		ap += adv; left -= adv;
	}

	expr = !expr;

	return expr;
}

static const char *result_name(int rc)
{
	switch (rc) {
	case 0: return "TRUE (success)";
	case 1: return "FALSE (failure)";
	default: return "usage error";
	}
}

static void run_case(const char *desc, char *const argv[])
{
	int argc = 0;
	while (argv[argc])
		argc++;
	int rc = do_test(NULL, 0, argc, argv);
	printf("%-50s -> rc=%d  %s\n", desc, rc, result_name(rc));
}

int main(int argc, char *argv[])
{
	if (argc > 1) {
		/* custom argv sequence, starting with the command name:
		 * ./u-boot-test-harness test -eq 1 */
		run_case("custom argv", argv + 1);
		return 0;
	}

	struct { const char *desc; char *argv[5]; } cases[] = {
		/* the ab_slot_select guards, as hush feeds them when an
		 * unquoted ${var} expands to nothing */
		{ "test -z            (mangled 'test -z ${ab_boot_target}')",
		  { "test", "-z", NULL } },
		{ "test -eq 1         (mangled 'test ${ab_unconfirmed} -eq 1')",
		  { "test", "-eq", "1", NULL } },
		{ "test = A           (mangled 'test ${ab_boot_target} = A')",
		  { "test", "=", "A", NULL } },
		{ "test -ge 3         (mangled 'test ${ab_boot_attempts} -ge 3')",
		  { "test", "-ge", "3", NULL } },
		/* the same expressions with everything quoted */
		{ "test -z \"\"         (quoted empty)",
		  { "test", "-z", "", NULL } },
		{ "test \"\" -eq 1     (quoted empty)",
		  { "test", "", "-eq", "1", NULL } },
		{ "test \"\" = A       (quoted empty)",
		  { "test", "", "=", "A", NULL } },
		{ "test \"A\" = A      (non-empty, matching)",
		  { "test", "A", "=", "A", NULL } },
	};

	unsigned i;
	for (i = 0; i < ARRAY_SIZE(cases); i++)
		run_case(cases[i].desc, cases[i].argv);
	return 0;
}