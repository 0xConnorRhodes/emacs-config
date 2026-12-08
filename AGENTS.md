This is my emacs configuration.

## Testing

Behavior changes to this config require batch tests, in a
*-test.el file beside the code they cover (see
lisp/org/org-cycle-test.el, lisp/markdown-list-test.el). Follow
the existing harnesses: an ERT suite run from this directory with

  emacs --batch -L lisp -L lisp/org -l lisp/<name>-test.el -f ert-run-tests-batch-and-exit

or a self-running harness that exits nonzero on failure. Assert
the real observable state (for example fold state via the
invisible text property), not a stub of it. Include the batch
output in your final report.

scripts/check-emacs-tests in this repo, called by
scripts/run-checks, runs every *-test.el under lisp/ and fails if
any suite fails, so a new test file is gated automatically with no
list to update.

When testing from a worktree, the load path can silently point
at the main checkout instead of your edits; check
locate-library if a batch run loads phantom old code.
