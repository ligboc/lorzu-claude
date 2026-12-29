#!/usr/bin/env bash
# What looks like a secret in the added lines of a diff. Shared by delivery-check.sh (what goes to Lorzu)
# and scripts/open-pr.sh (what goes to GitHub). No network.

# added prints "file<TAB>line" for each added line of the diff in stdin. It counts the lines of each
# hunk, so a line of content cannot pass for a header.
added() {
  awk '
    function count(s) { return s ~ /,/ ? substr(s, index(s, ",") + 1) + 0 : 1 }
    old > 0 || new > 0 {
      c = substr($0, 1, 1)
      if (c == "+") { new--; print file "\t" substr($0, 2) }
      else if (c == "-") old--
      else if (c != "\\") { old--; new-- }
      next
    }
    /^\+\+\+ / {
      file = substr($0, 5)
      sub(/\t.*$/, "", file); gsub(/^"|"$/, "", file); sub(/^b\//, "", file); gsub(/\t/, " ", file)
    }
    /^@@ / { split($0, h, " "); old = count(h[2]); new = count(h[3]) }'
}

# known_formats keeps the lines with a key in a well-known format.
known_formats() {
  sed 's/AKIA[0-9A-Z]*EXAMPLE//g' | grep -E \
    -e '-----BEGIN ([A-Z0-9]+ )*PRIVATE KEY' \
    -e '(^|[^A-Za-z0-9])(AKIA|ASIA)[0-9A-Z]{16}([^A-Za-z0-9]|$)' \
    -e 'gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{60}' \
    -e '(^|[^A-Za-z0-9])sk-ant-[A-Za-z0-9_-]{20}' \
    -e '(^|[^A-Za-z0-9])sk-((proj|svcacct|admin)-[A-Za-z0-9_-]{32}|[A-Za-z0-9]{32})' \
    -e 'xox[abeprs]-[A-Za-z0-9-]{10}|hooks\.slack\.com/services/T[A-Za-z0-9]+/B[A-Za-z0-9]+/[A-Za-z0-9]+' \
    -e 'AIza[0-9A-Za-z_-]{35}' \
    -e '(^|[^A-Za-z0-9])[rs]k_live_[0-9A-Za-z]{16}'
}

# assignments keeps the lines that give a long random value to a name like secret, token or password.
assignments() {
  awk '
    function longest_run(v,  n, i, parts, max) {
      n = split(v, parts, /[^A-Za-z0-9+=]/)
      for (i = 1; i <= n; i++) if (length(parts[i]) > max) max = length(parts[i])
      return max + 0
    }
    function distinct(v,  i, c, seen, n) {
      for (i = 1; i <= length(v); i++) { c = substr(v, i, 1); if (!(c in seen)) { seen[c] = 1; n++ } }
      return n + 0
    }
    function random_value(v, quoted, following,  l, digits, t) {
      if (length(v) < 20 || v ~ /^\$/ || v ~ /\$\{|\{\{|<|:\/\// || (!quoted && following == "(")) return 0
      l = tolower(v)
      if (l ~ /example|placeholder|change.?me|your|xxxx|dummy|fake|redacted|sample|insert|replace|todo|test/) return 0
      if (l !~ /[a-z]/) return 0
      t = l; digits = gsub(/[0-9]/, "", t)
      if (digits < 2 || distinct(v) < 10) return 0
      if (l ~ /^[0-9a-f]+-[0-9a-f]+-[0-9a-f]+-[0-9a-f]+-[0-9a-f]+$/) return 1 # a UUID
      return longest_run(v) >= 16
    }
    BEGIN {
      q = "[\"`" sprintf("%c", 39) "]"
      name = "(secret|token|passwd|password|api[_-]?key|access[_-]?key|private[_-]?key|credential)[a-z0-9_-]*"
      assign = name q "?[ \t]*(:[ \t]*[a-z]+[ \t]*=|:=|=>|=|:)[ \t]*"
      notquoted = "^[A-Za-z0-9+/_=.~-]+"
      inquotes = "^[^\"`" sprintf("%c", 39) "\\\\ \t]+"
    }
    {
      s = substr($0, index($0, "\t") + 1, 20000); low = tolower(s)
      while (match(low, assign)) {
        s = substr(s, RSTART + RLENGTH); low = substr(low, RSTART + RLENGTH)
        quoted = (substr(s, 1, 1) ~ q)
        v = quoted ? substr(s, 2) : s
        if (!match(v, quoted ? inquotes : notquoted)) continue
        if (random_value(substr(v, 1, RLENGTH), quoted, substr(v, RLENGTH + 1, 1))) { print; next }
      }
    }'
}

# secret_lines prints "file<TAB>line" for each added line of the diff in stdin that looks like it carries a
# secret. The lines have the value: they are never shown.
secret_lines() {
  local lines
  lines=$(tr -d '\000' | added)
  [ -n "$lines" ] || return 0
  { printf '%s\n' "$lines" | known_formats; printf '%s\n' "$lines" | assignments; } | sort -u
}

# secret_files prints the files of those lines in one line, five at most.
secret_files() {
  local names more
  # A name that looks like a key is not shown either.
  names=$(printf '%s\n' "$1" | cut -f1 | sort -u | while IFS= read -r name; do
    if [ -n "$(printf '%s\n' "$name" | known_formats)" ]; then name="(a file whose name looks like a key)"; fi
    printf '%s\n' "$name"
  done)
  printf '%s\n' "$names" | head -n 5 | awk '{ printf "%s%s", (NR > 1 ? ", " : ""), $0 }'
  more=$(($(printf '%s\n' "$names" | wc -l) - 5))
  [ "$more" -le 0 ] || printf ' and %s more' "$more"
}
