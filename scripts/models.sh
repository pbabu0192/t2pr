# Default models and effort levels for every launcher; sourced, not run.
# Change a default here. Per-launcher env overrides (KICKOFF_MODEL, PRSUM_MODEL, ...) still win.
t2pr_model=claude-opus-5.5          # plans, implements, explains PRs
t2pr_review_model=gpt-6.1-sol       # second model family: checks and reviews
t2pr_recap_model=claude-haiku-5.5   # idle recap in the status line (scripts/recap.py)
t2pr_effort=medium
t2pr_efforts='none minimal low medium high xhigh max'

# check_effort <value>: exit 2 with the valid list when <value> is not an effort level.
check_effort() {
  case " $t2pr_efforts " in
    *" $1 "*) ;;
    *)
      echo "invalid effort: $1" >&2
      echo "one of: $t2pr_efforts" >&2
      exit 2
      ;;
  esac
}
